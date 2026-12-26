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

function AandDSystem:new(o)
	o = o or {}
	setmetatable(o, self)
	self.__index = self
	return o
end

-- 从 config/armor_multipliers.lua 派生初始抗性，保持单一数据源。
AandDSystem.DefaultResistance = {}
for atkName, atkShort in pairs(ATTACK_SHORT) do
	for defName, defShort in pairs(DEFENSE_SHORT) do
		AandDSystem.DefaultResistance[atkName .. "VS" .. defName] = 1 - armorMultipliers[atkShort .. defShort]
	end
end

function AandDSystem:Init()
	self.attacktype_ability = {
		normal = "AB",
		pierce = "AP",
		magic = "AM",
		siege = "AS",
		chaos = "AL",
		hero = "AH",
	}
	self.defensetype_ability = {
		small = "DW",
		medium = "DS",
		large = "DZ",
		fort = "DC",
		hero = "DH",
		none = "DB",
	}
	self.ResistanceTable = {
		["normal"] = {},
		["pierce"] = {},
		["magic"] = {},
		["siege"] = {},
		["chaos"] = {},
		["hero"] = {},
	}
	self.Resistance = {
		["normal"] = 0,
		["pierce"] = 0,
		["magic"] = 0,
		["siege"] = 0,
		["chaos"] = 0,
		["hero"] = 0,
	}
end

function AandDSystem:UpdateResistance(sattacktype)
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
	self.ResistanceTable[sattacktype][sname] = 0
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
	if sdefensetype == "W" then return "small" end
	if sdefensetype == "S" then return "medium" end
	if sdefensetype == "Z" then return "large" end
	if sdefensetype == "C" then return "fort" end
	if sdefensetype == "H" then return "hero" end
	if sdefensetype == "B" then return "none" end
	return sdefensetype
end

function AandDSystem:TransAttackType(sattacktype)
	if sattacktype == "B" then return "normal" end
	if sattacktype == "P" then return "pierce" end
	if sattacktype == "M" then return "magic" end
	if sattacktype == "S" then return "siege" end
	if sattacktype == "L" then return "chaos" end
	if sattacktype == "H" then return "hero" end
	return sattacktype
end

-- 给单位添加攻防系统，并且初始化抗性。
function CreateAandDSystem(hunit, sattacktype, sdefensetype)
	local AandD = AandDSystem:new()
	local s = hunit:entindex()
	AandDSystemTable[s] = AandD
	AandD:Init()
	AandD.Unit = hunit
	sattacktype = AandD:TransAttackType(sattacktype)
	sdefensetype = AandD:TransDefenseType(sdefensetype)
	-- 注册被动技能时 OnCreated 可以立即读取攻防类型。
	AandD.AttackType = sattacktype
	AandD.Defensetype = sdefensetype

	-- 初始化抗性
	for i, v in pairs(AandD.attacktype_ability) do
		AandD:AddAttacktypeResistance(i, AandD.DefaultResistance[i .. "VS" .. sdefensetype], v)
	end

	UnitManager:AddDefaultAbility(AandD.Unit)

	AandD.AttackTypeAbility = AbilityManager:AddAndSet(AandD.Unit, AandD.attacktype_ability[sattacktype])
	AandD.DefenseTypeAbility = AbilityManager:AddAndSet(AandD.Unit, AandD.defensetype_ability[sdefensetype])

	return AandD
end
