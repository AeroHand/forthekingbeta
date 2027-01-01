local MissAlert = {}

function MissAlert.ensure()
	if not IsServer or not IsServer() or not CreateModifierThinker then
		return nil
	end
	local existing = GameRules and GameRules._missAlertThinker
	if existing and IsValidEntity(existing) then
		if not existing.HasModifier or existing:HasModifier("modifier_global_miss_alert") then
			return existing
		end
		if existing.AddNewModifier and existing:AddNewModifier(nil, nil, "modifier_global_miss_alert", {}) then
			return existing
		end
	end
	local thinker = CreateModifierThinker(
		nil, nil, "modifier_global_miss_alert", {}, Vector(0, 0, 0), DOTA_TEAM_NEUTRALS, false
	)
	if GameRules and IsValidEntity(thinker) then
		GameRules._missAlertThinker = thinker
	end
	return thinker
end

return MissAlert
