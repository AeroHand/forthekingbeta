-- Lua 5.3+. From the repository root: lua scripts/tests/combat-compat.lua
local root = "game/dota_addons/wangzhetest/scripts/vscripts/"
package.path = root .. "?.lua;" .. package.path
function class(base) return base end
function IsValidEntity(entity) return entity and not entity.removed end
AbilityManager, UnitManager, PlayerResource = {}, {}, {}
function UnitManager:AddDefaultAbility() end
function AbilityManager:AddAndSet() end
function PlayerResource:IsValidPlayer() return false end
DAMAGE_TYPE_PHYSICAL, DAMAGE_TYPE_MAGICAL, DAMAGE_TYPE_PURE = 1, 2, 4
UF_SUCCESS, DOTA_UNIT_TARGET_TEAM_ENEMY, DOTA_UNIT_TARGET_FLAG_NOT_ATTACK_IMMUNE = 0, 2, 16384
DOTA_UNIT_TARGET_HERO, DOTA_UNIT_TARGET_BASIC, DOTA_UNIT_TARGET_BUILDING = 1, 18, 4
function UnitFilter(target, team, types, flags, owner)
    assert(team == DOTA_UNIT_TARGET_TEAM_ENEMY and types == 23 and flags == DOTA_UNIT_TARGET_FLAG_NOT_ATTACK_IMMUNE)
    return (target.team == owner or target.immune) and 1 or UF_SUCCESS
end
require("AttacktypeAndDefensetype")
require("systems/damage")
local combat = require("systems/combat_system")

local entities, hits = {}, {}
function EntIndexToHScript(index) return entities[index] end
local function unit(index, armor)
    local u = {armor = armor or 0, modifiers = {}, contexts = {}}
    function u:entindex() assert(not self.removed, "expired handle"); return index end
    function u:GetUnitName() return "test" end
    function u:GetTeamNumber() return self.team end
    function u:GetPhysicalArmorValue() return self.armor end
    function u:GetPlayerOwnerID() return -1 end
    function u:IsRangedAttacker() return true end
    function u:FindAllModifiers() return {} end
    function u:HasModifier(name) return self.modifiers[name] end
    function u:RemoveModifierByName(name) self.modifiers[name] = nil end
    function u:GetContext(name) return self.contexts[name] end
    function u:SetContextNum(name, value) self.contexts[name] = value end
    entities[index] = u
    return u
end

-- Inspect the payload both before and after the addon's filter. The engine's own
-- armor reduction runs outside Lua and is not simulated here.
function ApplyDamage(hit)
    local event = {
        entindex_victim_const = hit.victim:entindex(), entindex_attacker_const = hit.attacker:entindex(),
        damagetype_const = hit.damage_type, damage = hit.damage
    }
    assert(combat:DamageFilter(event))
    hits[#hits + 1] = event
end
local function check(expectedType, expectedDamage)
    local hit = table.remove(hits)
    assert(hit and hit.damagetype_const == expectedType and #hits == 0)
    assert(math.abs(hit.damage - expectedDamage) < 0.00001, "unexpected mitigation")
end

local function reload()
    local u = unit(1)
    local record = CreateAandDSystem(u, "M", "Z")
    record:AddAttacktypeResistance("normal", 0.25, "buff")
    dofile(root .. "AttacktypeAndDefensetype.lua")
    assert(GetAandDSystem(u) == record, "reload erased active units")
    assert(math.abs(record:GetAttacktypeResistance("normal") - (1 - 0.9 * 0.75)) < 0.00001)
end

local function reuse()
    local old = unit(2)
    CreateAandDSystem(old, "P", "W")
    old.removed = true
    local new = unit(2)
    assert(not GetAandDSystem(new), "recycled index inherited stale armor")
    local record = CreateAandDSystem(new, "B", "S")
    assert(not GetAandDSystem(old) and GetAandDSystem(new) == record)
end

local function matrix()
    local source, victim = unit(3), unit(4, 5)
    local n = 0
    for pair, multiplier in pairs(require("config/armor_multipliers")) do
        CreateAandDSystem(source, pair:sub(1, 1), "W")
        CreateAandDSystem(victim, "B", pair:sub(2, 2))
        DamageManager:CustonDamage(source, victim, "P", 100, true)
        check(DAMAGE_TYPE_PHYSICAL, 100 * multiplier)
        DamageManager:CustonDamage(source, victim, "P", 100, false)
        check(DAMAGE_TYPE_PURE, 100 * multiplier / 1.3)
        n = n + 1
    end
    assert(n == 36)
end

local function fallback()
    local source, victim, untyped = unit(5), unit(6, -5), unit(7, 5)
    source.team, victim.team, untyped.team = 2, 2, 3
    CreateAandDSystem(source, "M", "Z")
    CreateAandDSystem(victim, "B", "W")
    DamageManager:CustonDamage(source, untyped, "M", 100, false)
    check(DAMAGE_TYPE_PHYSICAL, 100)
    DamageManager:CustonDamage(untyped, victim, "P", 100, false)
    check(DAMAGE_TYPE_PHYSICAL, 100 * 1.3)
    DamageManager:CustonDamage(untyped, victim, "?", 100, false)
    check(DAMAGE_TYPE_PHYSICAL, 100)
    untyped.immune = true
    DamageManager:CustonDamage(source, untyped, "M", 100, false)
    untyped.immune, untyped.team = false, 2
    DamageManager:CustonDamage(source, untyped, "M", 100, false)
    assert(#hits == 0)
    untyped.removed = true
    DamageManager:CustonDamage(source, untyped, "M", 100, true)
    DamageManager:CustonDamage(untyped, victim, "M", 100, false)
    DamageManager:SpellDamage(source, untyped, 100)
    assert(#hits == 0)
end

local function shields()
    local source, victim = unit(8), unit(9)
    victim.modifiers.modifier_jn_X5_00c_buff = true
    victim.modifiers.modifier_jn_X5_10c_buff = true
    victim.contexts.jn_X5_10c_absorb = 60
    DamageManager:SpellDamage(source, victim, 20)
    assert(#hits == 0 and victim.contexts.jn_X5_10c_absorb == 40)
    victim.contexts.jn_X5_00c_absorb = 10
    DamageManager:SpellDamage(source, victim, 70)
    check(DAMAGE_TYPE_MAGICAL, 20)
    assert(not next(victim.modifiers))
end

local failures = {}
for _, run in ipairs({reload, reuse, matrix, fallback, shields}) do
    local ok, err = pcall(run)
    if not ok then failures[#failures + 1] = err end
end
assert(#failures == 0, table.concat(failures, "\n"))
print("combat compatibility: reload, index reuse, 36 armor pairs, damage fallback and shields passed")
