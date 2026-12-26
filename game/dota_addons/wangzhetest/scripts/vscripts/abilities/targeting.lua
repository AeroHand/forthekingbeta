local M = {}

-- 卸下技能后仍可能收到已经排队的 OnIntervalThink，不能借用同名新技能。
function M.intervalSource(keys)
	if IsValidEntity(keys.ability) and IsValidEntity(keys.caster) then
		return keys.caster, keys.ability
	end
end

-- 只有省略或无法识别的 KV 角色才用默认值。已指定但缺失的实体保持 nil。
function M.resolve(keys, role, fallback)
	if role == "CASTER" then return keys.caster end
	if role == "TARGET" then return keys.target end
	if role == "UNIT" then return keys.unit end
	if role == "ATTACKER" then return keys.attacker end
	return fallback
end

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
