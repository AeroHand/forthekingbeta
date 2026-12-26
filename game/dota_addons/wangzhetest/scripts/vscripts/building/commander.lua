local Commander = {}

local function alive(unit)
	return IsValidEntity(unit) and unit:IsAlive() and not unit._selling and not unit._swapping
end

local function currentPlayer(caster)
	if not alive(caster) or GameRules:State_Get() >= DOTA_GAMERULES_STATE_POST_GAME then return end
	local pid = caster:GetPlayerOwnerID()
	local position = PlayerCalc:GetPlayerPositionByID(pid)
	local player = position and PlayerS[position]
	if not player or player.playerid ~= pid or player.Hero ~= caster then return end
	local team = position <= 4 and DOTA_TEAM_GOODGUYS or DOTA_TEAM_BADGUYS
	if caster:GetTeamNumber() ~= team or PlayerResource:GetTeam(pid) ~= team then return end
	return player, position
end

local function commander(keys, name)
	local player, position = currentPlayer(keys.caster)
	if player and IsValidEntity(keys.ability) and keys.caster:FindAbilityByName(name) == keys.ability then
		return player, position
	end
end

local function grantNice(caster)
	if caster:HasAbility("legion_nice") then return true end
	caster:AddAbility("legion_nice")
	local nice = caster:FindAbilityByName("legion_nice")
	if not IsValidEntity(nice) then return false end
	nice:SetLevel(1)
	return true
end

local function restoreNice(caster, name, player)
	caster:RemoveAbility(name)
	if currentPlayer(caster) ~= player or grantNice(caster) then return end
	-- 移除技能当帧若无法添加，只补试一次。已经换主或重建的指挥官不再补发。
	caster:SetContextThink("restore_legion_nice", function()
		if currentPlayer(caster) == player and not caster:HasAbility(name) then grantNice(caster) end
	end, 0)
end

-- 击杀、召唤和移除技能会触发嵌套事件。同一施法过程中只执行一次，结束后再换技能。
local function runCommand(keys, name, action)
	local caster = keys.caster
	local player = commander(keys, name)
	if not player or caster._executingCommand then return end
	local point = keys.target_points and keys.target_points[1]
	if action and not point then return end
	caster._executingCommand = true
	local used = not action or action(keys, point, player.playerid) ~= false
	if used and name ~= "fakabing" and commander(keys, name) == player then
		restoreNice(caster, name, player)
	end
	if IsValidEntity(caster) then caster._executingCommand = nil end
end

local function resumeAdvance(keys, location)
	local group = FindUnitsInRadius(keys.caster:GetTeamNumber(), location, nil, 200,
		DOTA_UNIT_TARGET_TEAM_BOTH, DOTA_UNIT_TARGET_BASIC, DOTA_UNIT_TARGET_FLAG_NONE, FIND_ANY_ORDER, true)
	for _, target in pairs(group) do
		if alive(target) and not target:HasAbility("build_base") and not target:IsChanneling() then
			local team = target:GetTeamNumber()
			if team == DOTA_TEAM_GOODGUYS or team == DOTA_TEAM_BADGUYS then
				local point = target:GetAbsOrigin()
				local x = team == DOTA_TEAM_GOODGUYS and 5120 or -5120
				ExecuteOrderFromTable({
					UnitIndex = target:entindex(),
					OrderType = DOTA_UNIT_ORDER_ATTACK_MOVE,
					AbilityIndex = 0,
					Position = Vector(x, point.y, point.z),
					Queue = 0,
				})
			end
		end
	end
end

function Commander.fangkabing(keys)
	runCommand(keys, "fakabing", resumeAdvance)
end

