local targeting = require("abilities/targeting")
local M = {}

function M.jn_X1_00a(keys)
	local caster = keys.caster
	local ab = keys.ability
	if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(ab:GetLevel()) then
		caster:CastAbilityNoTarget(ab, caster:GetPlayerOwnerID())
	end
end

function M.jn_X3_00c(keys)
	local caster = keys.caster
	local ab = keys.ability
	if keys.Mode == 1 then
		if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(ab:GetLevel()) and not caster:IsIllusion() then
			caster:CastAbilityNoTarget(ab, caster:GetPlayerOwnerID())
		end
	end
	if keys.Mode == 2 then
		local origin = caster:GetAbsOrigin()
		local angle = caster:GetAngles()
		local radius = 75
		local vRandomSpawnPos = {
			Vector(origin.x+math.cos(math.rad(angle.y+90))*radius,origin.y+math.sin(math.rad(angle.y+90))*radius,origin.z),
			Vector(origin.x-math.cos(math.rad(angle.y+90))*radius,origin.y-math.sin(math.rad(angle.y+90))*radius,origin.z),
		}
		FindClearSpaceForUnit(caster, table.remove(vRandomSpawnPos,RandomInt(1,#vRandomSpawnPos)), true)
		CreateIllusionByUnit(caster,ab,table.remove(vRandomSpawnPos,RandomInt(1,#vRandomSpawnPos)),ab:GetSpecialValueFor("incoming_damage"),ab:GetSpecialValueFor("outgoing_damage"),ab:GetSpecialValueFor("duration"))
	end
end

function M.jn_X3_10c(keys)
	local caster = keys.caster
	local ab = keys.ability
	if keys.Mode == 1 then
		if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(ab:GetLevel()) and not caster:IsIllusion() then
			caster:CastAbilityNoTarget(ab, caster:GetPlayerOwnerID())
		end
	end
	if keys.Mode == 2 then
		local origin = caster:GetAbsOrigin()
		local angle = caster:GetAngles()
		local radius = 100
		local vRandomSpawnPos = {
			Vector(origin.x-math.cos(math.rad(angle.y))*radius,origin.y-math.sin(math.rad(angle.y))*radius,origin.z),
			Vector(origin.x,origin.y,origin.z),
		}
		FindClearSpaceForUnit(caster, table.remove(vRandomSpawnPos,1), true)
		CreateIllusionByUnit(caster,ab,table.remove(vRandomSpawnPos,1),ab:GetSpecialValueFor("incoming_damage"),ab:GetSpecialValueFor("outgoing_damage"),ab:GetSpecialValueFor("duration"))
	end
end

function M.jn_X4_00a(keys)
	local caster = keys.attacker
	local ab = keys.ability
	if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(ab:GetLevel()) then
		local targets = FindUnitsInRadius(caster:GetTeamNumber(), caster:GetOrigin(), nil, ab:GetCastRange(), DOTA_UNIT_TARGET_TEAM_FRIENDLY, DOTA_UNIT_TARGET_BASIC+DOTA_UNIT_TARGET_HERO, 0, FIND_CLOSEST, true)
		local target
		local hppercent = 100
		for i = #targets, 1, -1 do
			local unit = targets[i]
			if not IsCommander(unit) and not unit:HasAbility("build_base") and not unit:HasAbility("kexuanmajia") then
				local health = unit:GetHealthPercent()
				if health > 5 and health <= 70 and hppercent > health then
					target = unit
					hppercent = health
				end
			end
		end
		if target then
			caster:CastAbilityOnTarget(target, ab, caster:GetPlayerOwnerID())
		end
	end
end

function M.jn_X4_00a_heal(keys)
	local caster = keys.caster
	local ab = keys.ability
	local target = keys.target
	local heal = ab:GetSpecialValueFor("heal")
	local healreduce = ab:GetSpecialValueFor("healreduce")*0.01
	local maxcount = ab:GetSpecialValueFor("count")
	local count = 0
	local group = {}
	local particleId = ParticleManager:CreateParticle("particles/units/heroes/hero_furion/furion_wrath_of_nature_old.vpcf", PATTACH_CUSTOMORIGIN, target)
	ParticleManager:SetParticleControlEnt(particleId, 0, caster, PATTACH_POINT_FOLLOW, "attach_attack1", caster:GetAbsOrigin(), true)
	ParticleManager:SetParticleControlEnt(particleId, 1, target, PATTACH_POINT_FOLLOW, "attach_hitloc", target:GetAbsOrigin(), true)
	ParticleManager:ReleaseParticleIndex(particleId)
	target:EmitSound("Hero_Enchantress.EnchantCast")
	local last_time = GameRules:GetGameTime()
	GameRules:GetGameModeEntity():SetContextThink(DoUniqueString("jn_X4_00a"),
		function ()
			local now = GameRules:GetGameTime()
			if now - last_time >= 0.2 then
				last_time = now

				target:Heal(heal, caster)
				table.insert(group,target)
				if count < maxcount then
					local targets = FindUnitsInRadius(caster:GetTeamNumber(), target:GetOrigin(), nil, ab:GetSpecialValueFor("radius"), DOTA_UNIT_TARGET_TEAM_FRIENDLY, DOTA_UNIT_TARGET_BASIC+DOTA_UNIT_TARGET_HERO, 0, FIND_CLOSEST, true)
					local newtarget
					local hppercent = 100
					for i = #targets, 1, -1 do
						local unit = targets[i]
						if not targeting.wasHit(group, unit) and not IsCommander(unit)
							and not unit:HasAbility("build_base") and not unit:HasAbility("kexuanmajia") then
							local health = unit:GetHealthPercent()
							if hppercent >= health then
								newtarget = unit
								hppercent = health
							end
						end
					end
					if newtarget then
						local particleId = ParticleManager:CreateParticle("particles/units/heroes/hero_furion/furion_wrath_of_nature_old.vpcf", PATTACH_CUSTOMORIGIN, newtarget)
						ParticleManager:SetParticleControlEnt(particleId, 0, target, PATTACH_POINT_FOLLOW, "attach_hitloc", target:GetAbsOrigin(), true)
						ParticleManager:SetParticleControlEnt(particleId, 1, newtarget, PATTACH_POINT_FOLLOW, "attach_hitloc", newtarget:GetAbsOrigin(), true)
						ParticleManager:ReleaseParticleIndex(particleId)
						newtarget:EmitSound("Hero_Enchantress.EnchantCast")

						target = newtarget
						heal = heal * (1-healreduce)
						count = count + 1
					else
						return nil
					end
				else
					return nil
				end
			end
			return 0
		end
	, 0)
end

function M.jn_X4_00b_1(caster,ab,target,damage,reducedamage,count,maxcount,group,effectname)
	count = count + 1
	table.insert(group,target)
	local target_other = targeting.nextBounce(caster, ab, target, group)
	if target_other then
		local projectile_info =
		{
			Ability = ab,
			Source = target,
			Target = target_other,
			EffectName = effectname,
			iMoveSpeed = 900,
			vSourceLoc = target:GetAbsOrigin(),
			iSourceAttachment = DOTA_PROJECTILE_ATTACHMENT_ATTACK_HITLOCATION,
			bProvidesVision = false,
			bDodgeable = true,
			bIsAttack = true,
			bReplaceExisting = false,
		}
		ProjectileManager:CreateTrackingProjectile(projectile_info)

		local last_time = GameRules:GetGameTime()
		local time = (target_other:GetAbsOrigin()-target:GetAbsOrigin()):Length2D() / 900
		target_other:SetContextThink(DoUniqueString("jn_X4_00b"),
			function()
				local now = GameRules:GetGameTime()
				if now - last_time >= time then
					damage = damage * (1-reducedamage)
					DamageManager:CustonDamage(caster,target_other,UnitManager:GetAttackTypeFromName(caster:GetUnitName()),damage,false)
					target_other:EmitSound("n_creep_Ranged.ProjectileImpact")
					if count < maxcount then
						jn_X4_00b_1(caster,ab,target_other,damage,reducedamage,count,maxcount,group,effectname)
					end
					return nil
				end
				return 0
			end
		,0)
	end
end

function M.jn_X4_00b(keys)
	local caster = keys.attacker
	local ab = keys.ability
	local target = keys.target
	local damage = keys.Damage
	jn_X4_00b_1(caster,ab,target,damage,ab:GetSpecialValueFor("reducedamage")*0.01,0,ab:GetSpecialValueFor("count"),{},keys.EffectName)
end

function M.jn_X5_00a(keys)
	local ab = keys.ability
	if keys.Mode == 1 then
		local caster = keys.attacker
		local target = keys.target
		if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(ab:GetLevel()) then
			caster:CastAbilityOnTarget(target, ab, caster:GetPlayerOwnerID())
		end
	end
	if keys.Mode == 2 then
		local caster = keys.caster
		local target = keys.target
		local targets = FindUnitsInRadius(caster:GetTeamNumber(), target:GetOrigin(), nil, ab:GetSpecialValueFor("radius"), DOTA_UNIT_TARGET_TEAM_ENEMY, DOTA_UNIT_TARGET_BASIC+DOTA_UNIT_TARGET_HERO, 0, FIND_CLOSEST, true)
		local damage = ab:GetSpecialValueFor("damage")
		local maxcount = ab:GetSpecialValueFor("count")
		local count = 0
		for i,unit in pairs(targets) do
			if count < maxcount then
				count = count + 1
				local particleId = ParticleManager:CreateParticle("particles/units/heroes/hero_lion/lion_spell_finger_of_death.vpcf", PATTACH_CUSTOMORIGIN, target)
				ParticleManager:SetParticleControlEnt(particleId, 0, caster, PATTACH_POINT_FOLLOW, "attach_attack1", caster:GetOrigin(), true)
				ParticleManager:SetParticleControlEnt(particleId, 1, unit, PATTACH_POINT_FOLLOW, "attach_hitloc", unit:GetOrigin(), true)
				ParticleManager:SetParticleControlEnt(particleId, 2, unit, PATTACH_POINT_FOLLOW, "attach_hitloc", unit:GetOrigin(), true)
				ParticleManager:ReleaseParticleIndex(particleId)
				DamageManager:SpellDamage(caster,unit,damage)
			end
		end
	end
end

function M.jn_X5_00b(keys)
	local caster = keys.caster
	local ab = keys.ability
	local target = keys.target
	target:Purge(true, false, false, false, false)
	if HasLabel(target,"SummonUnit") then
		DamageManager:SpellDamage(caster,target,ab:GetSpecialValueFor("damage"))
	end
end

function M.jn_X5_00c(keys)
	local caster = keys.caster
	local ab = keys.ability
	local target = keys.target
	ab:ApplyDataDrivenModifier(caster, target, keys.ModifierName, nil)
	target:SetContextNum("jn_X5_00c_absorb", ab:GetSpecialValueFor("absorb"), 0)
end

function M.jn_X5_10c(keys)
	local caster = keys.caster
	local ab = keys.ability
	local target = keys.target
	ab:ApplyDataDrivenModifier(caster, target, keys.ModifierName, nil)
	target:SetContextNum("jn_X5_10c_absorb", ab:GetSpecialValueFor("absorb"), 0)
end

function M.jn_X6_00b(keys)
	local caster = keys.attacker
	local ab = keys.ability
	if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(ab:GetLevel()) then
		caster:CastAbilityNoTarget(ab, caster:GetPlayerOwnerID())
	end
end

function M.jn_X8_00b(keys)
	local caster = keys.attacker
	local ab = keys.ability
	if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(ab:GetLevel()) then
		caster:CastAbilityNoTarget(ab, caster:GetPlayerOwnerID())
	end
end

function M.Devour(keys)
	local caster = keys.caster
	local target = FindUnitsInRadius(
		caster:GetTeamNumber(),
		caster:GetAbsOrigin(),
		nil,
		500,
		DOTA_UNIT_TARGET_TEAM_ENEMY,
		DOTA_UNIT_TARGET_BASIC,
		DOTA_UNIT_TARGET_FLAG_NONE,
		FIND_ANY_ORDER,
		true)
	local ab = keys.ability
	if (target[1]) then
		for i=0,target[1]:GetAbilityCount()-1 do
			local target_ab=target[1]:GetAbilityByIndex(i)
			if (target_ab) then
				local abname=target_ab:GetAbilityName()
				if string.find(abname, "jn") and (abname ~= "jn_E2_11") then
					AbilityManager:AddAndSet( caster, abname)
				end
			end
		end
		target[1]:Kill(ab,caster)
	end

end

function M.jn_X7_00b(keys)
	local caster = keys.attacker
	local ab = keys.ability
	local target = keys.attacker
	local damage = keys.Damage
	if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(ab:GetLevel()) then
		caster:SpendMana(ab:GetManaCost(ab:GetLevel()), ab)
		print(damage*ab:GetSpecialValueFor("cleave_damage")*0.01)
		DoCleaveAttack(caster, target, ab, damage*ab:GetSpecialValueFor("cleave_damage")*0.01,150,400, 600,"particles/units/heroes/hero_sven/sven_spell_great_cleave.vpcf")
	end
end

return M
