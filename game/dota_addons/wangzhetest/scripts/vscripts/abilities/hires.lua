local targeting = require("abilities/targeting")
local M = {}

function M.jn_hire_8_1(caster,ab,target,damage,reducedamage,count,maxcount,group)
	count = count + 1
	table.insert(group,target)
	local target_other = targeting.nextBounce(caster, ab, target, group)
	if target_other then
		local projectile_info =
		{
			Ability = ab,
			Source = target,
			Target = target_other,
			EffectName = "particles/base_attacks/ranged_siege_bad.vpcf",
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
		target_other:SetContextThink(DoUniqueString("jn_hire_8"),
			function()
				local now = GameRules:GetGameTime()
				if now - last_time >= time then
					damage = damage * (1-reducedamage)
					DamageManager:CustonDamage(caster,target_other,UnitManager:GetAttackTypeFromName(caster:GetUnitName()),damage,false)
					if count < maxcount then
						jn_hire_8_1(caster,ab,target_other,damage,reducedamage,count,maxcount,group)
					end
					return nil
				end
				return 0
			end
		,0)
	end
end

function M.jn_hire_8(keys)
	local caster = keys.attacker
	local ab = keys.ability
	local target = keys.target
	local damage = keys.Damage
	jn_hire_8_1(caster,ab,target,damage,ab:GetSpecialValueFor("reducedamage")*0.01,0,ab:GetSpecialValueFor("count"),{})
end

function M.jn_hire_12c(keys)
	local caster = keys.caster
	local ab = keys.ability
	if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(ab:GetLevel()) then
		local targets = FindUnitsInRadius(caster:GetTeamNumber(), caster:GetOrigin(), nil, ab:GetCastRange(), DOTA_UNIT_TARGET_TEAM_ENEMY, DOTA_UNIT_TARGET_BASIC+DOTA_UNIT_TARGET_HERO, DOTA_UNIT_TARGET_FLAG_NO_INVIS, FIND_CLOSEST, true)
		for i = 1, #targets do
			local unit = targets[i]
			if not HasLabel(unit, "jn_hire_12c") and not unit:HasModifier(keys.ModifierName) then
				AddLabel(unit, "jn_hire_12c")
				caster:CastAbilityOnTarget(unit, ab, caster:GetPlayerOwnerID())
				return
			end
		end
	end
end

function M.jn_hire_12c_removelabel(keys)
	local target = keys.target
	target:StopSound("Hero_DoomBringer.Doom")
	RemoveLabel(target,"jn_hire_12c")
end

return M
