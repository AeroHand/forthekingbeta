local Construction = {}
local goldLedger = require("core/gold")

local function addSaleItem(unit, unitName)
	if unit:HasItemInInventory("item_Sale_Build")
		or unitName == "npc_unit_R8_00_RT" or unitName == "npc_unit_R8_10_RT" then
		return
	end
	unit:SetHasInventory(true)
	local item = CreateItem("item_Sale_Build", nil, nil)
	unit:AddItem(item)
end

-- 绑定到 config/tech_tree.lua（经 mode/player_setup.lua）创建的 building_tech，BuildSwap 也通过该方法装配升级技能。
function Construction.ApplyTechSkills(self, unit)
	local name = unit:GetUnitName()
	local tech = string.sub(name, -8, -4)
	local upgrades = self.t_tech[tech]
	if upgrades then
		for _, abilityName in pairs(upgrades) do
			AbilityManager:AddAndSet(unit, abilityName)
		end
	end
	if string.sub(name, 10, 10) ~= "X" then
		addSaleItem(unit, name)
	end
	AbilityManager:AddAndSet(unit, "build_base")
	unit:AddAbility(tech)
end

-- 预占发生在所有校验之前。Stop 可以同步触发 CancelBuild，不能在这里再退。
local function reserveFood(keys)
	local pid = keys.caster:GetPlayerOwnerID()
	local ps = PlayerS[PlayerCalc:GetPlayerPositionByID(pid)]
	local ability = keys.ability
	local food = ability:GetManaCost(ability:GetLevel() - 1)
	-- 仅已开始的建造可在创建失败时走中断退款。下一次施法重置防重标记。
	keys.caster._reservedBuild = ability
	keys.caster._buildRolledBack = nil
	ps.CurFood = ps.CurFood + food
	return pid, ps, ps.CurFood > ps.FullFood
end

local function rejectFood(caster, pid)
	HudFeedback:ShowMessage(pid, "#NoEnoughFood", "General.NoGold")
	caster:Stop()
end

function Construction.conditions(keys)
	local pid, ps, overLimit = reserveFood(keys)
	if overLimit then
		rejectFood(keys.caster, pid)
	end
	if ps.Abhere then
		local abilityName = keys.ability:GetAbilityName()
		if abilityName == "R8_00" or abilityName == "R8_10" then
			HudFeedback:ShowMessage(pid, "#NoTowerAfterGushou", "")
			keys.caster:Stop()
		end
	end
end

function Construction.CanFinishBuild(keys)
	local oldBuild = keys and keys.caster
	-- 出售与替换会主动 Stop，不能把它们当作玩家中断再次退款。
	if not IsValidEntity(oldBuild) or oldBuild._swapping or oldBuild._selling or oldBuild._buildRolledBack then
		return false
	end
	-- 热载前开始的建造没有预占记录。已记录时只接受当前技能的中断或完成。
	return oldBuild._reservedBuild == nil or oldBuild._reservedBuild == keys.ability
end

function Construction.CancelBuild(keys)
	if not Construction.CanFinishBuild(keys) or not keys.ability then return end
	local oldBuild = keys.caster
	oldBuild._reservedBuild = nil
	oldBuild._buildRolledBack = true
	local pid = oldBuild:GetPlayerOwnerID()
	local position = PlayerCalc:GetPlayerPositionByID(pid)
	local ability = keys.ability
	local level = ability:GetLevel() - 1
	local food = ability:GetManaCost(level)
	local cost = ability:GetGoldCost(level)
	goldLedger.credit(pid, cost)
	PlayerS[position].CurFood = PlayerS[position].CurFood - food
end

function Construction.Xconditions(keys)
	local pid, ps, overLimit = reserveFood(keys)
	local need = keys.ability:GetSpecialValueFor("NeedScore")
	local score = ps.Score
	if overLimit then
		rejectFood(keys.caster, pid)
	end
	if score < need then
		HudFeedback:ShowMessage(pid, "#NoEnoughScore" .. need, "General.NoGold")
		keys.caster:Stop()
	end
end

