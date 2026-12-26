local targeting = require("abilities/targeting")
local M = {}

function M.jn_R1_10(keys)
	local caster, ab = targeting.intervalSource(keys)
	if not ab then return end
	if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(ab:GetLevel()) then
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
	if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(ab:GetLevel()) then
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
	end
	if keys.Mode == 2 then
		-- 满魂后仍可能在下一次搜索目标前命中敌人。
		caster.jn_R2_11_attackcount = math.min(caster.jn_R2_11_attackcount + 1, ab:GetSpecialValueFor("maxsoulcount"))
		caster:SetModifierStackCount("modifier_jn_R2_11", caster, caster.jn_R2_11_attackcount)
	end
	if keys.Mode == 3 then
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

local function splashDamage(caster, target, ab, damage)
	local inner = FindUnitsInRadius(
		caster:GetTeamNumber(), target:GetOrigin(), nil, ab:GetSpecialValueFor("radius1"),
		DOTA_UNIT_TARGET_TEAM_ENEMY, DOTA_UNIT_TARGET_BASIC + DOTA_UNIT_TARGET_HERO,
		DOTA_UNIT_TARGET_FLAG_NOT_ATTACK_IMMUNE, 0, true)
	local outer = FindUnitsInRadius(
		caster:GetTeamNumber(), target:GetOrigin(), nil, ab:GetSpecialValueFor("radius2"),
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
	for _, unit in pairs(inner) do
		if unit ~= target then
			DamageManager:CustonDamage(caster, unit, UnitManager:GetAttackTypeFromName(caster:GetUnitName()),
				damage * ab:GetSpecialValueFor("damagepercent1") * 0.01, false)
		end
	end
	for _, unit in pairs(outer) do
		if unit and unit ~= target then
			DamageManager:CustonDamage(caster, unit, UnitManager:GetAttackTypeFromName(caster:GetUnitName()),
				damage * ab:GetSpecialValueFor("damagepercent2") * 0.01, false)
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
	DamageManager:SpellDamage(caster,target,ab:GetSpecialValueFor("damage")*0.01*target:GetMaxHealth()*0.5)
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
					iSourceAttachment = DOTA_PROJECTILE_ATTACHMENT_ATTACK_2,
					bProvidesVision = false,
					bDodgeable = true,
					bIsAttack = true,
					bReplaceExisting = false,
				}
			ProjectileManager:CreateTrackingProjectile(projectile_info)
			ab:StartCooldown(ab:GetCooldown(ab:GetLevel()))
		end
	end
	if keys.Mode == 2 then
		DamageManager:CustonDamage(caster,target,UnitManager:GetAttackTypeFromName(caster:GetUnitName()),caster:GetAttackDamage(),true)
	end
end

function M.jn_R5_00(keys)
	local caster = keys.attacker
	local ab = keys.ability
	local target = keys.target
	if UnitFilter(target,DOTA_UNIT_TARGET_TEAM_ENEMY,DOTA_UNIT_TARGET_HERO+DOTA_UNIT_TARGET_BASIC,DOTA_UNIT_TARGET_FLAG_NOT_CREEP_HERO,caster:GetTeamNumber()) == UF_SUCCESS then
		DamageManager:CustonDamage(caster,target,"P",target:GetMaxHealth()*ab:GetSpecialValueFor("damage")*0.01,false)
	end
end

function M.jn_R5_10(keys)
	local caster = keys.attacker
	local ab = keys.ability
	local target = keys.target
	if UnitFilter(target,DOTA_UNIT_TARGET_TEAM_ENEMY,DOTA_UNIT_TARGET_HERO+DOTA_UNIT_TARGET_BASIC,DOTA_UNIT_TARGET_FLAG_NOT_CREEP_HERO,caster:GetTeamNumber()) == UF_SUCCESS then
		if target:HasFlyMovementCapability() then
			DamageManager:CustonDamage(caster,target,"P",target:GetMaxHealth()*ab:GetSpecialValueFor("damage2")*0.01,false)
		else
			DamageManager:CustonDamage(caster,target,"P",target:GetMaxHealth()*ab:GetSpecialValueFor("damage1")*0.01,false)
		end
	end
end

