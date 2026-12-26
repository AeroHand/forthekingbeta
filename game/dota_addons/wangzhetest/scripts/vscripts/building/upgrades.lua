local channel = require("building/channel_cost")
local Upgrades = {}

local function crystalCost(cost)
	local amount = cost.ability:GetManaCost(cost.level - 1)
	if cost.player.Lumber < amount then return "#NoEnoughLumber" end
	return nil, amount
end

function Upgrades.startResearch(keys)
	-- 两级科技共用开始回调，完成时按实际技能名区分。
	channel.start(keys, nil, crystalCost)
end

Upgrades.cancelUpgrade = channel.cancel

local function replaceAbility(caster, name, nextAbility)
	caster:RemoveAbility(name)
	AbilityManager:AddAndSet(caster, nextAbility)
end

local function completeResearch(keys, tier, nextAbility, unlock)
	local name = "techlevel_" .. tier
	local cost = channel.finish(keys, name)
	if not cost then return end
	local ps = cost.player
	local hero = ps.Hero
	if not IsValidEntity(hero) then
		channel.refund(cost)
		return
	end
	replaceAbility(keys.caster, name, nextAbility)
	for i = 0, 8 do
		local item = hero:GetItemInSlot(i)
		if item and item:GetName() == unlock then
			ps.ItemNum = ps.ItemNum + 1
			hero:RemoveItem(item)
			break
		end
	end
	ps.TechLevel = tier
	HudFeedback:ShowMessage(cost.pid, "#UpTechLevel" .. tier, "ui.npe_objective_complete")
end

function Upgrades.UpTechLevelSuccess1(keys)
	completeResearch(keys, 1, "techlevel_2", "item_score_5")
end

function Upgrades.UpTechLevelSuccess2(keys)
	completeResearch(keys, 2, "legion_nice", "item_score_6")
end

local function foodCost(cost)
	local ps = cost.player
	if ps.FullFood >= 288 then return "#MaxFullFood" end
	local tier = string.sub(cost.ability:GetAbilityName(), -1)
	if tier == "2" and ps.TechLevel < 1 then return "#NeedTechLevel1" end
	if tier == "3" and ps.TechLevel < 2 then return "#NeedTechLevel2" end
	return crystalCost(cost)
end

function Upgrades.UpFoodStart(keys)
	channel.start(keys, "food", foodCost)
end

function Upgrades.UpFoodSuccess(keys)
	local cost = channel.finish(keys, "food")
	if not cost then return end
	local name = keys.ability:GetAbilityName()
	if cost.level == 7 then
		local tier = string.sub(name, -1)
		if tier == "1" then
			replaceAbility(keys.caster, name, "Up_Food2")
		elseif tier == "2" then
			replaceAbility(keys.caster, name, "Up_Food3")
		end
	else
		keys.ability:SetLevel(cost.level + 1)
	end
	cost.player.FullFood = cost.player.FullFood + keys.upfoodcount
	HudFeedback:ShowMessage(cost.pid, "#UpFoodFinish", "ui.npe_objective_complete")
end

local function techCost(cost)
	local ps = cost.player
	if ps.Tech >= 16 then return "#MaxTechLevel" end
	if ps.Score <= 2000 then return "#NoEnoughScore2000" end
	local reason, amount = crystalCost(cost)
	if reason then return reason end
	if ps.Tech >= 4 and ps.TechLevel < 1 then return "#NeedTechLevel1" end
	if ps.Tech >= 8 and ps.TechLevel < 2 then return "#NeedTechLevel2" end
	return nil, amount
end

function Upgrades.UpTechStart(keys)
	channel.start(keys, "tech", techCost)
end

function Upgrades.UpTechSuccess(keys)
	local cost = channel.finish(keys, "tech")
	if not cost then return end
	local ps = cost.player
	local name = keys.ability:GetAbilityName()
	ps.Tech = ps.Tech + 1
	keys.ability:SetLevel(cost.level + 1)
	HudFeedback:ShowMessage(cost.pid, "#UpTechFinish", "ui.npe_badge")
	-- 原技能链在两个节点都切换到 Up_Tech3。
	if ps.Tech == 4 or ps.Tech == 8 then
		replaceAbility(keys.caster, name, "Up_Tech3")
	end
end

local function farmerCost(cost)
	local ps = cost.player
	if ps.FarmerNum >= 8 then return "#MaxFarmerNum" end
	if ps.CurFood + 1 > ps.FullFood then return "#NoEnoughFood" end
	if ps.FarmerNum < 4 then
		if ps.Score < 600 then return "#NoEnoughScore600" end
	elseif ps.Score < 1000 then
		return "#NoEnoughScore1000"
	end
	return nil, nil, 1
end

function Upgrades.UpFarmerStart(keys)
	channel.start(keys, "farmer", farmerCost)
end

Upgrades.UpFarmerCancel = channel.cancel

function Upgrades.UpFarmerSuccess(keys)
	local cost = channel.finish(keys, "farmer")
	if not cost then return end
	local pid, ps = cost.pid, cost.player
	local count = ps.FarmerNum
	local spawn = Entities:FindByName(nil, "player_" .. cost.position .. "_farmer_" .. (count + 1))
	local farmer = IsValidEntity(spawn) and UnitManager:CreateUnitByName(
		"npc_dummy_farmer", spawn:GetAbsOrigin(), false, pid, PlayerResource:GetTeam(pid))
	if not farmer or not IsValidEntity(farmer) then
		channel.refund(cost)
		return
	end
	keys.ability:SetLevel(count)
	ps.FarmerNum = count + 1
	table.insert(ps.Farmer, farmer)
	HudFeedback:ShowMessage(pid, "#UpFarmerFinish", "compendium_levelup")
end

return Upgrades
