modifier_facility_invulnerable = class({})

function modifier_facility_invulnerable:IsHidden()
	return true
end

function modifier_facility_invulnerable:IsPurgable()
	return false
end

function modifier_facility_invulnerable:IsDebuff()
	return false
end

function modifier_facility_invulnerable:RemoveOnDeath()
	return false
end

function modifier_facility_invulnerable:CheckState()
	return {
		[MODIFIER_STATE_INVULNERABLE] = true,
	}
end