local function suppress(keys, point, pid)
	local caster = keys.caster
	local particle = ParticleManager:CreateParticle("particles/units/heroes/hero_legion_commander/legion_commander_odds.vpcf", PATTACH_ABSORIGIN, caster)
	ParticleManager:SetParticleControl(particle, 0, point)
	ParticleManager:SetParticleControlEnt(particle, 1, caster, PATTACH_CUSTOMORIGIN_FOLLOW, "attach_attack1", caster:GetOrigin(), true)
	ParticleManager:SetParticleControl(particle, 3, point)
	ParticleManager:SetParticleControl(particle, 4, Vector(600, 600, 600))
	ParticleManager:SetParticleControl(particle, 5, Vector(1, 0, 0))
	ParticleManager:SetParticleControl(particle, 6, point)
	ParticleManager:ReleaseParticleIndex(particle)

	local group = FindUnitsInRadius(caster:GetTeamNumber(), point, nil, 600, DOTA_UNIT_TARGET_TEAM_ENEMY,
		DOTA_UNIT_TARGET_BASIC, DOTA_UNIT_TARGET_FLAG_MAGIC_IMMUNE_ENEMIES, FIND_ANY_ORDER, true)
	for _, target in pairs(group) do
		if not alive(caster) or caster:GetPlayerOwnerID() ~= pid or not IsValidEntity(keys.ability) then break end
		if alive(target) and not target:HasAbility("build_base") and target:GetTeamNumber() ~= caster:GetTeamNumber() then
			target:Kill(keys.ability, caster)
		end
	end
	if alive(caster) then caster:EmitSound("Hero_LegionCommander.Overwhelming.Location") end
end

function Commander.zhenya(keys)
	runCommand(keys, "legion_zhenya", suppress)
end

local function holdError(player, position, target)
	if not alive(target) or target:GetUnitName() ~= "npc_dummy_build_base" or target._reservedBuild
		or target:IsChanneling() or target:GetPlayerOwnerID() ~= player.playerid
		or target:GetTeamNumber() ~= player.Hero:GetTeamNumber() then
		return "#CantTarget"
	end
	if (player.Score or 0) < 5000 then return "#NoEnoughScore5000" end
	local opponent = PlayerS[position <= 4 and position + 4 or position - 4]
	if player.Abhere or (opponent and (opponent.Abhere or opponent._placingMonument)) then
		return "#CantGushou"
	end
end

local function cancelHold(ability, pid, reason)
	if IsValidEntity(ability) then ability:EndCooldown() end
	if reason and IsValidEntity(PlayerResource:GetPlayer(pid)) then
		BTFGeneral:ShowError(pid, reason, "General.NoGold")
	end
end

function Commander.gushouStart(keys)
	local player, position = commander(keys, "legion_gushou")
	if not player or player._placingMonument then return end
	local caster, ability, target = keys.caster, keys.ability, keys.target
	local previous = caster._gushou
	if previous and previous.ability == ability and previous.target == target and previous.player == player then return end
	caster._gushou = nil
	local reason = holdError(player, position, target)
	if reason then
		caster:Stop()
		cancelHold(ability, player.playerid, reason)
		return
	end
	caster._gushou = {ability = ability, target = target, player = player, position = position, pid = player.playerid}
end

-- Stop、移除技能或创建实体都可能同步进入其他回调。每次引导只能取走一次。
-- 部分版本的 OnChannelSucceeded 只带施法者和技能，目标以开始时的句柄为准。
local function takeHold(keys)
	local caster = keys.caster
	if not IsValidEntity(caster) then return end
	local cast = caster._gushou
	if not cast or cast.ability ~= keys.ability or (keys.target and keys.target ~= cast.target) then return end
	caster._gushou = nil
	return cast
end

function Commander.gushouCancel(keys)
	local cast = takeHold(keys)
	if cast then cancelHold(cast.ability) end
end

local function validateHold(keys, cast)
	local player, position = commander(keys, "legion_gushou")
	if not player or player ~= cast.player or position ~= cast.position or player.playerid ~= cast.pid then return false end
	local reason = holdError(player, position, cast.target)
	return reason == nil, reason
end

