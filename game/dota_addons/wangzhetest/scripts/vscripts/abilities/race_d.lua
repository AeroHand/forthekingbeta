local targeting = require("abilities/targeting")
local M = {}

function M.jn_D1_00(keys)
	local caster = keys.caster
	local ab = keys.ability
	if keys.Mode == 1 then
		ab:ToggleAutoCast()
	end
	if keys.Mode == 2 then
		local target = keys.target
		local damage = keys.Damage
		local targets = FindUnitsInRadius(caster:GetTeamNumber(), target:GetOrigin(), nil, ab:GetSpecialValueFor("radius"), DOTA_UNIT_TARGET_TEAM_ENEMY, DOTA_UNIT_TARGET_BASIC+DOTA_UNIT_TARGET_HERO, DOTA_UNIT_TARGET_FLAG_NOT_ATTACK_IMMUNE, 0, true)
		for i,unit in pairs(targets) do
			if unit ~= target then
				if caster:HasAbility("jn_D1_10b") and HasLabel(unit,"SummonUnit") then
					local ability = caster:FindAbilityByName("jn_D1_10b")
					DamageManager:CustonDamage(caster,unit,UnitManager:GetAttackTypeFromName(caster:GetUnitName()),(damage+ab:GetSpecialValueFor("damage"))*ab:GetSpecialValueFor("damagepercent")*0.01+ability:GetSpecialValueFor("damage"),false)
					caster:GiveMana(ability:GetSpecialValueFor("mana"))
				else
					DamageManager:CustonDamage(caster,unit,UnitManager:GetAttackTypeFromName(caster:GetUnitName()),(damage+ab:GetSpecialValueFor("damage"))*ab:GetSpecialValueFor("damagepercent")*0.01,false)
				end
			else
				DamageManager:CustonDamage(caster,unit,UnitManager:GetAttackTypeFromName(caster:GetUnitName()),ab:GetSpecialValueFor("damage"),true)
			end
		end
		local particleId = ParticleManager:CreateParticle("particles/units/heroes/hero_stormspirit/stormspirit_overload_discharge.vpcf", PATTACH_WORLDORIGIN, caster)
		ParticleManager:SetParticleControl(particleId, 0, target:GetOrigin())
		ParticleManager:ReleaseParticleIndex(particleId)
	end
end

function M.jn_D1_10b(keys)
	local caster = keys.attacker
	local ab = keys.ability
	local target = keys.target
	if HasLabel(target,"SummonUnit") then
		DamageManager:CustonDamage(caster,target,UnitManager:GetAttackTypeFromName(caster:GetUnitName()),ab:GetSpecialValueFor("damage"),false)
		caster:GiveMana(ab:GetSpecialValueFor("mana"))
	end
end

function M.jn_D2_10b_buff(keys)
	local caster = keys.target
	local ab = keys.ability
	local AandD = GetAandDSystem(caster)
	if keys.Mode == 1 then
		AandD:AddAttacktypeResistance("magic",1,ab:GetAbilityName())
	end
	if keys.Mode == 2 then
		AandD:RemoveAttacktypeResistance("magic",ab:GetAbilityName())
	end
end

function M.jn_D3_00( keys )
	local caster = keys.attacker
	local ab = keys.ability
	local target = keys.target
	caster.jn_D3_00_attackcount = (caster.jn_D3_00_attackcount or 0) + 1
	if caster.jn_D3_00_attackcount>=ab:GetSpecialValueFor("attackcount") then
		caster.jn_D3_00_attackcount = 0
		Lightning(caster,caster,target,ab:GetSpecialValueFor("damage"),0.2,ab:GetSpecialValueFor("radius"),1,ab:GetSpecialValueFor("count"),{})
	end
end

function M.jn_D3_10( keys )
	local caster = keys.attacker
	local ab = keys.ability
	local target = keys.target
	caster.jn_D3_10_attackcount = (caster.jn_D3_10_attackcount or 0) + 1
	if caster.jn_D3_10_attackcount>=ab:GetSpecialValueFor("attackcount") then
		caster.jn_D3_10_attackcount = 0
		Lightning(caster,caster,target,ab:GetSpecialValueFor("damage"),0.2,ab:GetSpecialValueFor("radius"),1,ab:GetSpecialValueFor("count"),{})
	end
end

function M.jn_D4_00(keys)
	local caster = keys.caster
	local ab = keys.ability
	local target = keys.target
	if keys.Mode == 1 then
		if not target:HasFlyMovementCapability() then
			if not target:HasModifier(keys.OModifierName) then
				ab:ApplyDataDrivenModifier(caster, target, keys.ModifierName, nil)
			end
		end
	end
	if keys.Mode == 2 then
		target:RemoveModifierByName(keys.ModifierName)
	end
end

