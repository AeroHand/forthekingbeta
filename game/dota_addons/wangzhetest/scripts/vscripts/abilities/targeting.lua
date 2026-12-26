local M = {}

-- 弹射按 FIND_CLOSEST 排列。比较实体时沿用句柄的相等语义，避免跨帧缓存实体索引。
function M.wasHit(group, unit)
	for i = 1, #group do
		if group[i] == unit then
			return true
		end
	end
	return false
end

function M.nextBounce(caster, ability, target, group)
	local targets = FindUnitsInRadius(
		caster:GetTeamNumber(), target:GetAbsOrigin(), nil, ability:GetSpecialValueFor("radius"),
		DOTA_UNIT_TARGET_TEAM_ENEMY, DOTA_UNIT_TARGET_BASIC + DOTA_UNIT_TARGET_HERO,
		DOTA_UNIT_TARGET_FLAG_NO_INVIS + DOTA_UNIT_TARGET_FLAG_NOT_ATTACK_IMMUNE, FIND_CLOSEST, true)
	for i = 1, #targets do
		if not M.wasHit(group, targets[i]) then
			return targets[i]
		end
	end
end

-- 每次触发都从实体重新计数，保留升级、出售、换兵后的即时结果。
function M.countOwnedBases(caster)
	local targets = Entities:FindAllByName(caster:GetName())
	local name = caster:GetUnitName()
	local owner = caster:GetPlayerOwnerID()
	local count = 0
	for _, unit in pairs(targets) do
		if unit:GetUnitName() == name and unit:HasAbility("build_base") and unit:GetPlayerOwnerID() == owner then
			count = count + 1
		end
	end
	return count
end

return M
