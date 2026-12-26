local Upgrades = {}

local function owner(caster)
	local pid = caster:GetPlayerOwnerID()
	local position = PlayerCalc:GetPlayerPositionByID(pid)
	return pid, PlayerS[position], position
end

local function reject(caster, pid, reason)
	BTFGeneral:ShowError(pid, reason, "General.NoGold")
	caster:Stop()
end

-- 引导被 Stop 打断后，取消回调会退还预扣资源。开始回调即使触发 Stop 也须完成原扣款。
function Upgrades.startResearch(keys)
	local pid, ps = owner(keys.caster)
	local ability = keys.ability
	local cost = ability:GetManaCost(ability:GetLevel() - 1)
	if ps.Lumber < cost then
		reject(keys.caster, pid, "#NoEnoughLumber")
	end
	ps.Lumber = ps.Lumber - cost
end

function Upgrades.cancelUpgrade(keys)
	local pid, ps = owner(keys.caster)
	local gold = PlayerResource:GetGold(pid)
	local ability = keys.ability
	local level = ability:GetLevel() - 1
	local goldCost = ability:GetGoldCost(level)
	local crystalCost = ability:GetManaCost(level)
	ps.Lumber = ps.Lumber + crystalCost
	PlayerResource:SetGold(pid, gold + goldCost, false)
	ability:EndCooldown()
end

local function replaceAbility(caster, name, nextAbility)
	caster:RemoveAbility(name)
	caster:AddAbility(nextAbility)
	caster:FindAbilityByName(nextAbility):SetLevel(1)
end

local function completeResearch(keys, tier, nextAbility, unlock)
	local pid, ps = owner(keys.caster)
	local name = keys.ability:GetAbilityName()
	local hero = ps.Hero
	replaceAbility(keys.caster, name, nextAbility)
	for i = 0, 5 do
		local item = hero:GetItemInSlot(i)
		if item and item:GetName() == unlock then
			ps.ItemNum = ps.ItemNum + 1
			hero:RemoveItem(item)
			break
		end
	end
	ps.TechLevel = tier
	BTFGeneral:ShowError(pid, "#UpTechLevel" .. tier, "ui.npe_objective_complete")
end

function Upgrades.UpTechLevelSuccess1(keys)
	completeResearch(keys, 1, "techlevel_2", "item_score_5")
end

function Upgrades.UpTechLevelSuccess2(keys)
	completeResearch(keys, 2, "legion_nice", "item_score_6")
end

function Upgrades.UpFoodStart(keys)
	local caster, ability = keys.caster, keys.ability
	local pid, ps = owner(caster)
	local lumber = ps.Lumber
	local cost = ability:GetManaCost(ability:GetLevel() - 1)
	local tier = string.sub(ability:GetAbilityName(), -1)
	if ps.FullFood < 288 then
		if tier == "2" and ps.TechLevel < 1 then
			reject(caster, pid, "#NeedTechLevel1")
		end
		if tier == "3" and ps.TechLevel < 2 then
			reject(caster, pid, "#NeedTechLevel2")
		end
		if lumber < cost then
			reject(caster, pid, "#NoEnoughLumber")
		end
	else
		reject(caster, pid, "#MaxFullFood")
	end
	ps.Lumber = ps.Lumber - cost
end

function Upgrades.UpFoodSuccess(keys)
	local pid, ps = owner(keys.caster)
	local name = keys.ability:GetAbilityName()
	local level = keys.ability:GetLevel()
	if level == 7 then
		local tier = string.sub(name, -1)
		if tier == "1" then
			replaceAbility(keys.caster, name, "Up_Food2")
		elseif tier == "2" then
			replaceAbility(keys.caster, name, "Up_Food3")
		end
	else
		keys.ability:SetLevel(level + 1)
	end
	ps.FullFood = ps.FullFood + keys.upfoodcount
	BTFGeneral:ShowError(pid, "#UpFoodFinish", "ui.npe_objective_complete")
end

function Upgrades.UpTechStart(keys)
	local caster, ability = keys.caster, keys.ability
	local pid, ps = owner(caster)
	local tech = ps.Tech
	local cost = ability:GetManaCost(ability:GetLevel() - 1)
	if tech >= 16 then
		reject(caster, pid, "#MaxTechLevel")
	elseif ps.Score <= 2000 then
		reject(caster, pid, "#NoEnoughScore2000")
	elseif ps.Lumber < cost then
		reject(caster, pid, "#NoEnoughLumber")
	else
		if tech >= 4 and ps.TechLevel < 1 then
			reject(caster, pid, "#NeedTechLevel1")
		end
		if tech >= 8 and ps.TechLevel < 2 then
			reject(caster, pid, "#NeedTechLevel2")
		end
	end
	ps.Lumber = ps.Lumber - cost
end

function Upgrades.UpTechSuccess(keys)
	local caster, ability = keys.caster, keys.ability
	local pid, ps = owner(caster)
	local name = ability:GetAbilityName()
	ps.Tech = ps.Tech + 1
	ability:SetLevel(ability:GetLevel() + 1)
	BTFGeneral:ShowError(pid, "#UpTechFinish", "ui.npe_badge")
	-- 原技能链在两个节点都切换到 Up_Tech3。
	if ps.Tech == 4 or ps.Tech == 8 then
		caster:RemoveAbility(name)
		AbilityManager:AddAndSet(caster, "Up_Tech3")
	end
end

function Upgrades.UpFarmerStart(keys)
	local caster = keys.caster
	local pid, ps = owner(caster)
	local count = ps.FarmerNum
	ps.CurFood = ps.CurFood + 1
	if count >= 8 then
		reject(caster, pid, "#MaxFarmerNum")
		ps.FarmerNum = 8
	elseif ps.CurFood > ps.FullFood then
		reject(caster, pid, "#NoEnoughFood")
	elseif count < 4 then
		if ps.Score < 600 then
			reject(caster, pid, "#NoEnoughScore600")
		end
	elseif ps.Score < 1000 then
		reject(caster, pid, "#NoEnoughScore1000")
	end
end

function Upgrades.UpFarmerCancel(keys)
	local pid, ps = owner(keys.caster)
	local gold = PlayerResource:GetGold(pid)
	PlayerResource:SetGold(pid, gold + 70, false)
	ps.CurFood = ps.CurFood - 1
	keys.ability:EndCooldown()
end

function Upgrades.UpFarmerSuccess(keys)
	local pid, ps, position = owner(keys.caster)
	local count = ps.FarmerNum
	keys.ability:SetLevel(count)
	ps.FarmerNum = ps.FarmerNum + 1
	local spawn = Entities:FindByName(nil, "player_" .. tostring(position) .. "_farmer_" .. tostring(count + 1))
	local farmer = UnitManager:CreateUnitByName("npc_dummy_farmer", spawn:GetAbsOrigin(), false, pid, PlayerResource:GetTeam(pid))
	table.insert(ps.Farmer, farmer)
	BTFGeneral:ShowError(pid, "#UpFarmerFinish", "compendium_levelup")
end

return Upgrades