function M.jn_R6_00(keys)
	local caster = keys.caster
	local ab = keys.ability
	if keys.Mode == 1 then
		if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(ab:GetLevel()) then
			caster:CastAbilityNoTarget(ab, caster:GetPlayerOwnerID())
		end
	end
	if keys.Mode == 2 then
		local target = keys.target
		local count = ab:GetSpecialValueFor("count")-1
		local targets = FindUnitsInRadius(caster:GetTeamNumber(),caster:GetAbsOrigin(),nil,ab:GetSpecialValueFor("radius"),DOTA_UNIT_TARGET_TEAM_ENEMY,DOTA_UNIT_TARGET_BASIC+DOTA_UNIT_TARGET_HERO,DOTA_UNIT_TARGET_FLAG_NO_INVIS+DOTA_UNIT_TARGET_FLAG_NOT_ATTACK_IMMUNE,FIND_CLOSEST,true)
		for i,unit in pairs(targets) do
			if unit ~= target then
				local randomtable = {DOTA_PROJECTILE_ATTACHMENT_ATTACK_1,DOTA_PROJECTILE_ATTACHMENT_ATTACK_2}
				local projectile_info =
				{
					Ability = ab,
					Source = caster,
					Target = unit,
					EffectName = "particles/units/heroes/hero_gyrocopter/gyro_base_attack.vpcf",
					iMoveSpeed = 1900,
					vSourceLoc = caster:GetAbsOrigin(),
					iSourceAttachment = randomtable[RandomInt(1, #randomtable)],
					bProvidesVision = false,
					bDodgeable = true,
					bIsAttack = true,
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
		DamageManager:CustonDamage(caster,target,UnitManager:GetAttackTypeFromName(caster:GetUnitName()),caster:GetAttackDamage(),false)
	end
end

function M.jn_R6_11b(keys)
	local ab = keys.ability
	ab.group = ab.group or {}
	ab.particlegroup = ab.particlegroup or {}
	if keys.Mode == 1 then
		local caster = keys.attacker
		local target = keys.target
		if UnitFilter(target,DOTA_UNIT_TARGET_TEAM_ENEMY,DOTA_UNIT_TARGET_HERO+DOTA_UNIT_TARGET_BASIC,DOTA_UNIT_TARGET_FLAG_NOT_CREEP_HERO,caster:GetTeamNumber()) == UF_SUCCESS then
			local boolean = true
			for i,unit in pairs(ab.group) do
				if unit == target then
					boolean = false
					break
				end
			end
			if boolean then
				local particleId = ParticleManager:CreateParticle("particles/gyro_calldown_first.vpcf", PATTACH_POINT, caster)
				local randomtable = {"attach_rocket1","attach_rocket2"}
				ParticleManager:SetParticleControlEnt(particleId, 0, caster, PATTACH_POINT, randomtable[RandomInt(1, #randomtable)], caster:GetOrigin(), true)
				ParticleManager:SetParticleControlEnt(particleId, 1, target, PATTACH_ABSORIGIN_FOLLOW, nil, target:GetOrigin(), true)
				ab:ApplyDataDrivenModifier(caster, target, "modifier_jn_R6_11b_buff", {Duration=ab:GetSpecialValueFor("wait_time")})
				table.insert(ab.group,target)
				table.insert(ab.particlegroup,particleId)
			end
		end
	end
	if keys.Mode == 2 then
		local caster = keys.caster
		local target = keys.target
		for i,unit in pairs(ab.group) do
			if unit == target then
				if ab.particlegroup[i] then
					local targets = FindUnitsInRadius(caster:GetTeamNumber(), target:GetOrigin(), nil, ab:GetSpecialValueFor("radius"), DOTA_UNIT_TARGET_TEAM_ENEMY, DOTA_UNIT_TARGET_BASIC+DOTA_UNIT_TARGET_HERO, 0, FIND_CLOSEST, true)
					for i,emun in pairs(targets) do
						if emun ~= target then
							DamageManager:CustonDamage(caster,emun,UnitManager:GetAttackTypeFromName(caster:GetUnitName()),ab:GetSpecialValueFor("other_damage"),false)
						end
					end
					if target:IsAlive() then
						if target:GetHealth() <= ab:GetSpecialValueFor("kill_health") then
							target:Kill(ab, caster)
						else
							DamageManager:CustonDamage(caster,target,UnitManager:GetAttackTypeFromName(caster:GetUnitName()),ab:GetSpecialValueFor("damage"),false)
						end
					end
					EmitSoundOnLocationWithCaster(target:GetAbsOrigin(), "Hero_Gyrocopter.CallDown.Damage", caster)
					ParticleManager:ReleaseParticleIndex(ab.particlegroup[i])
				end
				if not target:HasModifier("modifier_jn_R6_11b_buff") then
					target:RemoveModifierByName("modifier_jn_R6_11b_buff_hidden")
				end
				table.remove(ab.group,i)
				table.remove(ab.particlegroup,i)
				break
			end
		end
	end
	if keys.Mode == 3 then
		local caster = keys.caster
		for i=#ab.group,1,-1 do
			local target = ab.group[i]
			if ab.particlegroup[i] then
				ParticleManager:DestroyParticle(ab.particlegroup[i], true)
				ab.particlegroup[i] = nil
			end
			if target:HasModifier("modifier_jn_R6_11b_buff") then
				target:RemoveModifierByNameAndCaster("modifier_jn_R6_11b_buff", caster)
			end
		end
		ab.particlegroup = nil
		ab.group = nil
	end
end

function M.jn_R7_00(keys)
	local caster = keys.caster
	local target = keys.target
	local damage = keys.Damage
	local ab = keys.ability
	splashDamage(caster, target, ab, damage)
end

function M.jn_R7_10(keys)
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

function M.particle_R6(keys)
	local caster = keys.target
	local particleId = ParticleManager:CreateParticle("particles/units/heroes/hero_gyrocopter/gyro_ambient.vpcf", PATTACH_CUSTOMORIGIN, caster)
	ParticleManager:SetParticleControlEnt(particleId, 1, caster, PATTACH_POINT_FOLLOW, "attach_prop1", caster:GetOrigin(), true)
	ParticleManager:SetParticleControlEnt(particleId, 2, caster, PATTACH_POINT_FOLLOW, "attach_prop2", caster:GetOrigin(), true)
	ParticleManager:SetParticleControlEnt(particleId, 3, caster, PATTACH_POINT_FOLLOW, "attach_exhaust", caster:GetOrigin(), true)
	caster:StartGesture(ACT_DOTA_CONSTANT_LAYER)
end

return M
