if BuildSwap == nil then
	BuildSwap = {}
end

local OFFMAP_POS = Vector(0, 0, -5000)
local REMOVE_DELAY = 0.03
local STONEHOLD_DELAY = 2.6

local SCORE_MILESTONES = {
	{ threshold = 880, itemName = "item_score_1" },
	{ threshold = 6000, itemName = "item_score_2" },
	{ threshold = 9000, itemName = "item_score_3" },
	{ threshold = 12000, itemName = "item_score_4" },
}

local function isTruthyFlag(val)
	return val == true or val == 1 or val == "1"
end

local function neutralizeOldUnit(oldUnit)
	oldUnit._swapping = true
	oldUnit._selling = true
	oldUnit:Stop()
	if oldUnit:HasAbility("build_base") then
		oldUnit:RemoveAbility("build_base")
	end
	oldUnit:AddNoDraw()
	oldUnit:SetAbsOrigin(OFFMAP_POS)
end

local function rollbackOldUnit(oldUnit, buildPoint, hadBuildBase)
	oldUnit._swapping = nil
	oldUnit._selling = nil
	oldUnit:SetAbsOrigin(buildPoint)
	oldUnit:RemoveNoDraw()
	if hadBuildBase and not oldUnit:HasAbility("build_base") then
		AbilityManager:AddAndSet(oldUnit, "build_base")
	end
end

local function consumeScoreMilestones(hero, ps)
	if not IsValidEntity(hero) then
		return
	end
	local score = ps.Score or 0
	for itemIndex = 0, 5 do
		local item = hero:GetItemInSlot(itemIndex)
		if item then
			local itemName = item:GetName()
			for _, milestone in ipairs(SCORE_MILESTONES) do
				if score >= milestone.threshold and itemName == milestone.itemName then
					ps.ItemNum = (ps.ItemNum or 0) + 1
					hero:RemoveItem(item)
					return
				end
			end
		end
	end
end

local function ensureHexSaleItem(unit)
	local unitName = unit:GetUnitName()
	if unitName == "npc_unit_R8_00_RT" or unitName == "npc_unit_R8_10_RT" then
		return
	end
	if not unit:HasItemInInventory("item_Sale_Build") then
		unit:SetHasInventory(true)
		local item = CreateItem("item_Sale_Build", nil, nil)
		if item then
			unit:AddItem(item)
		end
	end
end

local function scheduleDeferredRemove(oldUnit)
	GameRules:GetGameModeEntity():SetContextThink(DoUniqueString("remove_swapped_build"), function()
		if IsValidEntity(oldUnit) then
			UTIL_Remove(oldUnit)
		end
		return nil
	end, REMOVE_DELAY)
end

local function scheduleStonehold(newUnit)
	newUnit:SetContextThink(DoUniqueString("build_stonehold"), function()
		if IsValidEntity(newUnit) and newUnit:IsAlive() and not newUnit._swapping and not newUnit._selling then
			local buildBase = newUnit:FindAbilityByName("build_base")
			if buildBase then
				buildBase:ApplyDataDrivenModifier(newUnit, newUnit, "modifier_buildbase_partic", nil)
			end
		end
		return nil
	end, STONEHOLD_DELAY)
end

