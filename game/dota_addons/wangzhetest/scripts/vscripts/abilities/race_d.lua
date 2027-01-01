local targeting = require("abilities/targeting")
local resistance = require("abilities/resistance")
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
		local targetOrigin = target:GetOrigin()
		local radius = ab._d1Radius
		if radius == nil then
			radius = ab:GetSpecialValueFor("radius")
			ab._d1Radius = radius
		end
		local targets = FindUnitsInRadius(caster:GetTeamNumber(), targetOrigin, nil, radius, DOTA_UNIT_TARGET_TEAM_ENEMY, DOTA_UNIT_TARGET_BASIC+DOTA_UNIT_TARGET_HERO, DOTA_UNIT_TARGET_FLAG_NOT_ATTACK_IMMUNE, 0, true)
		if #targets > 0 then
			local attackType = caster._attackTypeShort
			if not attackType then
				attackType = UnitManager:GetAttackTypeFromName(caster:GetUnitName())
				caster._attackTypeShort = attackType
			end
			local bonusDamage = ab._d1Damage
			if bonusDamage == nil then
				bonusDamage = ab:GetSpecialValueFor("damage")
				ab._d1Damage = bonusDamage
			end
			local splashDamage, d1_10bChecked, d1_10b, summonExtra, summonMana
			for _, unit in pairs(targets) do
				if unit ~= target then
					if not splashDamage then
						local pct = ab._d1Pct
						if pct == nil then
							pct = ab:GetSpecialValueFor("damagepercent") * 0.01
							ab._d1Pct = pct
						end
						splashDamage = (damage + bonusDamage) * pct
					end
					if HasLabel(unit, "SummonUnit") then
						if not d1_10bChecked then
							d1_10bChecked = true
							d1_10b = caster:FindAbilityByName("jn_D1_10b")
							if d1_10b then
								summonExtra = d1_10b._d110bDamage
								if summonExtra == nil then
									summonExtra = d1_10b:GetSpecialValueFor("damage")
									d1_10b._d110bDamage = summonExtra
								end
								summonMana = d1_10b._d110bMana
								if summonMana == nil then
									summonMana = d1_10b:GetSpecialValueFor("mana")
									d1_10b._d110bMana = summonMana
								end
							end
						end
						if d1_10b then
							DamageManager:CustomDamage(caster, unit, attackType, splashDamage + summonExtra, false)
							caster:GiveMana(summonMana)
						else
							DamageManager:CustomDamage(caster, unit, attackType, splashDamage, false)
						end
					else
						DamageManager:CustomDamage(caster, unit, attackType, splashDamage, false)
					end
				else
					DamageManager:CustomDamage(caster, unit, attackType, bonusDamage, true)
				end
			end
		end
		local particleId = ParticleManager:CreateParticle("particles/units/heroes/hero_stormspirit/stormspirit_overload_discharge.vpcf", PATTACH_WORLDORIGIN, caster)
		ParticleManager:SetParticleControl(particleId, 0, targetOrigin)
		ParticleManager:ReleaseParticleIndex(particleId)
	end
end

function M.jn_D1_10b(keys)
	local caster = keys.attacker
	local ab = keys.ability
	local target = keys.target
	if HasLabel(target,"SummonUnit") then
		DamageManager:CustomDamage(caster,target,UnitManager:GetAttackTypeFromName(caster:GetUnitName()),ab:GetSpecialValueFor("damage"),false)
		caster:GiveMana(ab:GetSpecialValueFor("mana"))
	end
end

