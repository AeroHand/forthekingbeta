local Sale = {}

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

local function refund(pid, player, base, balance, amount)
	PlayerResource:SetGold(pid, balance + amount, false)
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
	local balance = PlayerResource:GetGold(pid)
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
	refund(pid, player, base, balance, amount)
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

function Sale.NiCeStart(keys)
	local caster, target = keys.caster, keys.target
	local pid = caster:GetPlayerOwnerID()
	if not IsValidEntity(target) or target._selling then
		caster:Stop()
		return
	end
	if not target:HasItemInInventory("item_Sale_Build") or target:GetPlayerOwnerID() ~= pid then
		BTFGeneral:ShowError(pid, "#CantTarget", "General.NoGold")
		caster:Stop()
	end
end

function Sale.NiCeSuccess(keys)
	local unit, caster = keys.target, keys.caster
	local pid = caster:GetPlayerOwnerID()
	local player = PlayerResource:GetPlayer(pid)
	local position = PlayerCalc:GetPlayerPositionByID(pid)
	if not IsValidEntity(unit) or unit._selling then
		return
	end
	if not position or not PlayerS[position] then
		return
	end

	-- 指挥官回收按完整 Score 退款。被移除的是目标而非施法者，可以当场移除。
	unit._selling = true
	local balance = PlayerResource:GetGold(pid)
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
	refund(pid, player, base, balance, score)
	PlayerS[position].CurFood = PlayerS[position].CurFood - food
	PlayerS[position].Score = PlayerS[position].Score - score
	unit:RemoveSelf()
	caster:RemoveAbility("legion_nice")
	subtractTeamScore(pid, score)
end

return Sale
