-- 同一军备取最后命中的栏位。队友二级军备覆盖自己的一级，按原顺序掷骰。
local base, upgraded, buffs = {}, {}, {}
for i, id in ipairs({7, 8, 17, 18, 32}) do
	local name = "item_armament_" .. id
	base[name] = i
	upgraded[name .. "_level2"] = i
	buffs[i] = "modifier_armament_" .. id .. "_buff"
end

local function scanHero(hero, isOwner, allowUpgraded, items, owners, isUpgraded)
	if not hero.GetItemInSlot then
		return items, owners, isUpgraded
	end
	for slot = 0, 5 do
		local item = hero:GetItemInSlot(slot)
		if item then
			local name = item:GetName()
			local upIdx = allowUpgraded and upgraded[name]
			if upIdx then
				if not items then items, owners, isUpgraded = {}, {}, {} end
				items[upIdx] = item
				owners[upIdx] = hero
				isUpgraded[upIdx] = true
			elseif isOwner then
				local baseIdx = base[name]
				if baseIdx and (not isUpgraded or not isUpgraded[baseIdx]) then
					if not items then items, owners, isUpgraded = {}, {}, {} end
					items[baseIdx] = item
					owners[baseIdx] = hero
				end
			end
		end
	end
	return items, owners, isUpgraded
end

return function(unit, position, team)
	local items, owners, isUpgraded
	local first = team == DOTA_TEAM_GOODGUYS and 1 or 5
	local ownerScanned = false
	for pos = first, first + 3 do
		local hero = PlayerS[pos] and PlayerS[pos].Hero
		local isOwner = (pos == position)
		if isOwner then ownerScanned = true end
		if IsValidEntity(hero) then
			items, owners, isUpgraded = scanHero(hero, isOwner, true, items, owners, isUpgraded)
		end
	end
	if not ownerScanned and position then
		local owner = PlayerS[position] and PlayerS[position].Hero
		if IsValidEntity(owner) then
			items, owners, isUpgraded = scanHero(owner, true, false, items, owners, isUpgraded)
		end
	end
	if not items then return end
	for i, modifier in ipairs(buffs) do
		local item = items[i]
		if item and RandomInt(0, 100) <= item:GetSpecialValueFor("chance") then
			item:ApplyDataDrivenModifier(owners[i], unit, modifier, {})
		end
	end
end
