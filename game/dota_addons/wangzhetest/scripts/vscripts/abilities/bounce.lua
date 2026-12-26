local targeting = require("abilities/targeting")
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
		iSourceAttachment = DOTA_PROJECTILE_ATTACHMENT_ATTACK_HITLOCATION,
		bProvidesVision = false,
		bDodgeable = true,
		bIsAttack = true,
		bReplaceExisting = false,
	})

	local start = GameRules:GetGameTime()
	local travel = (target:GetAbsOrigin() - source:GetAbsOrigin()):Length2D() / SPEED
	target:SetContextThink(DoUniqueString(config.thinkName), function()
		if GameRules:GetGameTime() - start < travel then return 0 end

		damage = damage * (1 - reduction)
		DamageManager:CustonDamage(caster, target, UnitManager:GetAttackTypeFromName(caster:GetUnitName()), damage, false)
		if config.sound then target:EmitSound(config.sound) end
		if count < limit then
			config.followUp(caster, ability, target, damage, reduction, count, limit, group, effect)
		end
		return nil
	end, 0)
end
