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
require("systems/armor_resistance")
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
    dofile(root .. "systems/armor_resistance.lua")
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
        DamageManager:CustomDamage(source, victim, "P", 100, true)
        check(DAMAGE_TYPE_PHYSICAL, 100 * multiplier)
        DamageManager:CustomDamage(source, victim, "P", 100, false)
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
    DamageManager:CustomDamage(source, untyped, "M", 100, false)
    check(DAMAGE_TYPE_PHYSICAL, 100)
    DamageManager:CustomDamage(untyped, victim, "P", 100, false)
    check(DAMAGE_TYPE_PHYSICAL, 100 * 1.3)
    DamageManager:CustomDamage(untyped, victim, "?", 100, false)
    check(DAMAGE_TYPE_PHYSICAL, 100)
    untyped.immune = true
    DamageManager:CustomDamage(source, untyped, "M", 100, false)
    untyped.immune, untyped.team = false, 2
    DamageManager:CustomDamage(source, untyped, "M", 100, false)
    assert(#hits == 0)
    untyped.removed = true
    DamageManager:CustomDamage(source, untyped, "M", 100, true)
    DamageManager:CustomDamage(untyped, victim, "M", 100, false)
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

local function cowAndCleanup()
    local a, b = unit(10), unit(11)
    local recA = CreateAandDSystem(a, "B", "Z")
    local recB = CreateAandDSystem(b, "B", "Z")
    assert(recA.Resistance == recB.Resistance and recA.ResistanceTable == nil)
    -- Removing a nonexistent buff must keep the shared read-only table intact.
    recA:RemoveAttacktypeResistance("magic", "nonexistent")
    assert(recA.ResistanceTable == nil and recA.Resistance == recB.Resistance)
    recA:AddAttacktypeResistance("magic", 0.5, "tmp")
    assert(recA.Resistance ~= recB.Resistance)
    assert(math.abs(recA:GetAttacktypeResistance("magic") - (1 - 1.3 * 0.5)) < 1e-8)
    assert(math.abs(recB:GetAttacktypeResistance("magic") - (-0.3)) < 1e-8)
    recA:RemoveAttacktypeResistance("magic", "tmp")
    assert(recA.ResistanceTable.magic.tmp == nil)
    assert(math.abs(recA:GetAttacktypeResistance("magic") - (-0.3)) < 1e-8)
    -- Removing the base defense key on an untouched record must still work.
    recB:RemoveAttacktypeResistance("magic", "AM")
    assert(recB:GetAttacktypeResistance("magic") == 0)
    -- Unknown defenseType leaves _baseDefenseType nil and UpdateResistance safe when unmaterialized.
    local bare = AandDSystem:new()
    bare:Init("invalid")
    assert(bare._baseDefenseType == nil and bare.ResistanceTable == nil)
    bare:UpdateResistance("magic")
    assert(bare.ResistanceTable == nil and bare:GetAttacktypeResistance("magic") == 0)

    -- Populate dead entries and trigger the 256-spawn cleanup sweep.
    local stale = unit(1000)
    CreateAandDSystem(stale, "B", "Z")
    stale.removed = true
    local keeper = unit(1001)
    CreateAandDSystem(keeper, "B", "Z")
    for i = 1100, 1360 do
        local temp = unit(i)
        CreateAandDSystem(temp, "B", "Z")
    end
    assert(AandDSystemTable[1000] == nil, "stale entry survived cleanup sweep")
    assert(GetAandDSystem(keeper) ~= nil, "live entry removed by cleanup sweep")
end

local function hotPathBehavior()
    -- Magic physical attack applies 00c then 10c shield order.
    local mSrc, mDst = unit(2001), unit(2002)
    mDst.modifiers.modifier_jn_X5_00c_buff = true
    mDst.modifiers.modifier_jn_X5_10c_buff = true
    mDst.contexts.jn_X5_00c_absorb = 30
    mDst.contexts.jn_X5_10c_absorb = 25
    CreateAandDSystem(mSrc, "M", "W")
    CreateAandDSystem(mDst, "B", "W")
    local ev = {
        entindex_attacker_const = 2001, entindex_victim_const = 2002,
        damagetype_const = DAMAGE_TYPE_PHYSICAL, damage = 100
    }
    assert(combat:DamageFilter(ev))
    assert(mDst.contexts.jn_X5_00c_absorb == -70 and mDst.contexts.jn_X5_10c_absorb == -45)
    assert(not next(mDst.modifiers) and math.abs(ev.damage - 45 * 1.1) < 1e-6)

    -- Melee reflect priority: 10a (15%) overrides 00 (10%).
    local rSrc, rDst = unit(2003), unit(2004)
    function rSrc:IsRangedAttacker() return false end
    function rDst:GetOrigin() return 0 end
    function rSrc:GetOrigin() return 0 end
    rDst.modifiers.modifier_jn_G2_00_buff = true
    rDst.modifiers.modifier_jn_G2_10a_buff = true
    local prevPM = ParticleManager
    local prevVec = Vector
    ParticleManager = {
        CreateParticle = function() return 1 end,
        SetParticleControlEnt = function() end,
        SetParticleControl = function() end,
        ReleaseParticleIndex = function() end,
    }
    function Vector(...) return {...} end
    CreateAandDSystem(rSrc, "B", "W")
    CreateAandDSystem(rDst, "B", "W")
    local rev = {
        entindex_attacker_const = 2003, entindex_victim_const = 2004,
        damagetype_const = DAMAGE_TYPE_PHYSICAL, damage = 100
    }
    assert(combat:DamageFilter(rev))
    local reflectHit = table.remove(hits)
    assert(reflectHit and reflectHit.damagetype_const == DAMAGE_TYPE_MAGICAL and math.abs(reflectHit.damage - 12) < 1e-6)

    -- Lifesteal bucket stacking (total 15% + b1 32% + b2 15% = 62%).
    local healed = 0
    function rSrc:GetHealthPercent() return 50 end
    function rSrc:Heal(amount) healed = healed + amount end
    rSrc.modifiers.modifier_jn_king_50_buff = true
    rSrc.modifiers.modifier_jn_E5_10b_buff = true
    rSrc.modifiers.modifier_jn_G1_00_buff = true
    function rSrc:FindAllModifiers()
        return {
            { GetName = function() return "modifier_jn_king_50_buff" end },
            { GetName = function() return "modifier_jn_E5_10b_buff" end },
            { GetName = function() return "modifier_jn_G1_00_buff" end },
        }
    end
    local lDst = unit(2005)
    CreateAandDSystem(lDst, "B", "W")
    local lev = {
        entindex_attacker_const = 2003, entindex_victim_const = 2005,
        damagetype_const = DAMAGE_TYPE_PHYSICAL, damage = 100
    }
    assert(combat:DamageFilter(lev))
    assert(math.abs(healed - 49.6) < 1e-6, "unexpected lifesteal total: " .. tostring(healed))

    -- Overhead damage message zero-viewer fast path and toggle refresh.
    local sent, validChecks = 0, 0
    local prevPR = PlayerResource
    local prevPC = PlayerCalc
    local prevAll, prevPS = AllPlayers, PlayerS
    local prevSend = SendOverheadEventMessage
    local prevOwner = rSrc.GetPlayerOwnerID
    rSrc.GetPlayerOwnerID = function() return 0 end
    PlayerResource = {
        IsValidPlayer = function(_, pid) validChecks = validChecks + 1; return pid == 0 end,
        GetPlayer = function(_, pid) return { id = pid } end,
    }
    PlayerCalc = { GetPlayerIDByPosition = function(_, pos) return pos - 1 end }
    AllPlayers = { 1, 2 }
    PlayerS = {
        [1] = { show_damage_message = false },
        [2] = { show_damage_message = false },
    }
    SendOverheadEventMessage = function() sent = sent + 1 end
    combat:ResetCaches()
    assert(combat:DamageFilter({ entindex_attacker_const = 2003, entindex_victim_const = 2005, damagetype_const = DAMAGE_TYPE_PURE, damage = 10 }))
    assert(validChecks == 0 and sent == 0, "zero-viewer fast path still checked PlayerResource")
    PlayerS[1].show_damage_message = true
    combat:RefreshDamageMessageViewers()
    assert(combat:DamageFilter({ entindex_attacker_const = 2003, entindex_victim_const = 2005, damagetype_const = DAMAGE_TYPE_PURE, damage = 10 }))
    assert(sent == 1 and validChecks == 2)
    PlayerS[1].show_damage_message = false
    combat:RefreshDamageMessageViewers()
    validChecks = 0
    assert(combat:DamageFilter({ entindex_attacker_const = 2003, entindex_victim_const = 2005, damagetype_const = DAMAGE_TYPE_PURE, damage = 10 }))
    assert(sent == 1 and validChecks == 0)

    -- Innate lifesteal cache: per-record hit, ResetCaches invalidation, and Q3 missing ability not caching 0.
    combat:ResetCaches()
    local nameCalls = 0
    local plainAttacker, q3Attacker, plainVictim = unit(2006), unit(2007), unit(2008)
    function plainAttacker:GetUnitName() nameCalls = nameCalls + 1; return "npc_plain_cache_test" end
    CreateAandDSystem(plainAttacker, "B", "W")
    CreateAandDSystem(plainVictim, "B", "W")
    local pev = { entindex_attacker_const = 2006, entindex_victim_const = 2008, damagetype_const = DAMAGE_TYPE_PHYSICAL, damage = 100 }
    assert(combat:DamageFilter(pev))
    assert(combat:DamageFilter(pev))
    assert(nameCalls == 1, "expected weak-key cache hit to avoid repeat GetUnitName, got " .. tostring(nameCalls))
    combat:ResetCaches()
    assert(combat:DamageFilter(pev))
    assert(nameCalls == 2, "expected ResetCaches to invalidate weak-key cache, got " .. tostring(nameCalls))

    local q3Healed, q3Ability = 0, nil
    function q3Attacker:GetUnitName() return "npc_unit_Q3_10_BZ" end
    function q3Attacker:GetOrigin() return 0 end
    function q3Attacker:FindAbilityByName(abName) assert(abName == "jn_Q3_10"); return q3Ability end
    function q3Attacker:GetHealthPercent() return 50 end
    function q3Attacker:Heal(amount) q3Healed = q3Healed + amount end
    CreateAandDSystem(q3Attacker, "B", "W")
    local qev = { entindex_attacker_const = 2007, entindex_victim_const = 2008, damagetype_const = DAMAGE_TYPE_PHYSICAL, damage = 100 }
    assert(combat:DamageFilter(qev))
    assert(q3Healed == 0, "expected 0 lifesteal while jn_Q3_10 handle is missing")
    q3Ability = { GetSpecialValueFor = function(_, k) assert(k == "lifesteal"); return 18 end }
    qev.damage = 100
    assert(combat:DamageFilter(qev))
    assert(math.abs(q3Healed - 100 * 0.8 * 0.18) < 1e-6, "missing Q3 handle erroneously cached 0: " .. tostring(q3Healed))

    rSrc.GetPlayerOwnerID = prevOwner
    PlayerResource, PlayerCalc, AllPlayers, PlayerS = prevPR, prevPC, prevAll, prevPS
    SendOverheadEventMessage, ParticleManager, Vector = prevSend, prevPM, prevVec
    combat:ResetCaches()
end

local function particleThrottle()
    local prevGR = GameRules
    local prevPM = ParticleManager
    local prevVec = Vector
    local now = 10.0
    local counts = {}
    local LIFESTEAL_FX = "particles/generic_gameplay/generic_lifesteal.vpcf"
    local REFLECT_FX = "particles/units/heroes/hero_nyx_assassin/nyx_assassin_spiked_carapace_hit.vpcf"
    GameRules = { GetGameTime = function() return now end }
    ParticleManager = {
        CreateParticle = function(_, path)
            counts[path] = (counts[path] or 0) + 1
            return counts[path]
        end,
        SetParticleControlEnt = function() end,
        SetParticleControl = function() end,
        ReleaseParticleIndex = function() end,
    }
    function Vector(...) return {...} end
    combat:ResetCaches()

    -- Lifesteal FX throttle (0.25s per attacker), full-HP hit does not arm throttle, heal still applies.
    local function makeLifestealer(id)
        local u = unit(id)
        u.hpPct, u.healed = 100, 0
        function u:GetOrigin() return 0 end
        function u:GetHealthPercent() return self.hpPct end
        function u:Heal(amount) self.healed = self.healed + amount end
        function u:FindAllModifiers()
            return { { GetName = function() return "modifier_jn_king_50_buff" end } }
        end
        CreateAandDSystem(u, "B", "W")
        return u
    end
    local ls1, ls2, lsDst = makeLifestealer(3001), makeLifestealer(3002), unit(3003)
    CreateAandDSystem(lsDst, "B", "W")
    local function hit(src, dst)
        assert(combat:DamageFilter({
            entindex_attacker_const = src:entindex(), entindex_victim_const = dst:entindex(),
            damagetype_const = DAMAGE_TYPE_PHYSICAL, damage = 100,
        }))
    end

    hit(ls1, lsDst)
    assert((counts[LIFESTEAL_FX] or 0) == 0 and ls1.healed > 0, "full-HP hit should skip FX without skipping heal")
    now = 10.05
    ls1.hpPct = 50
    hit(ls1, lsDst)
    assert(counts[LIFESTEAL_FX] == 1, "first injured hit after full-HP hit should spawn FX")
    local healedAfterFirst = ls1.healed
    now = 10.15
    hit(ls1, lsDst)
    assert(counts[LIFESTEAL_FX] == 1 and ls1.healed > healedAfterFirst, "throttled hit skipped heal")
    ls2.hpPct = 50
    hit(ls2, lsDst)
    assert(counts[LIFESTEAL_FX] == 2, "throttle leaked across distinct attackers")
    now = 10.30
    hit(ls1, lsDst)
    assert(counts[LIFESTEAL_FX] == 3, "lifesteal FX did not resume at 0.25s")
    combat:ResetCaches()
    now = 10.35
    hit(ls1, lsDst)
    assert(counts[LIFESTEAL_FX] == 4, "ResetCaches did not clear lifesteal FX throttle")

    -- Reflect FX throttle (0.25s per victim), reflect SpellDamage still fires.
    local meleeSrc = unit(3004)
    function meleeSrc:IsRangedAttacker() return false end
    function meleeSrc:GetOrigin() return 0 end
    CreateAandDSystem(meleeSrc, "B", "W")
    local function makeReflector(id)
        local u = unit(id)
        function u:GetOrigin() return 0 end
        u.modifiers.modifier_jn_G2_00_buff = true
        CreateAandDSystem(u, "B", "W")
        return u
    end
    local rf1, rf2 = makeReflector(3005), makeReflector(3006)
    local function hitReflect(dst)
        hit(meleeSrc, dst)
        return table.remove(hits)
    end
    now = 20.0
    assert(hitReflect(rf1) ~= nil and counts[REFLECT_FX] == 1)
    now = 20.1
    assert(hitReflect(rf1) ~= nil and counts[REFLECT_FX] == 1, "throttled reflect FX suppressed damage")
    assert(hitReflect(rf2) ~= nil and counts[REFLECT_FX] == 2, "throttle leaked across distinct victims")
    now = 20.25
    assert(hitReflect(rf1) ~= nil and counts[REFLECT_FX] == 3, "reflect FX did not resume at 0.25s")
    combat:ResetCaches()
    now = 20.30
    assert(hitReflect(rf1) ~= nil and counts[REFLECT_FX] == 4, "ResetCaches did not clear reflect FX throttle")

    GameRules, ParticleManager, Vector = prevGR, prevPM, prevVec
    combat:ResetCaches()
end

local function engineBoundaryHotPath()
    local prevPR, prevPC, prevAll, prevPS = PlayerResource, PlayerCalc, AllPlayers, PlayerS
    local prevKingRight = king_right
    local prevIsValid = IsValidEntity
    local prevPM, prevVec = ParticleManager, Vector
    local ok, err = pcall(function()
    ParticleManager = {
        CreateParticle = function() return 1 end,
        SetParticleControlEnt = function() end,
        SetParticleControl = function() end,
        ReleaseParticleIndex = function() end,
    }
    function Vector(...) return {...} end
    combat:ResetCaches()

    -- 1. GetModifierCount + GetModifierNameByIndex path (0-based, never calls FindAllModifiers)
    local findModCalls = 0
    local src = unit(4001)
    local dst = unit(4002)
    local modNames = {
        "modifier_jn_king_50_buff",
        "modifier_jn_king_50_buff", -- duplicate must only count once
        "modifier_jn_Q3_20a",
        "modifier_jn_G1_10a_buff",
        "modifier_armament_24_buff",
    }
    local q3Ability = {
        IsNull = function() return false end,
        GetSpecialValueFor = function(_, k) assert(k == "lifesteal"); return 40 end,
    }
    local healed = 0
    function src:GetOrigin() return 0 end
    function src:GetHealthPercent() return 50 end
    function src:Heal(amount) healed = healed + amount end
    function src:GetPlayerOwnerID() return 0 end
    function src:GetModifierCount() return #modNames end
    function src:GetModifierNameByIndex(idx)
        assert(idx >= 0 and idx < #modNames, "modifier index out of bounds: " .. tostring(idx))
        return modNames[idx + 1]
    end
    function src:FindModifierByName(name)
        findModCalls = findModCalls + 1
        assert(name == "modifier_jn_Q3_20a")
        return { GetAbility = function() return q3Ability end }
    end
    function src:FindAllModifiers()
        error("must not call FindAllModifiers when GetModifierCount exists")
    end
    local hero = {
        HasItemInInventory = function(_, name) return name == "item_armament_24_level2" end,
    }
    PlayerCalc = { GetPlayerPositionByID = function(_, pid) return pid == 0 and 1 or nil end }
    PlayerS = { { Hero = hero, show_damage_message = false, MVP_DamageToKing = 0 } }
    AllPlayers = { 1 }
    CreateAandDSystem(src, "B", "W")
    CreateAandDSystem(dst, "B", "W")
    local ev = { entindex_attacker_const = 4001, entindex_victim_const = 4002, damagetype_const = DAMAGE_TYPE_PHYSICAL, damage = 100 }
    assert(combat:DamageFilter(ev))
    -- 100 * 0.8 (B vs W) = 80; total 15% + b1 40% + b2 max(30%, 20%) = 85% -> 68
    assert(math.abs(healed - 68) < 1e-6, "unexpected indexed lifesteal total: " .. tostring(healed))
    assert(findModCalls == 1, "expected 1 FindModifierByName call, got " .. tostring(findModCalls))

    -- 2nd hit hits _abilityLifestealCache (0 extra FindModifierByName calls)
    healed = 0
    ev.damage = 100
    assert(combat:DamageFilter(ev))
    assert(math.abs(healed - 68) < 1e-6 and findModCalls == 1, "expected cached Q3_20a special value")

    -- Without G1_10a, armament 24 level 2 contributes 20% to b2: 15% + 40% + 20% = 75% -> 60
    modNames = { "modifier_jn_king_50_buff", "modifier_jn_Q3_20a", "modifier_armament_24_buff" }
    healed = 0
    ev.damage = 100
    assert(combat:DamageFilter(ev))
    assert(math.abs(healed - 60) < 1e-6, "expected item_armament_24_level2 b2 value: " .. tostring(healed))

    -- ResetCaches invalidates _abilityLifestealCache
    combat:ResetCaches()
    ev.damage = 100
    assert(combat:DamageFilter(ev))
    assert(findModCalls == 2, "ResetCaches did not clear _abilityLifestealCache")

    -- 2. Lazy GetPlayerOwnerID, cached _isRanged, and zero duplicate IsValidEntity/entindex inside DamageFilter
    local s2, d2 = unit(4011), unit(4012)
    local ownerCalls, rangedCalls, entCalls, validCalls = 0, 0, 0, 0
    function s2:GetPlayerOwnerID() ownerCalls = ownerCalls + 1; return 0 end
    function s2:IsRangedAttacker() rangedCalls = rangedCalls + 1; return true end
    function s2:GetModifierCount() return 0 end
    function s2:GetModifierNameByIndex() error("unexpected modifier read") end
    CreateAandDSystem(s2, "B", "W")
    CreateAandDSystem(d2, "B", "W")
    function s2:entindex() entCalls = entCalls + 1; return 4011 end
    function d2:entindex() entCalls = entCalls + 1; return 4012 end
    IsValidEntity = function(e) validCalls = validCalls + 1; return prevIsValid(e) end
    PlayerS[1].show_damage_message = false
    combat:RefreshDamageMessageViewers()
    local ev2 = { entindex_attacker_const = 4011, entindex_victim_const = 4012, damagetype_const = DAMAGE_TYPE_PHYSICAL, damage = 100 }
    for _ = 1, 5 do
        ev2.damage = 100
        assert(combat:DamageFilter(ev2))
    end
    assert(ownerCalls == 0, "lazy GetPlayerOwnerID called unexpectedly: " .. tostring(ownerCalls))
    assert(rangedCalls == 1, "expected _isRanged cached after 1 call, got " .. tostring(rangedCalls))
    assert(entCalls == 0, "DamageFilter called entindex redundantly: " .. tostring(entCalls))
    assert(validCalls == 0, "DamageFilter called IsValidEntity redundantly: " .. tostring(validCalls))

    -- King hit triggers lazy GetPlayerOwnerID once and credits MVP_DamageToKing
    king_right = d2
    ev2.damage = 100
    assert(combat:DamageFilter(ev2))
    assert(ownerCalls == 1 and math.abs(PlayerS[1].MVP_DamageToKing - 80) < 1e-6)
    king_right = nil

    -- 3. Stale AandDSystemTable index safety in DamageFilter & CustomDamage
    local other = unit(4020)
    local recycledOld = unit(4021)
    local recycledNew = unit(4022)
    function recycledNew:entindex() return 4021 end
    function recycledNew:GetTeamNumber() return 3 end
    function other:GetTeamNumber() return 2 end
    entities[4021] = recycledNew
    CreateAandDSystem(other, "B", "W")
    CreateAandDSystem(recycledOld, "M", "C") -- occupies AandDSystemTable[4021] with Unit = recycledOld
    assert(GetAandDSystemByIndex(other, 4020) ~= nil)
    assert(GetAandDSystemByIndex(recycledNew, 4021) == nil)
    assert(GetAandDSystemUnchecked(other) ~= nil)
    assert(GetAandDSystemUnchecked(recycledNew) == nil)
    local prevDamage = 50
    local sev = { entindex_attacker_const = 4020, entindex_victim_const = 4021, damagetype_const = DAMAGE_TYPE_PHYSICAL, damage = prevDamage }
    assert(combat:DamageFilter(sev))
    assert(sev.damage == prevDamage, "stale AandDSystemTable entry leaked into DamageFilter")
    DamageManager:CustomDamage(other, recycledNew, "B", 100, false)
    check(DAMAGE_TYPE_PHYSICAL, 100)

    -- 4. CustomDamage checks IsValidEntity exactly twice (once for caster, once for target)
    local cSrc, cDst = unit(4031), unit(4032)
    CreateAandDSystem(cSrc, "P", "W")
    CreateAandDSystem(cDst, "B", "W")
    validCalls = 0
    DamageManager:CustomDamage(cSrc, cDst, "P", 100, false)
    assert(validCalls == 2, "expected 2 IsValidEntity calls in CustomDamage, got " .. tostring(validCalls))
    check(DAMAGE_TYPE_PURE, 130)
    end)

    -- Restore globals
    IsValidEntity = prevIsValid
    king_right = prevKingRight
    PlayerResource, PlayerCalc, AllPlayers, PlayerS = prevPR, prevPC, prevAll, prevPS
    ParticleManager, Vector = prevPM, prevVec
    combat:ResetCaches()
    if not ok then error(err, 0) end
end

local failures = {}
for _, run in ipairs({reload, reuse, matrix, fallback, shields, cowAndCleanup, hotPathBehavior, particleThrottle, engineBoundaryHotPath}) do
    local ok, err = pcall(run)
    if not ok then failures[#failures + 1] = err end
end
assert(#failures == 0, table.concat(failures, "\n"))
print("combat compatibility: reload, index reuse, 36 armor pairs, damage fallback, shields, cow cleanup, hot path, FX throttle and engine boundaries passed")
