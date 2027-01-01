local removeAuraChild = require("abilities/aura_child")

if OwnerArmaments == nil then
	OwnerArmaments = {}
end

local FAMILIES = {
	{ base = "item_armament_4", buff = "modifier_armament_4_buff", maxLevel = 3 },
	{ base = "item_armament_16", buff = "modifier_armament_16_buff", maxLevel = 3 },
	{ base = "item_armament_19", buff = "modifier_armament_19_buff", maxLevel = 3, rangedOnly = true },
	{ base = "item_armament_23", buff = "modifier_armament_23_buff", maxLevel = 3 },
	{ base = "item_armament_24", buff = "modifier_armament_24_buff", maxLevel = 3, isArmament24 = true },
	{ base = "item_armament_25", buff = "modifier_armament_25_buff", maxLevel = 1 },
	{ base = "item_armament_26", buff = "modifier_armament_26_buff", maxLevel = 3 },
	{ base = "item_armament_33", buff = "modifier_armament_33_buff", maxLevel = 3 },
}

local ITEMS_BY_NAME = {}
local FAMILY_BY_BASE = {}
for i = 1, #FAMILIES do
	local cfg = FAMILIES[i]
	FAMILY_BY_BASE[cfg.base] = cfg
	ITEMS_BY_NAME[cfg.base] = cfg
	for lv = 2, cfg.maxLevel do
		ITEMS_BY_NAME[cfg.base .. "_level" .. lv] = cfg
	end
end

OwnerArmaments._byOwner = OwnerArmaments._byOwner or {}
OwnerArmaments._itemOwner = OwnerArmaments._itemOwner or setmetatable({}, { __mode = "k" })
OwnerArmaments._activeCount = OwnerArmaments._activeCount or 0

local function recountActive(self)
	local n = 0
	for _, map in pairs(self._byOwner) do
		for _ in pairs(map) do
			n = n + 1
		end
	end
	self._activeCount = n
end

function OwnerArmaments:GetFamilyConfig(baseName)
	return FAMILY_BY_BASE[baseName]
end

function OwnerArmaments:NotifySpecial(cfg)
	if cfg and cfg.isArmament24 and CombatSystem and CombatSystem.NoteArmament24 then
		CombatSystem:NoteArmament24()
	end
end

function OwnerArmaments:Reset()
	self._byOwner = {}
	self._itemOwner = setmetatable({}, { __mode = "k" })
	self._activeCount = 0
end

local function isEligibleTarget(unit, cfg)
	if (unit.IsAttackImmune and unit:IsAttackImmune())
		or (unit.HasModifier and unit:HasModifier("modifier_kexuanmajia")) then
		return false
	end
	if not cfg.rangedOnly then
		return true
	end
	return unit.IsRangedAttacker and unit:IsRangedAttacker() == true
end

local function heroHoldsItem(hero, targetItem)
	if not IsValidEntity(hero) or not IsValidEntity(targetItem) then
		return false
	end
	if not hero.GetItemInSlot then
		return true
	end
	for slot = 0, 5 do
		if hero:GetItemInSlot(slot) == targetItem then
			return true
		end
	end
	return false
end

function OwnerArmaments:Register(hero, item, cfg)
	if not cfg or not IsValidEntity(hero) or not IsValidEntity(item) then
		return
	end
	local owner = hero.GetPlayerOwnerID and hero:GetPlayerOwnerID()
	if type(owner) ~= "number" or owner < 0 then
		return
	end
	local map = self._byOwner[owner]
	if not map then
		map = {}
		self._byOwner[owner] = map
	end
	local prev = map[cfg.buff]
	local replaced = prev ~= nil and prev.item ~= item
	map[cfg.buff] = {
		hero = hero,
		item = item,
		buff = cfg.buff,
		rangedOnly = cfg.rangedOnly,
		isArmament24 = cfg.isArmament24,
	}
	self._itemOwner[item] = owner
	if not prev then
		self._activeCount = self._activeCount + 1
	end
	self:NotifySpecial(cfg)
	if AandDSystemTable then
		for _, rec in pairs(AandDSystemTable) do
			local u = rec and rec.Unit
			if IsValidEntity(u) and (not u.IsAlive or u:IsAlive())
				and u.GetPlayerOwnerID and u:GetPlayerOwnerID() == owner
				and isEligibleTarget(u, cfg) then
				if u.RemoveModifierByName then
					local active = u.FindModifierByName and u:FindModifierByName(cfg.buff)
					if active then
						local activeAbility = active.GetAbility and active:GetAbility()
						if activeAbility ~= item then
							u:RemoveModifierByName(cfg.buff)
						end
					elseif replaced and not u.FindModifierByName then
						u:RemoveModifierByName(cfg.buff)
					end
				end
				item:ApplyDataDrivenModifier(hero, u, cfg.buff, nil)
			end
		end
	end
end

function OwnerArmaments:Unregister(hero, item, cfg)
	if not cfg then
		return
	end
	local owner = item and self._itemOwner[item]
	if owner == nil and IsValidEntity(hero) and hero.GetPlayerOwnerID then
		owner = hero:GetPlayerOwnerID()
	end
	if item then
		self._itemOwner[item] = nil
	end
	if type(owner) ~= "number" or owner < 0 then
		owner = nil
	end
	if owner == nil then
		for pid, map in pairs(self._byOwner) do
			local cur = map[cfg.buff]
			if cur and ((item ~= nil and cur.item == item) or (item == nil and not IsValidEntity(cur.item))) then
				owner = pid
				break
			end
		end
	end
	if owner == nil then
		return
	end
	local map = self._byOwner[owner]
	local cur = map and map[cfg.buff]
	if cur and cur.item ~= item and IsValidEntity(cur.item)
		and (item ~= nil or heroHoldsItem(cur.hero, cur.item)) then
		return
	end
	local removedHero = hero or (cur and cur.hero)
	local removedItem = item or (cur and cur.item)
	if cur then
		map[cfg.buff] = nil
		if next(map) == nil then
			self._byOwner[owner] = nil
		end
		recountActive(self)
	end
	if AandDSystemTable then
		local ctx = { caster = removedHero, ability = removedItem, target = nil }
		for _, rec in pairs(AandDSystemTable) do
			local u = rec and rec.Unit
			if IsValidEntity(u) and (not u.IsAlive or u:IsAlive()) and u.FindModifierByName
				and u.GetPlayerOwnerID and u:GetPlayerOwnerID() == owner then
				ctx.target = u
				removeAuraChild(ctx, cfg.buff)
			end
		end
	end
end

function OwnerArmaments:ApplyToUnit(unit)
	if self._activeCount == 0 then
		return
	end
	if not IsValidEntity(unit) or not unit.GetPlayerOwnerID then
		return
	end
	local owner = unit:GetPlayerOwnerID()
	if type(owner) ~= "number" or owner < 0 then
		return
	end
	local map = self._byOwner[owner]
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
			self._byOwner[owner] = nil
		end
		recountActive(self)
	end
end

function OwnerArmaments:RemoveFromUnit(unit)
	if self._activeCount == 0 then
		return
	end
	if not IsValidEntity(unit) or not unit.GetPlayerOwnerID or not unit.RemoveModifierByName then
		return
	end
	local owner = unit:GetPlayerOwnerID()
	if type(owner) ~= "number" or owner < 0 then
		return
	end
	local map = self._byOwner[owner]
	if not map then
		return
	end
	for buff in pairs(map) do
		unit:RemoveModifierByName(buff)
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