function Construction.hex_conditions(keys)
	local pid, ps, overLimit = reserveFood(keys)
	if ps.hex_Q3 == true then
		HudFeedback:ShowMessage(pid, "#HaveHEX", "General.NoGold")
		keys.caster:Stop()
	end
	if overLimit then
		rejectFood(keys.caster, pid)
	end
end

local scoreRequired = {
	item_score_1 = 880,
	item_score_2 = 6000,
	item_score_3 = 9000,
	item_score_4 = 12000,
}

function Construction.unlockScoreSlots(hero, ps)
	if not IsValidEntity(hero) or ps.Score < scoreRequired.item_score_1 then
		return
	end
	-- 逐个消耗已满足的封印，覆盖测试图的初始兵力及旧局背包。
	for i = 8, 0, -1 do
		local item = hero:GetItemInSlot(i)
		if item then
			local threshold = scoreRequired[item:GetName()]
			if threshold and ps.Score >= threshold then
				ps.ItemNum = (ps.ItemNum or 0) + 1
				hero:RemoveItem(item)
			end
		end
	end
end

function Construction.ConfigureStatueCombat(unit)
	unit:SetMoveCapability(DOTA_UNIT_CAP_MOVE_NONE)
	unit:SetAttackCapability(DOTA_UNIT_CAP_NO_ATTACK)
	if unit.SetIdleAcquire then
		unit:SetIdleAcquire(false)
	end
	if unit.SetAcquisitionRange then
		unit:SetAcquisitionRange(0)
	end
	if unit:HasAbility("AandD") then
		unit:RemoveAbility("AandD")
	end
	if unit.RemoveModifierByName then
		unit:RemoveModifierByName("modifier_common_dont_touch_me")
	end
end

-- 兼容已有 target 的旧回调。当前 KV 的建造成功路径由 systems/build_swap.lua 创建替换单位。
local function finishExistingTarget(keys, isHex)
	local old, unit = keys.caster, keys.target
	local pid = unit:GetPlayerOwnerID()
	local player = PlayerResource:GetPlayer(pid)
	local ps = PlayerS[PlayerCalc:GetPlayerPositionByID(pid)]
	local name = isHex and unit:GetUnitName()
	local point = old:GetAbsOrigin()
	local ability = keys.ability
	local level = ability:GetLevel() - 1
	local cost, food = ability:GetGoldCost(level), ability:GetManaCost(level)
	local oldSale, oldFood, oldScore = old:GetContext("Sale"), old:GetContext("Food"), old:GetContext("Score")
	local hero = ps.Hero

	if isHex and keys.hex == "hex_Q3" then
		ps.hex_Q3 = true
	end
	table.insert(ps.NewBuild, unit)
	unit:SetContextNum("Sale", oldSale + cost, 0)
	unit:SetContextNum("Food", oldFood + food, 0)
	unit:SetContextNum("Score", oldScore + cost, 0)

	if isHex then
		addSaleItem(unit, name)
		unit:AddAbility(string.sub(name, -5, -1))
	else
		building_tech:ApplyTechSkills(unit)
		unit:SetContextThink(DoUniqueString("build_stonehold"), function()
			if IsValidEntity(unit) and unit:IsAlive() then
				unit:FindAbilityByName("build_base"):ApplyDataDrivenModifier(unit, unit, "modifier_buildbase_partic", nil)
			end
		end, 2.6)
	end

	ps.Score = ps.Score + cost
	if PlayerResource:GetTeam(pid) == DOTA_TEAM_BADGUYS then
		GameRules.RightScore = GameRules.RightScore + cost
	else
		GameRules.LeftScore = GameRules.LeftScore + cost
	end
	Construction.unlockScoreSlots(hero, ps)

	Construction.ConfigureStatueCombat(unit)
	unit:SetBaseManaRegen(60)
	unit:SetBaseHealthRegen(800)
	unit:SetModelScale(unit:GetModelScale() + 0.25)
	ResolveNPCPositions(unit:GetAbsOrigin(), 64)
	local ground = GetGroundPosition(point, unit)
	unit:SetOrigin(Vector(point.x, point.y, ground.z + 30))
	EmitSoundOnClient("challenge.success", player)
end

function Construction.buildbuilding(keys)
	finishExistingTarget(keys, false)
end

function Construction.hex_build(keys)
	finishExistingTarget(keys, true)
end

return Construction
