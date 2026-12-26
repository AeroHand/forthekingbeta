local targeting = require("abilities/targeting")
local scheduleGameTime = require("abilities/common").scheduleGameTime
local SPEED = 900

-- 每跳仍由命中对象计时。投射物仅负责表现，伤害和续跳按原飞行时间结算。
return function(config, caster, ability, source, damage, reduction, count, limit, group, effect)
	count = count + 1
	table.insert(group, source)
	local target = targeting.nextBounce(caster, ability, source, group)
	if not target then return end

	ProjectileManager:CreateTrackingProjectile({
		Ability = ability,
		Source = source,
		Target = target,
		EffectName = effect,
		iMoveSpeed = SPEED,
		vSourceLoc = source:GetAbsOrigin(),
		iSourceAttachment = DOTA_PROJECTILE_ATTACHMENT_HITLOCATION,
		bProvidesVision = false,
		bDodgeable = true,
		bIsAttack = true,
		bReplaceExisting = false,
	})

	local travel = (target:GetAbsOrigin() - source:GetAbsOrigin()):Length2D() / SPEED
	scheduleGameTime(target, config.thinkName, travel, function()
		if not IsValidEntity(caster) or not IsValidEntity(ability) then return nil end

		damage = damage * (1 - reduction)
		DamageManager:CustonDamage(caster, target, UnitManager:GetAttackTypeFromName(caster:GetUnitName()), damage, false)
		if config.sound then target:EmitSound(config.sound) end
		if count < limit then
			config.followUp(caster, ability, target, damage, reduction, count, limit, group, effect)
		end
	end)
end
