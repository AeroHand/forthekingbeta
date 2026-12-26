local Sale = {}
local goldLedger = require("core/gold")

local function restoreBase(point, pid, team)
	local base = UnitManager:CreateUnitByName("npc_dummy_build_base", point, false, pid, team)
	if not IsValidEntity(base) then return nil end
	base:SetControllableByPlayer(pid, true)
	local ground = GetGroundPosition(point, base)
	base:SetOrigin(Vector(point.x, point.y, ground.z + 25.15))
	base:SetContextNum("Score", 0, 0)
	base:SetContextNum("Sale", 0, 0)
	base:SetContextNum("Food", 0, 0)
	base:SetBaseManaRegen(20)
	return base
end

local function refund(pid, player, base, amount)
	goldLedger.credit(pid, amount)
	PopupGoldGain(base, math.floor(amount))
	if player then
		EmitSoundOnClient("General.CoinsBig", player)
	end
end

local function subtractTeamScore(pid, score)
	if PlayerResource:GetTeam(pid) == DOTA_TEAM_BADGUYS then
		GameRules.RightScore = GameRules.RightScore - score
	else
		GameRules.LeftScore = GameRules.LeftScore - score
	end
end

function Sale.SaleBuild(keys)
	local unit = keys.caster
	if not IsValidEntity(unit) or unit._selling then
		return
	end
	local pid = unit:GetPlayerOwnerID()
	local team = unit:GetTeamNumber()
	local player = PlayerResource:GetPlayer(pid)
	local position = PlayerCalc:GetPlayerPositionByID(pid)
	if not position or not PlayerS[position] then
		return
	end

	-- 先标记再 Stop，防止中断回调重复退款。延迟回收期间旧雕像不再参与建造和回合结算。
	unit._selling = true
	local point = unit:GetAbsOrigin()
	local amount = unit:GetContext("Sale") or 0
	local food = unit:GetContext("Food") or 0
	local score = unit:GetContext("Score") or 0
	local name = unit:GetUnitName()
	unit:Stop()
	local hadBuildBase = unit:HasAbility("build_base")
	if hadBuildBase then
		unit:RemoveAbility("build_base")
	end
	unit:AddNoDraw()
	unit:SetAbsOrigin(Vector(0, 0, -5000))

	local base = restoreBase(point, pid, team)
	if not base then
		unit:SetAbsOrigin(point)
		unit:RemoveNoDraw()
		if hadBuildBase then AbilityManager:AddAndSet(unit, "build_base") end
		unit._selling = nil
		return
	end
	if name == "npc_unit_Q3_2z" then
		PlayerS[position].hex_Q3 = false
	end
	if GameRules:State_Get() < DOTA_GAMERULES_STATE_GAME_IN_PROGRESS then
		table.insert(PlayerS[position].Build, base)
	end
	playerstarts:RollBuilds(base)
	refund(pid, player, base, amount)
	PlayerS[position].CurFood = PlayerS[position].CurFood - food
	PlayerS[position].Score = PlayerS[position].Score - score
	subtractTeamScore(pid, score)

	-- 售卖物品仍在运行 OnSpellStart，必须等本次调用结束再移除施法者。
	GameRules:GetGameModeEntity():SetContextThink(DoUniqueString("remove_sold_build"), function()
		if IsValidEntity(unit) then
			UTIL_Remove(unit)
		end
		return nil
	end, 0.03)
end

local function canReclaim(unit, pid)
	-- 引导期间雕像可能被出售、升级或转交。完成时必须仍是自己的可售雕像。
	return IsValidEntity(unit) and not unit._selling and not unit._swapping and unit:IsAlive()
		and unit:GetPlayerOwnerID() == pid and unit:HasItemInInventory("item_Sale_Build")
end

local function releaseReclaim(caster)
	local cast = caster._reclaim
	caster._reclaim = nil
	if cast and IsValidEntity(cast.target) then
		cast.target:RemoveModifierByNameAndCaster("modifier_nice_buff", caster)
	end
	return cast
end

function Sale.NiCeStart(keys)
	local caster, target = keys.caster, keys.target
	if not IsValidEntity(caster) then return end
	releaseReclaim(caster)
	local pid = caster:GetPlayerOwnerID()
	if not IsValidEntity(keys.ability) or not canReclaim(target, pid) then
		HudFeedback:ShowMessage(pid, "#CantTarget", "General.NoGold")
		caster:Stop()
		return
	end
	caster._reclaim = {ability = keys.ability, target = target, pid = pid}
	-- 引导完成与中断事件都可能没有 TARGET。只锁合法目标，施法者被移除时也能自然解锁。
	keys.ability:ApplyDataDrivenModifier(caster, target, "modifier_nice_buff", {
		duration = keys.ability:GetChannelTime()
	})
end

local function takeReclaim(keys)
	local caster = keys.caster
	if not IsValidEntity(caster) then return end
	local cast = caster._reclaim
	if not cast or cast.ability ~= keys.ability or (keys.target and keys.target ~= cast.target) then return end
	return releaseReclaim(caster)
end

function Sale.NiCeCancel(keys)
	takeReclaim(keys)
end

function Sale.NiCeSuccess(keys)
	local cast = takeReclaim(keys)
	if not cast then return end
	local unit, caster, pid = cast.target, keys.caster, cast.pid
	if pid < 0 or caster:GetPlayerOwnerID() ~= pid or not canReclaim(unit, pid) then return end
	local position = PlayerCalc:GetPlayerPositionByID(pid)
	local owner = position and PlayerS[position]
	-- 研究所完成二级研究后也会获得一次回收。
	if not owner or (owner.Hero ~= caster and owner.Lib ~= caster) or not IsValidEntity(keys.ability)
		or caster:FindAbilityByName("legion_nice") ~= keys.ability then return end
	local player = PlayerResource:GetPlayer(pid)

	-- 指挥官回收按完整 Score 退款。被移除的是目标而非施法者，可以当场移除。
	unit._selling = true
	local point = unit:GetAbsOrigin()
	local food = unit:GetContext("Food") or 0
	local score = unit:GetContext("Score") or 0
	local isHex = unit:GetUnitName() == "npc_unit_Q3_2z"
	local base = restoreBase(point, pid, PlayerResource:GetTeam(pid))
	if not base then
		unit._selling = nil
		return
	end
	if isHex then
		PlayerS[position].hex_Q3 = false
	end
	playerstarts:RollBuilds(base)
	refund(pid, player, base, score)
	PlayerS[position].CurFood = PlayerS[position].CurFood - food
	PlayerS[position].Score = PlayerS[position].Score - score
	unit:RemoveSelf()
	caster:RemoveAbility("legion_nice")
	subtractTeamScore(pid, score)
end

return Sale
