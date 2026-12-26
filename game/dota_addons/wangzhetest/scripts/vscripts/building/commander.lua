local Commander = {}

function Commander.fangkabing(keys)
	local group = FindUnitsInRadius(keys.caster:GetTeamNumber(), keys.target_points[1], nil, 200,
		DOTA_UNIT_TARGET_TEAM_BOTH, DOTA_UNIT_TARGET_BASIC, DOTA_UNIT_TARGET_FLAG_NONE, FIND_UNITS_EVERYWHERE, true)
	for _, target in pairs(group) do
		if target:HasAbility("build_base") == false and target:IsChanneling() == false then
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

local function restoreNice(caster, abilityName)
	caster:RemoveAbility(abilityName)
	AbilityManager:AddAndSet(caster, "legion_nice")
end

function Commander.zhenya(keys)
	local caster = keys.caster
	local point = keys.target_points[1]
	local particle = ParticleManager:CreateParticle("particles/units/heroes/hero_legion_commander/legion_commander_odds.vpcf", PATTACH_ABSORIGIN, caster)
	ParticleManager:SetParticleControl(particle, 0, point)
	ParticleManager:SetParticleControlEnt(particle, 1, caster, PATTACH_CUSTOMORIGIN_FOLLOW, "attach_attack1", caster:GetOrigin(), true)
	ParticleManager:SetParticleControl(particle, 3, point)
	ParticleManager:SetParticleControl(particle, 4, Vector(600, 600, 600))
	ParticleManager:SetParticleControl(particle, 5, Vector(1, 0, 0))
	ParticleManager:SetParticleControl(particle, 6, point)
	ParticleManager:ReleaseParticleIndex(particle)

	local group = FindUnitsInRadius(caster:GetTeamNumber(), point, nil, 600, DOTA_UNIT_TARGET_TEAM_ENEMY,
		DOTA_UNIT_TARGET_BASIC, DOTA_UNIT_TARGET_FLAG_MAGIC_IMMUNE_ENEMIES, FIND_UNITS_EVERYWHERE, true)
	for _, target in pairs(group) do
		if IsValidEntity(target) and target:IsAlive() and target:HasAbility("build_base") == false then
			target:Kill(keys.ability, caster)
		end
	end
	caster:EmitSound("Hero_LegionCommander.Overwhelming.Location")
	restoreNice(caster, "legion_zhenya")
end

function Commander.gushouStart(keys)
	local caster, target = keys.caster, keys.target
	local pid = caster:GetPlayerOwnerID()
	local position = PlayerCalc:GetPlayerPositionByID(pid)
	local score = PlayerS[position].Score
	if target:GetUnitName() ~= "npc_dummy_build_base" or target:GetPlayerOwnerID() ~= pid then
		BTFGeneral:ShowError(pid, "#CantTarget", "General.NoGold")
		caster:Stop()
		return
	end
	if score < 5000 then
		BTFGeneral:ShowError(pid, "#NoEnoughScore5000", "General.NoGold")
		caster:Stop()
		return
	end
	local enemyPosition
	local team = PlayerResource:GetTeam(pid)
	if team == DOTA_TEAM_GOODGUYS then
		enemyPosition = position + 4
	elseif team == DOTA_TEAM_BADGUYS then
		enemyPosition = position - 4
	end
	if PlayerS[enemyPosition].Abhere then
		BTFGeneral:ShowError(pid, "#CantGushou", "General.NoGold")
		caster:Stop()
	end
end

function Commander.gushou(keys)
	local caster, target = keys.caster, keys.target
	local pid = caster:GetPlayerOwnerID()
	local position = PlayerCalc:GetPlayerPositionByID(pid)
	local point = target:GetAbsOrigin()
	PlayerS[position].Abhere = true
	caster:RemoveAbility(keys.ability:GetAbilityName())
	local base = UnitManager:CreateUnitByName("npc_dummy_gushoubei", point, false, pid, PlayerResource:GetTeam(pid))
	base:SetControllableByPlayer(pid, true)
	base:SetMoveCapability(DOTA_UNIT_CAP_MOVE_NONE)
	base:SetAttackCapability(DOTA_UNIT_CAP_NO_ATTACK)
	target:RemoveSelf()
end

function Commander.gushouCancel(keys)
	keys.ability:EndCooldown()
end

function Commander.liejiu(keys)
	restoreNice(keys.caster, "legion_liejiu")
end

local function summonFromBuilding(building, duration)
	local unit = UnitManager:CreateUnitByBuilding(building)
	unit:SetMaximumGoldBounty(0)
	unit:SetMinimumGoldBounty(0)
	AddLabel(unit, "SummonUnit")
	local particle = ParticleManager:CreateParticle(
		"particles/econ/items/natures_prophet/natures_prophet_weapon_lunar/natures_prophet_weapon_lunar.vpcf",
		PATTACH_OVERHEAD_FOLLOW, unit)
	ParticleManager:SetParticleControl(particle, 1, Vector(unit:GetHullRadius(), 0, 0))
	ParticleManager:SetParticleControlEnt(particle, 2, unit, PATTACH_CUSTOMORIGIN_FOLLOW, "attach_hitloc", unit:GetOrigin(), true)

	-- 每个召唤物只在预计到期时唤醒。暂停或计时精度导致提前唤醒时，按游戏时间补足剩余时长。
	local start = GameRules:GetGameTime()
	unit:SetContextThink(DoUniqueString("legion_shengli"), function()
		local elapsed = GameRules:GetGameTime() - start
		if elapsed >= duration then
			unit:ForceKill(false)
			return nil
		end
		return duration - elapsed
	end, duration)
end

function Commander.legion_shengli(keys)
	local caster = keys.caster
	local duration = keys.Duration
	local point = keys.target_points[1]
	local pid = caster:GetPlayerOwnerID()
	caster:EmitSound("furion_furi_ability_force_05")
	EmitSoundOnLocationWithCaster(point, "Hero_Furion.ForceOfNature", caster)
	local particle = ParticleManager:CreateParticle("particles/units/heroes/hero_furion/furion_force_of_nature_cast.vpcf", PATTACH_CUSTOMORIGIN, caster)
	ParticleManager:SetParticleControlEnt(particle, 0, caster, PATTACH_POINT_FOLLOW, "attach_staff_base", caster:GetOrigin(), true)
	ParticleManager:SetParticleControl(particle, 1, point)
	ParticleManager:SetParticleControl(particle, 2, Vector(1200, 0, 0))
	ParticleManager:ReleaseParticleIndex(particle)

	local group = Entities:FindAllByClassnameWithin("npc_dota_creature", point, 1200)
	for _, target in pairs(group) do
		if IsValidEntity(target) and target:IsAlive() and target:HasAbility("build_base") == true and target:GetPlayerOwnerID() == pid then
			local name = target:GetUnitName()
			if name ~= "npc_unit_R8_00_RT" and name ~= "npc_unit_R8_10_RT" then
				summonFromBuilding(target, duration)
			end
		end
	end
	restoreNice(caster, "legion_shengli")
end

return Commander
