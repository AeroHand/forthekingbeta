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

local function isRegisteredCombatUnit(attacker)
	local getRecord = GetAandDSystemUnchecked or GetAandDSystem
	if getRecord then
		return getRecord(attacker) ~= nil
	end
	-- Isolated LinkLuaModifier VM fallback: match legacy AandD unit domain
	-- (non-hero, non-dummy, non-effigy, non-kexuanmajia combat units).
	if attacker.IsRealHero and attacker:IsRealHero() then
		return false
	end
	if attacker.HasAbility and (attacker:HasAbility("build_base") or attacker:HasAbility("kexuanmajia")) then
		return false
	end
	local name = attacker.GetUnitName and attacker:GetUnitName()
	if name and string.sub(name, 1, 10) == "npc_dummy_" then
		return false
	end
	return true
end

function modifier_global_miss_alert:OnAttackFail(params)
	if not IsServer() then
		return
	end
	local attacker = params and params.attacker
	if not attacker or attacker:IsNull() then
		return
	end
	if isRegisteredCombatUnit(attacker)
		and not (attacker.HasAbility and attacker:HasAbility("AandD")) then
		SendOverheadEventMessage(nil, OVERHEAD_ALERT_MISS, attacker, 0, nil)
	end
end