-- Crash-free replacement for DataDriven ReplaceUnit on statue build/upgrade abilities.
-- Matches the verified SaleBuild safety pattern: neutralize old unit immediately,
-- spawn and initialize replacement, then remove old unit after 0.03s.
function BuildSwap:Replace(keys)
	local oldUnit = keys and keys.caster
	if not IsValidEntity(oldUnit) or oldUnit._swapping or oldUnit._selling or oldUnit._buildRolledBack then
		return nil
	end

	local unitName = keys.UnitName
	if type(unitName) ~= "string" or unitName == "" then
		print("[BuildSwap] Missing UnitName for caster: " .. tostring(oldUnit:GetUnitName()))
		return nil
	end

	local pid = oldUnit:GetPlayerOwnerID()
	local team = oldUnit:GetTeamNumber()
	local playerPosition = PlayerCalc:GetPlayerPositionByID(pid)
	local ps = playerPosition and PlayerS[playerPosition]
	if not ps then
		print("[BuildSwap] Missing PlayerS entry for pid=" .. tostring(pid))
		return nil
	end

	local ability = keys.ability
	local abLevel = 0
	local cost = 0
	local food = 0
	if ability then
		abLevel = math.max(0, ability:GetLevel() - 1)
		cost = ability:GetGoldCost(abLevel) or 0
		food = ability:GetManaCost(abLevel) or 0
	end

	-- Snapshot all state before neutralizing oldUnit
	local buildPoint = oldUnit:GetAbsOrigin()
	local forward = oldUnit:GetForwardVector()
	local oldOwner = oldUnit:GetOwner()
	local oldSale = oldUnit:GetContext("Sale") or 0
	local oldFood = oldUnit:GetContext("Food") or 0
	local oldScore = oldUnit:GetContext("Score") or 0
	local hadBuildBase = oldUnit:HasAbility("build_base")
	local hero = ps.Hero
	local player = PlayerResource:GetPlayer(pid)
	local isHex = (keys.Mode == "hex") or (keys.hex ~= nil and keys.hex ~= "")
	local shouldRemoveX = isTruthyFlag(keys.RemoveX)

	neutralizeOldUnit(oldUnit)

	local newUnit = UnitManager:CreateUnitByName(unitName, buildPoint, false, pid, team)
	if not IsValidEntity(newUnit) then
		print("[BuildSwap] Failed to spawn replacement unit: " .. unitName)
		rollbackOldUnit(oldUnit, buildPoint, hadBuildBase)
		if ability and oldUnit._reservedBuild == ability then
			-- Stop 在替换期间触发的中断被屏蔽。先恢复旧单位，再退还这次建造的消耗。
			require("building/construction").CancelBuild(keys)
			oldUnit._buildRolledBack = true
		end
		return nil
	end
	oldUnit._reservedBuild = nil

	if IsValidEntity(oldOwner) then
		newUnit:SetOwner(oldOwner)
	elseif IsValidEntity(hero) then
		newUnit:SetOwner(hero)
	end
	newUnit:SetControllableByPlayer(pid, true)

	if isHex and keys.hex == "hex_Q3" then
		ps.hex_Q3 = true
	end

	if not ps.NewBuild then
		ps.NewBuild = {}
	end
	table.insert(ps.NewBuild, newUnit)

	newUnit:SetContextNum("Sale", oldSale + cost, 0)
	newUnit:SetContextNum("Food", oldFood + food, 0)
	newUnit:SetContextNum("Score", oldScore + cost, 0)

	if isHex then
		ensureHexSaleItem(newUnit)
		local techName = string.sub(unitName, -5, -1)
		newUnit:AddAbility(techName)
	else
		building_tech:ApplyTechSkills(newUnit)
		scheduleStonehold(newUnit)
	end

	ps.Score = (ps.Score or 0) + cost
	if PlayerResource:GetTeam(pid) == DOTA_TEAM_BADGUYS then
		GameRules.RightScore = (GameRules.RightScore or 0) + cost
	else
		GameRules.LeftScore = (GameRules.LeftScore or 0) + cost
	end

	consumeScoreMilestones(hero, ps)

	newUnit:SetMoveCapability(DOTA_UNIT_CAP_MOVE_NONE)
	newUnit:SetAttackCapability(DOTA_UNIT_CAP_NO_ATTACK)
	newUnit:SetBaseManaRegen(60)
	newUnit:SetBaseHealthRegen(800)
	local modelScale = newUnit:GetModelScale()
	newUnit:SetModelScale(modelScale + 0.25)
	ResolveNPCPositions(newUnit:GetAbsOrigin(), 64)

	local groundPos = GetGroundPosition(buildPoint, newUnit)
	newUnit:SetOrigin(Vector(buildPoint.x, buildPoint.y, groundPos.z + 30))
	newUnit:SetForwardVector(forward)

	if player then
		EmitSoundOnClient("challenge.success", player)
	end

	if shouldRemoveX and type(RemoveX) == "function" then
		RemoveX({ target = newUnit })
	end

	scheduleDeferredRemove(oldUnit)
	return newUnit
end

-- DataDriven RunScript entry point.
function BuildSwap_Replace(keys)
	return BuildSwap:Replace(keys)
end
