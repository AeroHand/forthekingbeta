local removeAuraChild = require("abilities/aura_child")

if OwnerArmaments == nil then
	OwnerArmaments = {}
end

local FAMILIES = {
	{ base = "item_armament_4", buff = "modifier_armament_4_buff" },
	{ base = "item_armament_16", buff = "modifier_armament_16_buff" },
	{ base = "item_armament_19", buff = "modifier_armament_19_buff", rangedOnly = true },
	{ base = "item_armament_23", buff = "modifier_armament_23_buff" },
	{ base = "item_armament_24", buff = "modifier_armament_24_buff", isArmament24 = true },
	{ base = "item_armament_25", buff = "modifier_armament_25_buff" },
	{ base = "item_armament_26", buff = "modifier_armament_26_buff" },
	{ base = "item_armament_33", buff = "modifier_armament_33_buff" },
}

local ITEMS_BY_NAME = {}
local FAMILY_BY_BASE = {}
for i = 1, #FAMILIES do
	local cfg = FAMILIES[i]
	FAMILY_BY_BASE[cfg.base] = cfg
	ITEMS_BY_NAME[cfg.base] = cfg
	if cfg.base ~= "item_armament_25" then
		ITEMS_BY_NAME[cfg.base .. "_level2"] = cfg
		ITEMS_BY_NAME[cfg.base .. "_level3"] = cfg
	end
end

local _byOwner = {}
local _itemOwner = setmetatable({}, { __mode = "k" })
local _activeCount = 0

local function recountActive()
	local n = 0
	for _, map in pairs(_byOwner) do
		for _ in pairs(map) do
			n = n + 1
		end
	end
	_activeCount = n
end

function OwnerArmaments:GetFamilyConfig(baseName)
	return FAMILY_BY_BASE[baseName]
end

function OwnerArmaments:Reset()
	_byOwner = {}
	_itemOwner = setmetatable({}, { __mode = "k" })
	_activeCount = 0
end

local function isEligibleTarget(unit, cfg)
	if not cfg.rangedOnly then
		return true
	end
	return unit.IsRangedAttacker and unit:IsRangedAttacker() == true
end

function OwnerArmaments:Register(hero, item, cfg)
	if not cfg or not IsValidEntity(hero) or not IsValidEntity(item) then
		return
	end
	local owner = hero.GetPlayerOwnerID and hero:GetPlayerOwnerID()
	if not owner or owner < 0 then
		return
	end
	local map = _byOwner[owner]
	if not map then
		map = {}
		_byOwner[owner] = map
	end
	local prev = map[cfg.buff]
	map[cfg.buff] = {
		hero = hero,
		item = item,
		buff = cfg.buff,
		rangedOnly = cfg.rangedOnly,
		isArmament24 = cfg.isArmament24,
	}
	_itemOwner[item] = owner
	if not prev then
		_activeCount = _activeCount + 1
	end
	if cfg.isArmament24 and CombatSystem and CombatSystem.NoteArmament24 then
		CombatSystem:NoteArmament24()
	end
	if AandDSystemTable then
		for _, rec in pairs(AandDSystemTable) do
			local u = rec and rec.Unit
			if IsValidEntity(u) and (not u.IsAlive or u:IsAlive())
				and u.GetPlayerOwnerID and u:GetPlayerOwnerID() == owner
				and isEligibleTarget(u, cfg) then
				item:ApplyDataDrivenModifier(hero, u, cfg.buff, nil)
			end
		end
	end
end

function OwnerArmaments:Unregister(hero, item, cfg)
	if not cfg then
		return
	end
	local owner = (item and _itemOwner[item]) or (IsValidEntity(hero) and hero.GetPlayerOwnerID and hero:GetPlayerOwnerID())
	if item then
		_itemOwner[item] = nil
	end
	if owner ~= nil and owner >= 0 then
		local map = _byOwner[owner]
		local cur = map and map[cfg.buff]
		if cur and (cur.item == item or not IsValidEntity(cur.item)) then
			map[cfg.buff] = nil
			if next(map) == nil then
				_byOwner[owner] = nil
			end
			recountActive()
		end
	end
	if AandDSystemTable then
		local ctx = { caster = hero, ability = item, target = nil }
		for _, rec in pairs(AandDSystemTable) do
			local u = rec and rec.Unit
			if IsValidEntity(u) and u.FindModifierByName
				and (owner == nil or (u.GetPlayerOwnerID and u:GetPlayerOwnerID() == owner)) then
				ctx.target = u
				removeAuraChild(ctx, cfg.buff)
			end
		end
	end
end

function OwnerArmaments:ApplyToUnit(unit)
	if _activeCount == 0 then
		return
	end
	if not IsValidEntity(unit) or not unit.GetPlayerOwnerID then
		return
	end
	local owner = unit:GetPlayerOwnerID()
	if not owner or owner < 0 then
		return
	end
	local map = _byOwner[owner]
	if not map then
		return
	end
	local stale = false
	for buff, entry in pairs(map) do
		if IsValidEntity(entry.hero) and IsValidEntity(entry.item) then
			if isEligibleTarget(unit, entry) then
				entry.item:ApplyDataDrivenModifier(entry.hero, unit, buff, nil)
			end
		else
			map[buff] = nil
			stale = true
		end
	end
	if stale then
		if next(map) == nil then
			_byOwner[owner] = nil
		end
		recountActive()
	end
end

function OwnerArmaments:RebuildFromHeroes()
	self:Reset()
	if not PlayerS then
		return
	end
	for pos = 1, 8 do
		local hero = PlayerS[pos] and PlayerS[pos].Hero
		if IsValidEntity(hero) and hero.GetItemInSlot then
			for slot = 0, 5 do
				local item = hero:GetItemInSlot(slot)
				if IsValidEntity(item) and item.GetName then
					local cfg = ITEMS_BY_NAME[item:GetName()]
					if cfg then
						self:Register(hero, item, cfg)
					end
				end
			end
		end
	end
end

return OwnerArmaments
