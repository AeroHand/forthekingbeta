-- 同一军备取最后命中的栏位。队友二级军备覆盖自己的一级，按原顺序掷骰。
local base, upgraded, buffs = {}, {}, {}
local selfNames, teamNames = {}, {}
for i, id in ipairs({7, 8, 17, 18, 32}) do
	local name = "item_armament_" .. id
	selfNames[i], teamNames[i] = name, name .. "_level2"
	base[name] = i
	upgraded[name .. "_level2"] = i
	buffs[i] = "modifier_armament_" .. id .. "_buff"
end

local function hasAny(hero, names)
	for _, name in ipairs(names) do
		if hero:HasItemInInventory(name) then return true end
	end
	return false
end

local function collect(hero, names, items, owners)
	for slot = 0, 5 do
		local item = hero:GetItemInSlot(slot)
		local index = item and names[item:GetName()]
		if index then
			items[index] = item
			owners[index] = hero
		end
	end
end

return function(unit, position, team)
	local items, owners
	local owner = PlayerS[position] and PlayerS[position].Hero
	if IsValidEntity(owner) and hasAny(owner, selfNames) then
		items, owners = {}, {}
		collect(owner, base, items, owners)
	end
	local first = team == DOTA_TEAM_GOODGUYS and 1 or 5
	for pos = first, first + 3 do
		local hero = PlayerS[pos] and PlayerS[pos].Hero
		if IsValidEntity(hero) and hasAny(hero, teamNames) then
			if not items then items, owners = {}, {} end
			collect(hero, upgraded, items, owners)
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
