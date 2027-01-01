local armorMultipliers = require("config/armor_multipliers")

local ATTACK_SHORT = {
	normal = "B",
	pierce = "P",
	magic = "M",
	siege = "S",
	chaos = "L",
	hero = "H",
}

local DEFENSE_SHORT = {
	small = "W",
	medium = "S",
	large = "Z",
	fort = "C",
	hero = "H",
	none = "B",
}

local ATTACK_SHORT_TO_NAME = {
	B = "normal",
	P = "pierce",
	M = "magic",
	S = "siege",
	L = "chaos",
	H = "hero",
}

local DEFENSE_SHORT_TO_NAME = {
	W = "small",
	S = "medium",
	Z = "large",
	C = "fort",
	H = "hero",
	B = "none",
}

local ATTACKTYPE_ABILITY = {
	normal = "AB",
	pierce = "AP",
	magic = "AM",
	siege = "AS",
	chaos = "AL",
	hero = "AH",
}

local DEFENSETYPE_ABILITY = {
	small = "DW",
	medium = "DS",
	large = "DZ",
	fort = "DC",
	hero = "DH",
	none = "DB",
}

local ZERO_RESISTANCE = {
	normal = 0,
	pierce = 0,
	magic = 0,
	siege = 0,
	chaos = 0,
	hero = 0,
}

local _spawnCount = 0
local CLEANUP_INTERVAL = 256

if AandDSystem == nil then
	AandDSystem = class({})
end
-- 热更时保留在场单位的光环和临时抗性。引擎可以把旧索引分给另一实体。
AandDSystemTable = AandDSystemTable or {}

function GetAandDSystem(hunit)
	if not IsValidEntity(hunit) then return nil end
	local record = AandDSystemTable[hunit:entindex()]
	if record and record.Unit == hunit then return record end
	return nil
end

function GetAandDSystemUnchecked(hunit)
	local record = AandDSystemTable[hunit:entindex()]
	if record and record.Unit == hunit then return record end
	return nil
end

function GetAandDSystemByIndex(hunit, index)
	local record = AandDSystemTable[index]
	if record and record.Unit == hunit then return record end
	return nil
end

function AandDSystem:new(o)
	o = o or {}
	setmetatable(o, self)
	self.__index = self
	return o
end

-- 从 config/armor_multipliers.lua 派生初始抗性，保持单一数据源。
AandDSystem.attacktype_ability = ATTACKTYPE_ABILITY
AandDSystem.defensetype_ability = DEFENSETYPE_ABILITY
AandDSystem.DefaultResistance = {}
local DEFAULT_RESISTANCE_BY_DEFENSE = {}
for defName, defShort in pairs(DEFENSE_SHORT) do
	local row = {}
	for atkName, atkShort in pairs(ATTACK_SHORT) do
		local value = 1 - armorMultipliers[atkShort .. defShort]
		row[atkName] = value
		AandDSystem.DefaultResistance[atkName .. "VS" .. defName] = value
	end
	DEFAULT_RESISTANCE_BY_DEFENSE[defName] = row
end

local function ensureMutableResistance(self)
	if self.ResistanceTable ~= nil then
		return
	end
	local base = self.Resistance
	local baseDefense = self._baseDefenseType
	local rt = {}
	local res = {}
	for atkName, abName in pairs(ATTACKTYPE_ABILITY) do
		local v = base[atkName]
		rt[atkName] = baseDefense and { [abName] = v } or {}
		res[atkName] = v
	end
	self.ResistanceTable = rt
	self.Resistance = res
end

function AandDSystem:Init(defenseType)
	local base = defenseType and DEFAULT_RESISTANCE_BY_DEFENSE[defenseType]
	self.Resistance = base or ZERO_RESISTANCE
	self._baseDefenseType = base and defenseType or nil
	self.ResistanceTable = nil
end

function AandDSystem:UpdateResistance(sattacktype)
	if not self.ResistanceTable then
		return
	end
	local r = 1
	for _, resistance in pairs(self.ResistanceTable[sattacktype]) do
		r = r * (1 - resistance)
	end
	self.Resistance[sattacktype] = 1 - r
end

-- sname 为索引，可用作修改或删除所添加的抗性，不填则返回系统生成的唯一索引。
function AandDSystem:AddAttacktypeResistance(sattacktype, fresistance, sname)
	if not ATTACK_SHORT[sattacktype] then
		return
	end
	ensureMutableResistance(self)
	sname = sname or DoUniqueString(sattacktype)
	self.ResistanceTable[sattacktype][sname] = fresistance
	self:UpdateResistance(sattacktype)
	return sname
end

function AandDSystem:RemoveAttacktypeResistance(sattacktype, sname)
	if not ATTACK_SHORT[sattacktype] then
		return
	end
	if type(sname) ~= "string" then
		return
	end
	if not self.ResistanceTable and not (self._baseDefenseType and sname == ATTACKTYPE_ABILITY[sattacktype]) then
		return
	end
	ensureMutableResistance(self)
	self.ResistanceTable[sattacktype][sname] = nil
	self:UpdateResistance(sattacktype)
end

function AandDSystem:GetAttacktypeResistance(sattacktype)
	return self.Resistance[sattacktype]
end

function AandDSystem:GetUnit()
	return self.Unit
end

function AandDSystem:GetAttackType()
	return self.AttackType
end

function AandDSystem:GetDefensetype()
	return self.Defensetype
end

function AandDSystem:TransDefenseType(sdefensetype)
	return DEFENSE_SHORT_TO_NAME[sdefensetype] or sdefensetype
end

function AandDSystem:TransAttackType(sattacktype)
	return ATTACK_SHORT_TO_NAME[sattacktype] or sattacktype
end

-- 给单位添加攻防系统，并且初始化抗性。
function CreateAandDSystem(hunit, sattacktype, sdefensetype, unitName)
	_spawnCount = _spawnCount + 1
	if _spawnCount >= CLEANUP_INTERVAL then
		_spawnCount = 0
		for idx, rec in pairs(AandDSystemTable) do
			if not IsValidEntity(rec.Unit) then
				AandDSystemTable[idx] = nil
			end
		end
	end

	local AandD = AandDSystem:new()
	local s = hunit:entindex()
	AandDSystemTable[s] = AandD
	sattacktype = AandD:TransAttackType(sattacktype)
	sdefensetype = AandD:TransDefenseType(sdefensetype)
	AandD:Init(sdefensetype)
	AandD.Unit = hunit
	-- 注册被动技能时 OnCreated 可以立即读取攻防类型。
	AandD.AttackType = sattacktype
	AandD.Defensetype = sdefensetype

	local resolvedName = UnitManager:AddDefaultAbility(AandD.Unit, unitName) or unitName
	if resolvedName == "npc_unit_huweidui_left_BZ" or resolvedName == "npc_unit_huweidui_right_BZ" then
		AbilityManager:AddAndSet(AandD.Unit, "jn_hwd_shanbi")
	end

	AandD.AttackTypeAbility = AbilityManager:AddAndSet(AandD.Unit, ATTACKTYPE_ABILITY[sattacktype])
	AandD.DefenseTypeAbility = AbilityManager:AddAndSet(AandD.Unit, DEFENSETYPE_ABILITY[sdefensetype])

	if KingLevelupAura and KingLevelupAura.AttachIfEligible then
		KingLevelupAura:AttachIfEligible(AandD.Unit, resolvedName)
	end
	if OwnerArmaments and OwnerArmaments.ApplyToUnit then
		OwnerArmaments:ApplyToUnit(AandD.Unit)
	end

	return AandD
end