function M.jn_D4_10a(keys)
	local caster = keys.caster
	local ab = keys.ability
	local target = keys.target
	if keys.Mode == 1 then
		if not target:HasModifier(keys.OModifierName) then
			ab:ApplyDataDrivenModifier(caster, target, keys.ModifierName, nil)
		end
	end
	if keys.Mode == 2 then
		target:RemoveModifierByName(keys.ModifierName)
	end
end

function M.jn_D4_10c(keys)
	local caster = keys.caster
	local ab = keys.ability
	GetAandDSystem(caster):AddAttacktypeResistance("magic",ab:GetSpecialValueFor("resistance")*0.01,ab:GetAbilityName())
	GetAandDSystem(caster):AddAttacktypeResistance("pierce",ab:GetSpecialValueFor("resistance")*0.01,ab:GetAbilityName())
end

function M.jn_D5_00(keys)
	local caster = keys.caster
	local ab = keys.ability
	if keys.Mode == 1 then
		ab:ToggleAutoCast()
	end
	if keys.Mode == 2 then
		local target = keys.target
		local count = ab:GetSpecialValueFor("count")-1
		local targets = FindUnitsInRadius(caster:GetTeamNumber(),caster:GetAbsOrigin(),nil,ab:GetSpecialValueFor("radius"),DOTA_UNIT_TARGET_TEAM_ENEMY,DOTA_UNIT_TARGET_BASIC+DOTA_UNIT_TARGET_HERO,DOTA_UNIT_TARGET_FLAG_NO_INVIS+DOTA_UNIT_TARGET_FLAG_NOT_ATTACK_IMMUNE,FIND_CLOSEST,true)
		for i,unit in pairs(targets) do
			if unit ~= target then
				local projectile_info =
				{
					Ability = ab,
					Source = caster,
					Target = unit,
					EffectName = "particles/units/heroes/hero_medusa/medusa_base_attack.vpcf",
					iMoveSpeed = 900,
					vSourceLoc = caster:GetAbsOrigin(),
					iSourceAttachment = DOTA_PROJECTILE_ATTACHMENT_ATTACK_1,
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

function M.jn_D5_10b(keys)
	local caster = keys.caster
	local ab = keys.ability
	if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(ab:GetLevel()) then
		caster:CastAbilityImmediately(ab, caster:GetPlayerOwnerID())
	end
end

function M.jn_D6_00(keys)
	local caster, ab = targeting.intervalSource(keys)
	if not ab then return end
	if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(ab:GetLevel()) then
		local targets = FindUnitsInRadius(caster:GetTeamNumber(), caster:GetOrigin(), nil, ab:GetCastRange(), DOTA_UNIT_TARGET_TEAM_ENEMY, DOTA_UNIT_TARGET_BASIC+DOTA_UNIT_TARGET_HERO, DOTA_UNIT_TARGET_FLAG_NOT_CREEP_HERO+DOTA_UNIT_TARGET_FLAG_NO_INVIS+DOTA_UNIT_TARGET_FLAG_NOT_ATTACK_IMMUNE, FIND_CLOSEST, true)
		for i = 1, #targets do
			local unit = targets[i]
			if not HasLabel(unit, "jn_D6_00") and not unit:HasModifier(keys.ModifierName) then
				AddLabel(unit, "jn_D6_00")
				caster:CastAbilityOnTarget(unit, ab, caster:GetPlayerOwnerID())
				return
			end
		end
	end
end

function M.jn_D6_00_removelabel(keys)
	local target = keys.target
	RemoveLabel(target,"jn_D6_00")
end

function M.jn_D6_10a(keys)
	local caster = keys.caster
	local ab = keys.ability
	if keys.Mode == 1 then
		ab:ToggleAutoCast()
	end
	if keys.Mode == 2 then
		local target = keys.target
		local count = ab:GetSpecialValueFor("count")-1
		local targets = FindUnitsInRadius(caster:GetTeamNumber(),caster:GetAbsOrigin(),nil,ab:GetSpecialValueFor("radius"),DOTA_UNIT_TARGET_TEAM_ENEMY,DOTA_UNIT_TARGET_BASIC+DOTA_UNIT_TARGET_HERO,DOTA_UNIT_TARGET_FLAG_NO_INVIS+DOTA_UNIT_TARGET_FLAG_NOT_ATTACK_IMMUNE,FIND_CLOSEST,true)
		local attackeffect = "particles/units/heroes/hero_drow/drow_frost_arrow.vpcf"
		for i,unit in pairs(targets) do
			if unit ~= target then
				local projectile_info =
				{
					Ability = ab,
					Source = caster,
					Target = unit,
					EffectName = attackeffect,
					iMoveSpeed = 900,
					vSourceLoc = caster:GetAbsOrigin(),
					iSourceAttachment = DOTA_PROJECTILE_ATTACHMENT_ATTACK_1,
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
		if caster:HasAbility("jn_D6_10b") then
			if UnitFilter(target,DOTA_UNIT_TARGET_TEAM_ENEMY,DOTA_UNIT_TARGET_HERO+DOTA_UNIT_TARGET_BASIC,DOTA_UNIT_TARGET_FLAG_NOT_CREEP_HERO,caster:GetTeamNumber()) == UF_SUCCESS then
				local ab = caster:FindAbilityByName("jn_D6_10b")
				ab:ApplyDataDrivenModifier(caster, target, "modifier_jn_D6_10b_buff",{duration=ab:GetSpecialValueFor("duration")})
			end
		end
	end
end

function M.jn_D6_10b(keys)
	local caster = keys.attacker
	local ab = keys.ability
	local target = keys.target
	if UnitFilter(target,DOTA_UNIT_TARGET_TEAM_ENEMY,DOTA_UNIT_TARGET_HERO+DOTA_UNIT_TARGET_BASIC,DOTA_UNIT_TARGET_FLAG_NOT_CREEP_HERO,caster:GetTeamNumber()) == UF_SUCCESS then
		ab:ApplyDataDrivenModifier(caster, target, "modifier_jn_D6_10b_buff",{duration=ab:GetSpecialValueFor("duration")})
	end
end

function M.jn_D6_11a(keys)
	local caster, ab = targeting.intervalSource(keys)
	if not ab then return end
	if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(ab:GetLevel()) then
		local targets = FindUnitsInRadius(caster:GetTeamNumber(), caster:GetOrigin(), nil, ab:GetCastRange(), DOTA_UNIT_TARGET_TEAM_ENEMY, DOTA_UNIT_TARGET_BASIC+DOTA_UNIT_TARGET_HERO, DOTA_UNIT_TARGET_FLAG_NO_INVIS, FIND_CLOSEST, true)
		if #targets > 0 then
			local target = targets[1]
			caster:CastAbilityOnPosition(target:GetOrigin(), ab, caster:GetPlayerOwnerID())
		end
	end
end

function M.jn_D7_00(keys)
	local caster = keys.attacker
	local ab = keys.ability
	local target = keys.target
	if UnitFilter(target,DOTA_UNIT_TARGET_TEAM_ENEMY,DOTA_UNIT_TARGET_HERO+DOTA_UNIT_TARGET_BASIC,DOTA_UNIT_TARGET_FLAG_NOT_CREEP_HERO,caster:GetTeamNumber()) == UF_SUCCESS then
		if not target:HasModifier(keys.ModifierName) then
			if RandomInt(0, 100) <= ab:GetSpecialValueFor("chance") then
				if keys.ModifierName == "modifier_jn_D7_10_buff" then
					target:RemoveModifierByName("modifier_jn_D7_00_buff")
				end
				ab:ApplyDataDrivenModifier(caster, target, keys.ModifierName, {duration=ab:GetSpecialValueFor("duration")})
			end
		end
	end
end

function M.jn_D7_00_particle(keys)
	local caster = keys.caster
	local ab = keys.ability
	local target = keys.target
	if keys.Mode == 1 then
		ab.particleId = ParticleManager:CreateParticle("particles/units/heroes/hero_tusk/tusk_frozen_sigil.vpcf", PATTACH_ABSORIGIN, target)
		ParticleManager:SetParticleControlEnt(ab.particleId, 0, target, PATTACH_ABSORIGIN_FOLLOW, nil, target:GetOrigin(), true)
		ParticleManager:SetParticleControlEnt(ab.particleId, 2, caster, PATTACH_ABSORIGIN_FOLLOW, nil, caster:GetOrigin(), true)
		target:EmitSound("Hero_Tusk.WalrusPunch.Cast")
	end
	if keys.Mode == 2 then
		ParticleManager:DestroyParticle(ab.particleId, true)
		target:StopSound("Hero_Tusk.WalrusPunch.Cast")
	end
end

function M.jn_D7_11(keys)
	local caster = keys.caster
	local ab = keys.ability
	local target = keys.target
	if UnitFilter(target,DOTA_UNIT_TARGET_TEAM_ENEMY,DOTA_UNIT_TARGET_HERO+DOTA_UNIT_TARGET_BASIC,DOTA_UNIT_TARGET_FLAG_NOT_CREEP_HERO,caster:GetTeamNumber()) == UF_SUCCESS then
		if target:IsAlive() then
			if target:GetHealth() <= ab:GetSpecialValueFor("health") then
				ab:ApplyDataDrivenModifier(caster, target, "modifier_jn_D7_11_buff", nil)
				KnockBack(caster,target,(target:GetAbsOrigin()-caster:GetAbsOrigin()):Normalized(),0,0.5,0,500,false,0,
					function()
						if target:IsAlive() then
							target:Kill(ab, caster)
						end
					end)
			end
		end
	end
end

return M