function Commander.gushou(keys)
	local cast = takeHold(keys)
	if not cast then return end
	local valid, reason = validateHold(keys, cast)
	if not valid then return cancelHold(cast.ability, cast.pid, reason) end

	-- 同线允许双方同时开始。先完成者创建时暂占，失败不消耗地基、技能或固守机会。
	local player, pid = cast.player, cast.pid
	player._placingMonument = true
	local base = UnitManager:CreateUnitByName("npc_dummy_gushoubei", cast.target:GetAbsOrigin(), false, pid, PlayerResource:GetTeam(pid))
	player._placingMonument = nil
	if not alive(base) then return cancelHold(cast.ability, pid, "#CantTarget") end
	valid, reason = validateHold(keys, cast)
	if not valid then
		UTIL_Remove(base)
		return cancelHold(cast.ability, pid, reason)
	end
	base:SetControllableByPlayer(pid, true)
	base:SetMoveCapability(DOTA_UNIT_CAP_MOVE_NONE)
	base:SetAttackCapability(DOTA_UNIT_CAP_NO_ATTACK)
	player.Abhere = true
	cast.target._swapping = true
	keys.caster:RemoveAbility("legion_gushou")
	if IsValidEntity(cast.target) then cast.target:RemoveSelf() end
end

function Commander.liejiu(keys)
	-- 烈酒的实际效果已由 KV 的 CreateThinker 应用。
	runCommand(keys, "legion_liejiu")
end

local function showSummonEffect(unit)
	if not alive(unit) then return end
	local particle = ParticleManager:CreateParticle(
		"particles/econ/items/natures_prophet/natures_prophet_weapon_lunar/natures_prophet_weapon_lunar.vpcf",
		PATTACH_OVERHEAD_FOLLOW, unit)
	ParticleManager:SetParticleControl(particle, 1, Vector(unit:GetHullRadius(), 0, 0))
	ParticleManager:SetParticleControlEnt(particle, 2, unit, PATTACH_CUSTOMORIGIN_FOLLOW, "attach_hitloc", unit:GetOrigin(), true)
	ParticleManager:ReleaseParticleIndex(particle)
end

local function markSummon(unit, duration)
	if not alive(unit) then return end
	unit:SetMaximumGoldBounty(0)
	unit:SetMinimumGoldBounty(0)
	AddLabel(unit, "SummonUnit")

	-- 每个召唤物只在预计到期时唤醒。暂停或计时精度导致提前唤醒时，按游戏时间补足剩余时长。
	local start = GameRules:GetGameTime()
	unit:SetContextThink(DoUniqueString("legion_shengli"), function()
		if not alive(unit) or GameRules:State_Get() >= DOTA_GAMERULES_STATE_POST_GAME then return end
		local elapsed = GameRules:GetGameTime() - start
		if elapsed >= duration then
			unit:ForceKill(false)
			return nil
		end
		return duration - elapsed
	end, duration)
end

local function summonArmy(keys, point, pid)
	local caster = keys.caster
	local duration = tonumber(keys.Duration) or keys.ability:GetSpecialValueFor("duration")
	if not duration or duration <= 0 then return false end
	caster:EmitSound("furion_furi_ability_force_05")
	EmitSoundOnLocationWithCaster(point, "Hero_Furion.ForceOfNature", caster)
	local particle = ParticleManager:CreateParticle("particles/units/heroes/hero_furion/furion_force_of_nature_cast.vpcf", PATTACH_CUSTOMORIGIN, caster)
	ParticleManager:SetParticleControlEnt(particle, 0, caster, PATTACH_POINT_FOLLOW, "attach_staff_base", caster:GetOrigin(), true)
	ParticleManager:SetParticleControl(particle, 1, point)
	ParticleManager:SetParticleControl(particle, 2, Vector(1200, 0, 0))
	ParticleManager:ReleaseParticleIndex(particle)

	-- 每个士兵都属于圣礼召唤物，特效仍随每座雕像的主单位播放一次。
	local function onCreated(unit) markSummon(unit, duration) end
	local group = Entities:FindAllByClassnameWithin("npc_dota_creature", point, 1200)
	for _, target in pairs(group) do
		if not alive(caster) or caster:GetPlayerOwnerID() ~= pid or not IsValidEntity(keys.ability) then break end
		if alive(target) and target:HasAbility("build_base") and target:GetPlayerOwnerID() == pid then
			local name = target:GetUnitName()
			if name ~= "npc_unit_R8_00_RT" and name ~= "npc_unit_R8_10_RT" then
				local primary = UnitManager:CreateUnitByBuilding(target, nil, onCreated)
				showSummonEffect(primary)
			end
		end
	end
end

function Commander.legion_shengli(keys)
	runCommand(keys, "legion_shengli", summonArmy)
end

return Commander
