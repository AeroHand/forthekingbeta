-- Global miss-alert listener replacing per-unit AandD / modifier_common_dont_touch_me.
-- Attached once to an immortal thinker; only fires overhead MISS for registered combat units.

modifier_global_miss_alert = class({})

function modifier_global_miss_alert:IsHidden()
	return true
end

function modifier_global_miss_alert:IsPurgable()
	return false
end

function modifier_global_miss_alert:IsDebuff()
	return false
end

function modifier_global_miss_alert:RemoveOnDeath()
	return false
end

function modifier_global_miss_alert:DeclareFunctions()
	return {
		MODIFIER_EVENT_ON_ATTACK_FAIL,
	}
end

function modifier_global_miss_alert:OnAttackFail(params)
	if not IsServer() then
		return
	end
	local attacker = params and params.attacker
	if not attacker or attacker:IsNull() then
		return
	end
	local getRecord = GetAandDSystemUnchecked or GetAandDSystem
	if getRecord and getRecord(attacker) ~= nil
		and not (attacker.HasAbility and attacker:HasAbility("AandD")) then
		SendOverheadEventMessage(nil, OVERHEAD_ALERT_MISS, attacker, 0, nil)
	end
end
