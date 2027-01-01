local targeting = require("abilities/targeting")
local fx = require("abilities/passive_particles")
local GlobalUnitAuras = require("systems/global_unit_auras")
local M = {}

function M.jn_R1_10(keys)
	local caster, ab = targeting.intervalSource(keys)
	if not ab then return end
	if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(-1) then
		local targets = FindUnitsInRadius(caster:GetTeamNumber(), caster:GetOrigin(), nil, ab:GetCastRange(), DOTA_UNIT_TARGET_TEAM_ENEMY, DOTA_UNIT_TARGET_BASIC+DOTA_UNIT_TARGET_HERO, DOTA_UNIT_TARGET_FLAG_NOT_CREEP_HERO+DOTA_UNIT_TARGET_FLAG_NO_INVIS, FIND_CLOSEST, true)
		for i = 1, #targets do
			local unit = targets[i]
			if not HasLabel(unit, "jn_R1_10") and not unit:HasModifier(keys.ModifierName) and unit:HasFlyMovementCapability() then
				AddLabel(unit, "jn_R1_10")
				caster:CastAbilityOnTarget(unit, ab, caster:GetPlayerOwnerID())
				return
			end
		end
	end
end

function M.jn_R1_10_finish(keys)
	local target = keys.target
	target:StopSound("Hero_Puck.Dream_Coil")
	RemoveLabel(target,"jn_R1_10")
end

function M.jn_R1_11b(keys)
	local caster = keys.caster
	local ab = keys.ability
	if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(-1) then
		caster:CastAbilityImmediately(ab, caster:GetPlayerOwnerID())
	end
end

function M.jn_R2_00(keys)
	local caster = keys.attacker
	local ab = keys.ability
	local target = keys.target
	target:RemoveModifierByNameAndCaster(keys.ModifierName, caster)
	ab:ApplyDataDrivenModifier(caster, target, keys.ModifierName, {duration=keys.Duration})
end

