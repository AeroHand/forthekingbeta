local targeting = require("abilities/targeting")
local scheduleGameTime = require("core/schedule_game_time")
local SPEED = 900

-- 伤害和续跳按飞行时间结算。脚本投射物没有原生攻击记录，不能标记为普攻。
return function(config, caster, ability, source, damage, reduction, count, limit, group, effect)
	count = count + 1
	table.insert(group, source)
	local target = targeting.nextBounce(caster, ability, source, group)
	if not target then return end

	local sourceOrigin = source:GetAbsOrigin()
	ProjectileManager:CreateTrackingProjectile({
		Ability = ability,
		Source = source,
		Target = target,
		EffectName = effect,
		iMoveSpeed = SPEED,
		vSourceLoc = sourceOrigin,
		iSourceAttachment = DOTA_PROJECTILE_ATTACHMENT_HITLOCATION,
		bProvidesVision = false,
		bDodgeable = true,
		bIsAttack = false,
		bReplaceExisting = false,
	})

	local travel = (target:GetAbsOrigin() - sourceOrigin):Length2D() / SPEED
	scheduleGameTime(target, config.thinkName, travel, function()
		if not IsValidEntity(caster) or not IsValidEntity(ability) then return nil end

		damage = damage * (1 - reduction)
		DamageManager:CustomDamage(caster, target, UnitManager:GetAttackTypeFromName(caster:GetUnitName()), damage, false)
		if config.sound then target:EmitSound(config.sound) end
		if count < limit then
			config.followUp(caster, ability, target, damage, reduction, count, limit, group, effect)
		end
	end)
end