function M.jn_D2_10b_buff(keys)
	resistance(keys.target, keys, "magic", "jn_D2_10b", 1)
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
	resistance(keys.caster, keys, "magic", "jn_D4_10c")
	resistance(keys.caster, keys, "pierce", "jn_D4_10c")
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
		local casterOrigin = caster:GetAbsOrigin()
		local targets = FindUnitsInRadius(caster:GetTeamNumber(),casterOrigin,nil,ab:GetSpecialValueFor("radius"),DOTA_UNIT_TARGET_TEAM_ENEMY,DOTA_UNIT_TARGET_BASIC+DOTA_UNIT_TARGET_HERO,DOTA_UNIT_TARGET_FLAG_NO_INVIS+DOTA_UNIT_TARGET_FLAG_NOT_ATTACK_IMMUNE,FIND_CLOSEST,true)
		for i,unit in pairs(targets) do
			if unit ~= target then
				local projectile_info =
				{
					Ability = ab,
					Source = caster,
					Target = unit,
					EffectName = "particles/units/heroes/hero_medusa/medusa_base_attack.vpcf",
					iMoveSpeed = 900,
					vSourceLoc = casterOrigin,
					iSourceAttachment = DOTA_PROJECTILE_ATTACHMENT_ATTACK_1,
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
		DamageManager:CustomDamage(caster,target,UnitManager:GetAttackTypeFromName(caster:GetUnitName()),caster:GetAttackDamage(),false)
	end
end

function M.jn_D5_10b(keys)
	local caster = keys.caster
	local ab = keys.ability
	if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(-1) then
		caster:CastAbilityImmediately(ab, caster:GetPlayerOwnerID())
	end
end

function M.jn_D6_00(keys)
	local caster, ab = targeting.intervalSource(keys)
	if not ab then return end
	if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(-1) then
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
		local casterOrigin = caster:GetAbsOrigin()
		local targets = FindUnitsInRadius(caster:GetTeamNumber(),casterOrigin,nil,ab:GetSpecialValueFor("radius"),DOTA_UNIT_TARGET_TEAM_ENEMY,DOTA_UNIT_TARGET_BASIC+DOTA_UNIT_TARGET_HERO,DOTA_UNIT_TARGET_FLAG_NO_INVIS+DOTA_UNIT_TARGET_FLAG_NOT_ATTACK_IMMUNE,FIND_CLOSEST,true)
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
					vSourceLoc = casterOrigin,
					iSourceAttachment = DOTA_PROJECTILE_ATTACHMENT_ATTACK_1,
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
		DamageManager:CustomDamage(caster,target,UnitManager:GetAttackTypeFromName(caster:GetUnitName()),caster:GetAttackDamage(),false)
		local d6b = caster:FindAbilityByName("jn_D6_10b")
		if d6b and UnitFilter(target,DOTA_UNIT_TARGET_TEAM_ENEMY,DOTA_UNIT_TARGET_HERO+DOTA_UNIT_TARGET_BASIC,DOTA_UNIT_TARGET_FLAG_NOT_CREEP_HERO,caster:GetTeamNumber()) == UF_SUCCESS then
			d6b:ApplyDataDrivenModifier(caster, target, "modifier_jn_D6_10b_buff",{duration=d6b:GetSpecialValueFor("duration")})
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
	if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(-1) then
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
	local target = keys.target
	if not IsValidEntity(target) then return end
	if keys.Mode == 2 then
		target:StopSound("Hero_Tusk.WalrusPunch.Cast")
		return
	end
	local caster, ability = keys.caster, keys.ability
	if not IsValidEntity(caster) or not IsValidEntity(ability) then return end
	-- 同一个施法者可以冰冻多个目标。将特效交给各自的修饰器管理。
	local name = "modifier_" .. ability:GetAbilityName() .. "_buff"
	local buff = target:FindModifierByNameAndCaster(name, caster)
	if not buff then return end
	local particle = ParticleManager:CreateParticle("particles/units/heroes/hero_tusk/tusk_frozen_sigil.vpcf", PATTACH_ABSORIGIN, target)
	ParticleManager:SetParticleControlEnt(particle, 0, target, PATTACH_ABSORIGIN_FOLLOW, "", target:GetOrigin(), true)
	ParticleManager:SetParticleControlEnt(particle, 2, caster, PATTACH_ABSORIGIN_FOLLOW, "", caster:GetOrigin(), true)
	buff:AddParticle(particle, true, false, -1, false, false)
	target:EmitSound("Hero_Tusk.WalrusPunch.Cast")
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
						if IsValidEntity(target) and target:IsAlive() and IsValidEntity(ab) and IsValidEntity(caster) then
							target:Kill(ab, caster)
						end
					end)
			end
		end
	end
end

return M
