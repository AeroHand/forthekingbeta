local M = {}

function M.jn_king_30_effect(keys)
	local caster = keys.caster
	local target = keys.target
	local targetOrigin = target:GetAbsOrigin()
	local particleId = ParticleManager:CreateParticle(keys.EffectName, PATTACH_ABSORIGIN_FOLLOW, target)
	ParticleManager:SetParticleControlOrientation(particleId, 1, (targetOrigin-caster:GetAbsOrigin()):Normalized(), Vector(0,0,0), Vector(0,0,0))
	ParticleManager:SetParticleControl(particleId, 1, targetOrigin)
	ParticleManager:ReleaseParticleIndex(particleId)
end

function M.jn_king_70(keys)
	local caster = keys.caster
	local target = keys.target
	local ab = keys.ability
	target:Kill(ab, caster)
end

return M