function M.jn_R2_11(keys)
	local caster, ab = targeting.intervalSource(keys)
	if not ab then return end
	if keys.Mode == 1 then
		caster.jn_R2_11_attackcount = caster.jn_R2_11_attackcount or ab:GetSpecialValueFor("maxsoulcount")
		caster:SetModifierStackCount("modifier_jn_R2_11", caster, caster.jn_R2_11_attackcount)
	elseif keys.Mode == 2 then
		-- 满魂后仍可能在下一次搜索目标前命中敌人。
		caster.jn_R2_11_attackcount = math.min(caster.jn_R2_11_attackcount + 1, ab:GetSpecialValueFor("maxsoulcount"))
		caster:SetModifierStackCount("modifier_jn_R2_11", caster, caster.jn_R2_11_attackcount)
	elseif keys.Mode == 3 then
		if caster.jn_R2_11_attackcount >= ab:GetSpecialValueFor("maxsoulcount") then
			local targets = FindUnitsInRadius(caster:GetTeamNumber(), caster:GetOrigin(), nil, ab:GetCastRange(), DOTA_UNIT_TARGET_TEAM_ENEMY, DOTA_UNIT_TARGET_BASIC+DOTA_UNIT_TARGET_HERO, DOTA_UNIT_TARGET_FLAG_NO_INVIS, 0, true)
			if #targets > 0 then
				local target = targets[RandomInt(1, #targets)]
				caster.jn_R2_11_attackcount = 0
				caster:SetModifierStackCount("modifier_jn_R2_11", caster, caster.jn_R2_11_attackcount)
				local projectile_info =
				{
					Ability = ab,
					Source = caster,
					Target = target,
					EffectName = "particles/units/heroes/hero_visage/visage_soul_assumption_bolt6.vpcf",
					iMoveSpeed = 900,
					vSourceLoc = caster:GetAbsOrigin(),
					iSourceAttachment = DOTA_PROJECTILE_ATTACHMENT_ATTACK_1,
					bProvidesVision = false,
					bDodgeable = true,
					bIsAttack = false,
					bReplaceExisting = false,
				}
				ProjectileManager:CreateTrackingProjectile(projectile_info)
				caster:EmitSound("Hero_Visage.SoulAssumption.Cast")
			end
		end
	end
end

local function getCasterAttackType(caster)
	local attackType = caster._attackTypeShort
	if not attackType then
		attackType = UnitManager:GetAttackTypeFromName(caster:GetUnitName())
		caster._attackTypeShort = attackType
	end
	return attackType
end

local function splashDamage(caster, target, ab, damage)
	local team = caster:GetTeamNumber()
	local targetOrigin = target:GetOrigin()
	local r1 = ab._splashR1
	if r1 == nil then
		r1 = ab:GetSpecialValueFor("radius1")
		ab._splashR1 = r1
	end
	local r2 = ab._splashR2
	if r2 == nil then
		r2 = ab:GetSpecialValueFor("radius2")
		ab._splashR2 = r2
	end
	local inner = FindUnitsInRadius(
		team, targetOrigin, nil, r1,
		DOTA_UNIT_TARGET_TEAM_ENEMY, DOTA_UNIT_TARGET_BASIC + DOTA_UNIT_TARGET_HERO,
		DOTA_UNIT_TARGET_FLAG_NOT_ATTACK_IMMUNE, 0, true)
	local outer = FindUnitsInRadius(
		team, targetOrigin, nil, r2,
		DOTA_UNIT_TARGET_TEAM_ENEMY, DOTA_UNIT_TARGET_BASIC + DOTA_UNIT_TARGET_HERO,
		DOTA_UNIT_TARGET_FLAG_NOT_ATTACK_IMMUNE, 0, true)

	-- 伤害可能触发其他事件。先排除内圈再按原顺序结算，避免逐项删表搬移后续目标。
	for i = 1, #outer do
		for j = 1, #inner do
			if inner[j] == outer[i] then
				outer[i] = false
				break
			end
		end
	end
	local attackType, innerDamage, outerDamage
	for _, unit in pairs(inner) do
		if unit ~= target then
			if not attackType then
				attackType = getCasterAttackType(caster)
			end
			if not innerDamage then
				local p1 = ab._splashP1
				if p1 == nil then
					p1 = ab:GetSpecialValueFor("damagepercent1") * 0.01
					ab._splashP1 = p1
				end
				innerDamage = damage * p1
			end
			DamageManager:CustomDamage(caster, unit, attackType, innerDamage, false)
		end
	end
	for _, unit in pairs(outer) do
		if unit and unit ~= target then
			if not attackType then
				attackType = getCasterAttackType(caster)
			end
			if not outerDamage then
				local p2 = ab._splashP2
				if p2 == nil then
					p2 = ab:GetSpecialValueFor("damagepercent2") * 0.01
					ab._splashP2 = p2
				end
				outerDamage = damage * p2
			end
			DamageManager:CustomDamage(caster, unit, attackType, outerDamage, false)
		end
	end
end

function M.jn_R3_00(keys)
	local caster = keys.caster
	local target = keys.target
	local damage = keys.Damage
	local ab = keys.ability
	splashDamage(caster, target, ab, damage)
end

function M.jn_R3_10(keys)
	local caster, ab = targeting.intervalSource(keys)
	local target = keys.target
	if not ab or not IsValidEntity(target) then return end
	local pct = ab._r310Damage
	if pct == nil then
		pct = ab:GetSpecialValueFor("damage") * 0.01 * 0.5
		ab._r310Damage = pct
	end
	DamageManager:SpellDamage(caster, target, pct * target:GetMaxHealth())
end

function M.jn_R4_00(keys)
	local caster = keys.attacker
	local target = keys.target
	local damage = keys.Damage
	local ab = keys.ability
	local particleId = ParticleManager:CreateParticle("particles/units/heroes/hero_jakiro/jakiro_liquid_fire_explosion.vpcf", PATTACH_ABSORIGIN, target)
	ParticleManager:SetParticleControlEnt(particleId,0,target,PATTACH_POINT,"attach_hitloc",target:GetOrigin(),true)
	ParticleManager:SetParticleControl(particleId, 1, Vector(ab:GetSpecialValueFor("radius1"),1,1))
	ParticleManager:ReleaseParticleIndex(particleId)
	splashDamage(caster, target, ab, damage)
end

function M.jn_R4_11(keys)
	local caster = keys.caster
	local ab = keys.ability
	local target = keys.target
	if keys.Mode == 1 then
		if ab:IsCooldownReady() then
			local projectile_info =
				{
					Ability = ab,
					Source = caster,
					Target = target,
					EffectName = "particles/units/heroes/hero_jakiro/jakiro_base_attack_fire.vpcf",
					iMoveSpeed = 900,
					vSourceLoc = caster:GetAbsOrigin(),
					iSourceAttachment = DOTA_PROJECTILE_ATTACHMENT_HITLOCATION,
					bProvidesVision = false,
					bDodgeable = true,
					bIsAttack = false,
					bReplaceExisting = false,
				}
			ProjectileManager:CreateTrackingProjectile(projectile_info)
			ab:StartCooldown(ab:GetCooldown(-1))
		end
	end
	if keys.Mode == 2 then
		DamageManager:CustomDamage(caster,target,UnitManager:GetAttackTypeFromName(caster:GetUnitName()),caster:GetAttackDamage(),true)
	end
end

function M.jn_R5_00(keys)
	local caster = keys.attacker
	local ab = keys.ability
	local target = keys.target
	if UnitFilter(target,DOTA_UNIT_TARGET_TEAM_ENEMY,DOTA_UNIT_TARGET_HERO+DOTA_UNIT_TARGET_BASIC,DOTA_UNIT_TARGET_FLAG_NOT_CREEP_HERO,caster:GetTeamNumber()) == UF_SUCCESS then
		DamageManager:CustomDamage(caster,target,"P",target:GetMaxHealth()*ab:GetSpecialValueFor("damage")*0.01,false)
	end
end

function M.jn_R5_10(keys)
	local caster = keys.attacker
	local ab = keys.ability
	local target = keys.target
	if UnitFilter(target,DOTA_UNIT_TARGET_TEAM_ENEMY,DOTA_UNIT_TARGET_HERO+DOTA_UNIT_TARGET_BASIC,DOTA_UNIT_TARGET_FLAG_NOT_CREEP_HERO,caster:GetTeamNumber()) == UF_SUCCESS then
		local pct = target:HasFlyMovementCapability() and ab:GetSpecialValueFor("damage2") or ab:GetSpecialValueFor("damage1")
		DamageManager:CustomDamage(caster,target,"P",target:GetMaxHealth()*pct*0.01,false)
	end
end

local R6_ATTACHMENTS

function M.jn_R6_00(keys)
	local caster = keys.caster
	local ab = keys.ability
	if not IsValidEntity(caster) then return end
	if keys.Mode ~= 3 and not IsValidEntity(ab) then return end
	if keys.Mode == 1 then
		if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(-1) then
			caster:CastAbilityNoTarget(ab, caster:GetPlayerOwnerID())
		end
	end
	if keys.Mode == 2 then
		local target = keys.target
		local count = ab:GetSpecialValueFor("count")-1
		local casterOrigin = caster:GetAbsOrigin()
		local attachments = R6_ATTACHMENTS
		if not attachments then
			attachments = { DOTA_PROJECTILE_ATTACHMENT_ATTACK_1, DOTA_PROJECTILE_ATTACHMENT_ATTACK_2 }
			if attachments[1] ~= nil then
				R6_ATTACHMENTS = attachments
			end
		end
		local targets = FindUnitsInRadius(caster:GetTeamNumber(),casterOrigin,nil,ab:GetSpecialValueFor("radius"),DOTA_UNIT_TARGET_TEAM_ENEMY,DOTA_UNIT_TARGET_BASIC+DOTA_UNIT_TARGET_HERO,DOTA_UNIT_TARGET_FLAG_NO_INVIS+DOTA_UNIT_TARGET_FLAG_NOT_ATTACK_IMMUNE,FIND_CLOSEST,true)
		for i,unit in pairs(targets) do
			if unit ~= target then
				local projectile_info =
				{
					Ability = ab,
					Source = caster,
					Target = unit,
					EffectName = "particles/units/heroes/hero_gyrocopter/gyro_base_attack.vpcf",
					iMoveSpeed = 1900,
					vSourceLoc = casterOrigin,
					iSourceAttachment = attachments[RandomInt(1, #attachments)],
					bProvidesVision = false,
					bDodgeable = true,
					bIsAttack = false,
					bReplaceExisting = false,
				}
				ProjectileManager:CreateTrackingProjectile(projectile_info)
				count = count - 1
			end
			if count == 0 then break end
		end
	end
	if keys.Mode == 3 then
		local target = keys.target
		if not IsValidEntity(target) then return end
		DamageManager:CustomDamage(caster,target,UnitManager:GetAttackTypeFromName(caster:GetUnitName()),caster:GetAttackDamage(),false)
	end
end

local missileMark = "modifier_jn_R6_11b_buff"

local function explodeMissile(caster, target, ab)
	local origin = target:GetOrigin()
	local targets = FindUnitsInRadius(caster:GetTeamNumber(), origin, nil, ab:GetSpecialValueFor("radius"),
		DOTA_UNIT_TARGET_TEAM_ENEMY, DOTA_UNIT_TARGET_BASIC + DOTA_UNIT_TARGET_HERO, 0, FIND_ANY_ORDER, false)
	local attack = UnitManager:GetAttackTypeFromName(caster:GetUnitName())
	local otherDamage
	for _, enemy in ipairs(targets) do
		if enemy ~= target then
			if otherDamage == nil then
				otherDamage = ab:GetSpecialValueFor("other_damage")
			end
			DamageManager:CustomDamage(caster, enemy, attack, otherDamage, false)
		end
	end
	if target:IsAlive() then
		if target:GetHealth() <= ab:GetSpecialValueFor("kill_health") then
			target:Kill(ab, caster)
		else
			DamageManager:CustomDamage(caster, target, attack, ab:GetSpecialValueFor("damage"), false)
		end
	end
	EmitSoundOnLocationWithCaster(origin, "Hero_Gyrocopter.CallDown.Damage", caster)
end

function M.jn_R6_11b(keys)
	local ab, target = keys.ability, keys.target
	local caster = keys.Mode == 1 and keys.attacker or keys.caster
	if keys.Mode == 2 then
		-- OnDestroy 可能晚于施法者或技能卸载。先取走记录，防止死亡事件重入重复结算。
		local pending = IsValidEntity(ab) and ab.missiles
		local armed = pending and pending[target]
		if armed then pending[target] = nil end
		if not IsValidEntity(target) then return end
		if armed and IsValidEntity(caster) and caster:IsAlive() then explodeMissile(caster, target, ab) end
		if not target:HasModifier(missileMark) then
			target:RemoveModifierByName(missileMark .. "_hidden")
		end
		return
	end
	if not IsValidEntity(caster) or not IsValidEntity(ab) then return end
	if keys.Mode == 3 then
		-- 移除修饰器会同步触发 OnDestroy。施法者死亡时只撤销自己发射的导弹。
		local pending = ab.missiles
		ab.missiles = nil
		if pending then
			for unit in pairs(pending) do
				if IsValidEntity(unit) then unit:RemoveModifierByNameAndCaster(missileMark, caster) end
			end
		end
		return
	end
	if keys.Mode ~= 1 or not IsValidEntity(target) then return end
	if UnitFilter(target, DOTA_UNIT_TARGET_TEAM_ENEMY, DOTA_UNIT_TARGET_HERO + DOTA_UNIT_TARGET_BASIC,
		DOTA_UNIT_TARGET_FLAG_NOT_CREEP_HERO, caster:GetTeamNumber()) ~= UF_SUCCESS then return end
	ab.missiles = ab.missiles or {}
	if ab.missiles[target] then return end
	ab:ApplyDataDrivenModifier(caster, target, missileMark, {duration = ab:GetSpecialValueFor("wait_time")})
	local mark = target:FindModifierByNameAndCaster(missileMark, caster)
	if not mark then return end
	ab.missiles[target] = true
	local particle = ParticleManager:CreateParticle("particles/gyro_calldown_first.vpcf", PATTACH_POINT, caster)
	fx.bind(particle, 0, caster, "attach_rocket" .. RandomInt(1, 2), false)
	ParticleManager:SetParticleControlEnt(particle, 1, target, PATTACH_ABSORIGIN_FOLLOW, "", target:GetOrigin(), true)
	mark:AddParticle(particle, false, false, -1, false, false)
end

function M.jn_R7_00(keys)
	local caster = keys.caster
	local target = keys.target
	local damage = keys.Damage
	local ab = keys.ability
	splashDamage(caster, target, ab, damage)
end

function M.jn_R7_10(keys)
	if keys.Mode == 3 then
		GlobalUnitAuras:RegisterR7(keys.caster, keys.ability)
		return
	elseif keys.Mode == 4 then
		GlobalUnitAuras:UnregisterR7(keys.caster, keys.ability)
		return
	end
	local caster = keys.caster
	local ab = keys.ability
	local target = keys.target
	if keys.Mode == 1 then
		if target:HasFlyMovementCapability() and target:GetPlayerOwnerID() == caster:GetPlayerOwnerID() then
			ab:ApplyDataDrivenModifier(caster, target, "modifier_jn_R7_10_buff", nil)
		end
	end
	if keys.Mode == 2 then
		target:RemoveModifierByNameAndCaster("modifier_jn_R7_10_buff",caster)
	end
end

function M.jn_R8_00(keys)
	local caster, ab = targeting.intervalSource(keys)
	if not ab then return end
	if ab:IsCooldownReady() then
		caster:CastAbilityNoTarget(ab, caster:GetPlayerOwnerID())
	end
end

local gyroPoints = {"attach_prop1", "attach_prop2", "attach_exhaust"}

function M.particle_R6(keys)
	local caster = keys.target
	local owner = fx.owner(caster, keys.ability)
	if not owner or owner.wzGyroFX then return end
	owner.wzGyroFX = fx.modelParticle(caster, owner,
		"particles/units/heroes/hero_gyrocopter/gyro_ambient.vpcf", gyroPoints, 1)
	if owner.wzGyroFX then caster:StartGesture(ACT_DOTA_CONSTANT_LAYER) end
end

return M
