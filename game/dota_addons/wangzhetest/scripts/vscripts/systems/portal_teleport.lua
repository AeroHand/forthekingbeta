-- 地图触发器按实际路线引导部队，突破收益和固守状态仍按购买者的位置结算。
local goldLedger = require("core/gold")
local attackMove = require("systems/attack_move")

local function activeUnit(trigger, team)
	local unit = trigger and trigger.activator
	if not IsValidEntity(unit) or not unit:IsAlive() then return end
	if team and unit:GetTeamNumber() ~= team then return end
	if GameRules:State_Get() >= DOTA_GAMERULES_STATE_POST_GAME then return end
	return unit
end

local function ownerPosition(unit)
	local pid = unit:GetPlayerOwnerID()
	if not pid or pid < 0 then return end
	local position = PlayerCalc:GetPlayerPositionByID(pid)
	local owner = position and PlayerS[position]
	if not owner or owner.playerid ~= pid then return end
	if PlayerResource:GetTeam(pid) ~= unit:GetTeamNumber() then return end
	return position, owner
end

local function credit(player, amount, target)
	goldLedger.credit(player.playerid, amount)
	player.MVP_TotalGold = player.MVP_TotalGold + amount
	if target and IsValidEntity(target) then PopupGoldGain(target, amount) end
end

local function awardFirstBlood(team, message)
	_G.FirstBlood = true
	EmitGlobalSound("announcer_killing_spree_announcer_1stblood_01")
	for _, position in pairs(AllPlayers) do
		local teammate = PlayerS[position]
		if PlayerResource:GetTeam(teammate.playerid) == team then
			credit(teammate, 28, teammate.Hero)
		end
	end
	GameRules:SendCustomMessage(message, -1, 0)
end

local function crossPortal(trigger, team)
	local unit = activeUnit(trigger, team)
	if not unit then return end
	local position, owner = ownerPosition(unit)
	if not position then return end

	local left = team == DOTA_TEAM_BADGUYS
	local exitName = left and "r_portal" or "l_portal"
	local exit = Entities:FindByName(nil, exitName .. RandomInt(1, 7))
	if not IsValidEntity(exit) then return end
	local point = exit:GetAbsOrigin()
	local eligible = not UnitManager:IsHire(unit) and not HasLabel(unit, "SummonUnit")
	if owner.Abhere then
		unit:SetHealth(unit:GetHealth() * 0.05)
	elseif eligible then
		local money = (unit:GetGoldBounty() or 0) * 2
		if money > 0 then
			-- 空位也有传送门，但只有实际对位玩家固守时才获得半额奖励。
			local defender = PlayerS[position + (left and -4 or 4)]
			owner.MVP_BreakGold = owner.MVP_BreakGold + money
			credit(owner, money, defender and defender.Portal)
			if defender and defender.playerid and defender.Abhere then
				credit(defender, money / 2)
			end
		end
	end

	-- 沿用左侧入口独有的相位和音效，以及双方出口原本的进攻方向。
	if left then unit:AddNewModifier(nil, nil, "modifier_phased", {duration = 0.3}) end
	FindClearSpaceForUnit(unit, point, true)
	if left then unit:EmitSound("Hero_KeeperOfTheLight.Recall.End") end
	local target = Vector(point.x + (left and -8000 or 8000), point.y, point.z)
	ExecuteOrderFromTable(attackMove.order(unit:entindex(), target))
	if _G.FirstBlood == false and eligible then
		awardFirstBlood(team, left and "#firstblood_right" or "#firstblood_left")
	end
end

local function OnStartLeft(trigger)
	crossPortal(trigger, DOTA_TEAM_BADGUYS)
end

local function OnStartRight(trigger)
	crossPortal(trigger, DOTA_TEAM_GOODGUYS)
end

local function StopHero(trigger)
	local hero = activeUnit(trigger)
	if not hero or not hero:IsHero() then return end
	local _, owner = ownerPosition(hero)
	if not owner or not owner.StartPoint then return end
	FindClearSpaceForUnit(hero, owner.StartPoint, true)
	HudFeedback:ShowMessage(owner.playerid, "#StopHeroWarning")
	hero:Stop()
end

local function approachPortal(trigger, team)
	local unit = activeUnit(trigger, team)
	if not unit then return end
	local lane = GetUnitLane(unit)
	if lane < 1 or lane > 4 then return end
	local right = team == DOTA_TEAM_GOODGUYS
	local enemy = PlayerS[lane + (right and 4 or 0)]
	local portal = enemy and enemy.Portal
	if not IsValidEntity(portal) then return end
	local point = portal:GetAbsOrigin() + Vector(right and 100 or -100, 0, 0)
	ExecuteOrderFromTable(attackMove.order(unit:entindex(), point))
end

local function order_portal_player(trigger)
	approachPortal(trigger, DOTA_TEAM_GOODGUYS)
end

local function order_portal_player2(trigger)
	approachPortal(trigger, DOTA_TEAM_BADGUYS)
end

return {
	OnStartLeft = OnStartLeft,
	OnStartRight = OnStartRight,
	StopHero = StopHero,
	order_portal_player = order_portal_player,
	order_portal_player2 = order_portal_player2,
}
