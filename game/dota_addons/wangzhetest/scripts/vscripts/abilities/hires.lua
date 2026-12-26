local bounce = require("abilities/bounce")
local targeting = require("abilities/targeting")
local M = {}

local siegeBounce = {
	thinkName = "jn_hire_8",
	followUp = function(caster, ab, target, damage, reduction, count, limit, group)
		jn_hire_8_1(caster, ab, target, damage, reduction, count, limit, group)
	end,
}

function M.jn_hire_8_1(caster, ab, target, damage, reducedamage, count, maxcount, group)
	bounce(siegeBounce, caster, ab, target, damage, reducedamage, count, maxcount, group,
		"particles/base_attacks/ranged_siege_bad.vpcf")
end

function M.jn_hire_8(keys)
	local caster = keys.attacker
	local ab = keys.ability
	local target = keys.target
	local damage = keys.Damage
	jn_hire_8_1(caster,ab,target,damage,ab:GetSpecialValueFor("reducedamage")*0.01,0,ab:GetSpecialValueFor("count"),{})
end

function M.jn_hire_12c(keys)
	local caster, ab = targeting.intervalSource(keys)
	if not ab then return end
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
