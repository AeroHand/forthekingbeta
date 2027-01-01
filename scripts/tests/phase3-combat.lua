-- Lua 5.3+. From the repository root: lua scripts/tests/phase3-combat.lua
local root = "game/dota_addons/wangzhetest/scripts/vscripts/"
package.path = root .. "?.lua;" .. package.path

function class(base) return base end
function IsValidEntity(e) return e ~= nil and not e.removed end
local vecMt = {
    __add = function(a, b)
        return Vector((a.x or 0) + (b.x or 0), (a.y or 0) + (b.y or 0), (a.z or 0) + (b.z or 0))
    end,
}
function Vector(x, y, z) return setmetatable({ x = x or 0, y = y or 0, z = z or 0 }, vecMt) end
function DoUniqueString(s) return s end
function RandomInt(lo) return lo end

DAMAGE_TYPE_PHYSICAL, DAMAGE_TYPE_MAGICAL, DAMAGE_TYPE_PURE = 1, 2, 4
UF_SUCCESS, DOTA_UNIT_TARGET_TEAM_ENEMY, DOTA_UNIT_TARGET_FLAG_NOT_ATTACK_IMMUNE = 0, 2, 16384
DOTA_UNIT_TARGET_HERO, DOTA_UNIT_TARGET_BASIC, DOTA_UNIT_TARGET_BUILDING = 1, 18, 4
DOTA_TEAM_GOODGUYS, DOTA_TEAM_BADGUYS = 2, 3
DOTA_UNIT_ORDER_ATTACK_MOVE = 4
PATTACH_ABSORIGIN, PATTACH_ABSORIGIN_FOLLOW, PATTACH_CUSTOMORIGIN = 0, 1, 2
PATTACH_POINT_FOLLOW, PATTACH_WORLDORIGIN = 3, 4
OVERHEAD_ALERT_DAMAGE = 0

ParticleManager = {
    CreateParticle = function() return 1 end,
    SetParticleControl = function() end,
    SetParticleControlEnt = function() end,
    ReleaseParticleIndex = function() end,
}

require("systems/unit_abilities")
require("systems/armor_resistance")
local combat = require("systems/combat_system")
require("systems/damage")
local armaments = require("abilities/armaments")
local raceX = require("abilities/race_x")
local raceR = require("abilities/race_r")
local raceD = require("abilities/race_d")
local raceQ = require("abilities/race_q")
require("systems/unit_spawn")

local entities, entLookups, appliedHits = {}, 0, {}
function EntIndexToHScript(idx)
    entLookups = entLookups + 1
    return entities[idx]
end
function ApplyDamage(tbl)
    appliedHits[#appliedHits + 1] = tbl
end

local function makeUnit(idx, opts)
    opts = opts or {}
    local u = {
        idx = idx,
        name = opts.name or "test_unit",
        ranged = opts.ranged ~= false,
        team = opts.team or DOTA_TEAM_GOODGUYS,
        owner = opts.owner == nil and -1 or opts.owner,
        hp = opts.hp or 100,
        maxHp = opts.maxHp or 100,
        mana = opts.mana or 100,
        modifiers = {},
        contexts = {},
        abilities = {},
        healed = 0,
        modCalls = 0,
        ctxCalls = 0,
    }
    function u:entindex()
        assert(not self.removed, "entindex called on expired handle")
        return self.idx
    end
    function u:GetUnitName() return self.name end
    function u:GetTeamNumber() return self.team end
    function u:GetPlayerOwnerID() return self.owner end
    function u:IsRangedAttacker() return self.ranged end
    function u:IsAlive() return not self.dead and not self.removed end
    function u:GetOrigin() return Vector(0, 0, 0) end
    function u:GetAbsOrigin() return Vector(0, 0, 0) end
    function u:GetHealthPercent() return self.hp end
    function u:GetMaxHealth() return self.maxHp end
    function u:GetMana() return self.mana end
    function u:Heal(amount) self.healed = self.healed + amount end
    function u:EmitSound() end
    function u:HasModifier(name)
        self.modCalls = self.modCalls + 1
        return self.modifiers[name] == true
    end
    function u:RemoveModifierByName(name)
        self.modifiers[name] = nil
    end
    function u:GetContext(key)
        self.ctxCalls = self.ctxCalls + 1
        return self.contexts[key]
    end
    function u:SetContextNum(key, val)
        self.contexts[key] = val
    end
    function u:FindModifierByName(name)
        return self.modifiers[name] and self.modObjects and self.modObjects[name] or nil
    end
    function u:FindAbilityByName(name)
        return self.abilities[name]
    end
    function u:AddAbility(name)
        local ab = {
            name = name,
            level = 0,
            IsNull = function() return false end,
            GetAbilityName = function() return name end,
            SetLevel = function(self, lvl) self.level = lvl end,
            GetSpecialValueFor = function(self, k)
                if self.specials then return self.specials[k] end
                return nil
            end,
            ApplyDataDrivenModifier = function(_, _, target, modName)
                target.modifiers[modName] = true
            end,
        }
        self.abilities[name] = ab
        return ab
    end
    function u:HasAbility(name)
        return self.abilities[name] ~= nil
    end
    function u:GetAbilityCount()
        return self._abilityList and #self._abilityList or 0
    end
    function u:GetAbilityByIndex(i)
        return self._abilityList and self._abilityList[i + 1] or nil
    end
    function u:GetModifierCount()
        error("tracked DamageFilter must not call GetModifierCount")
    end
    function u:GetModifierNameByIndex()
        error("tracked DamageFilter must not call GetModifierNameByIndex")
    end
    function u:FindAllModifiers()
        error("tracked DamageFilter must not call FindAllModifiers")
    end
    entities[idx] = u
    return u
end

local function resetEnv()
    entities = {}
    entLookups = 0
    appliedHits = {}
    AandDSystemTable = {}
    king_left = nil
    king_right = nil
    PlayerS = {}
    AllPlayers = {}
    PlayerCalc = {
        GetPlayerPositionByID = function(_, pid) return pid >= 0 and (pid + 1) or nil end,
        GetPlayerIDByPosition = function(_, pos) return pos - 1 end,
    }
    PlayerResource = {
        IsValidPlayer = function(_, pid) return pid == 0 end,
        GetPlayer = function(_, pid) return { id = pid } end,
        GetTeam = function(_, pid) return pid == 0 and DOTA_TEAM_GOODGUYS or DOTA_TEAM_BADGUYS end,
    }
    combat:ResetCaches()
    combat:ArmMatchTracking()
end

-- 1. Non-physical DamageFilter zero-C++ fast exit, king crediting, recycled index rejection, expired king, viewers > 0.
local function testNonPhysicalFastExit()
    resetEnv()
    PlayerS[1] = { show_damage_message = false, MVP_DamageToKing = 0 }
    AllPlayers = { 1 }
    combat:RefreshDamageMessageViewers()

    local src = makeUnit(10, { owner = 0 })
    local dst = makeUnit(11)
    local king = makeUnit(12)
    king_right = king

    entLookups = 0
    assert(combat:DamageFilter({ entindex_attacker_const = 10, entindex_victim_const = 11, damagetype_const = DAMAGE_TYPE_MAGICAL, damage = 50 }))
    assert(combat:DamageFilter({ entindex_attacker_const = 10, entindex_victim_const = 11, damagetype_const = DAMAGE_TYPE_PURE, damage = 50 }))
    assert(entLookups == 0, "expected 0 EntIndexToHScript calls for non-physical non-king hits, got " .. entLookups)

    -- Real king hit credits MVP_DamageToKing
    assert(combat:DamageFilter({ entindex_attacker_const = 10, entindex_victim_const = 12, damagetype_const = DAMAGE_TYPE_MAGICAL, damage = 75 }))
    assert(entLookups == 2 and PlayerS[1].MVP_DamageToKing == 75)

    -- Recycled king entindex must NOT credit MVP_DamageToKing
    local impostor = makeUnit(12)
    assert(impostor ~= king)
    assert(combat:DamageFilter({ entindex_attacker_const = 10, entindex_victim_const = 12, damagetype_const = DAMAGE_TYPE_MAGICAL, damage = 40 }))
    assert(PlayerS[1].MVP_DamageToKing == 75, "recycled king index falsely credited MVP_DamageToKing")

    -- Expired king handle must not call entindex or error
    local deadKing = makeUnit(13)
    deadKing.removed = true
    king_right = deadKing
    entLookups = 0
    assert(combat:DamageFilter({ entindex_attacker_const = 10, entindex_victim_const = 13, damagetype_const = DAMAGE_TYPE_PURE, damage = 30 }))
    assert(entLookups == 0, "expired king handle still triggered EntIndexToHScript")

    -- Previously cached king expiring after caching must not error or falsely credit recycled index
    local liveKing = makeUnit(14)
    king_right = liveKing
    assert(combat:DamageFilter({ entindex_attacker_const = 10, entindex_victim_const = 14, damagetype_const = DAMAGE_TYPE_MAGICAL, damage = 15 }))
    assert(PlayerS[1].MVP_DamageToKing == 90)
    liveKing.removed = true
    local recycled = makeUnit(14)
    assert(recycled ~= liveKing)
    assert(combat:DamageFilter({ entindex_attacker_const = 10, entindex_victim_const = 14, damagetype_const = DAMAGE_TYPE_MAGICAL, damage = 20 }))
    assert(PlayerS[1].MVP_DamageToKing == 90, "recycled index after cached king expired credited MVP_DamageToKing")

    -- King mock without entindex falls back conservatively
    local weirdKing = { }
    king_right = weirdKing
    entLookups = 0
    assert(combat:DamageFilter({ entindex_attacker_const = 10, entindex_victim_const = 11, damagetype_const = DAMAGE_TYPE_PURE, damage = 10 }))
    assert(entLookups == 2)

    -- viewerCount > 0 disables zero-C++ exit and sends overhead message
    king_right = nil
    local sent = 0
    local prevSend = SendOverheadEventMessage
    SendOverheadEventMessage = function() sent = sent + 1 end
    PlayerS[1].show_damage_message = true
    combat:RefreshDamageMessageViewers()
    entLookups = 0
    assert(combat:DamageFilter({ entindex_attacker_const = 10, entindex_victim_const = 11, damagetype_const = DAMAGE_TYPE_PURE, damage = 25 }))
    SendOverheadEventMessage = prevSend
    assert(entLookups == 2 and sent == 1)
end

-- 2. Tracked-mode active-source dispatch, inheritance, short-circuit, innate fallback, and hot-reload rescan.
local function testTrackedDispatch()
    resetEnv()
    local prevAddDefault = UnitManager.AddDefaultAbility
    UnitManager.AddDefaultAbility = function() end
    local ok, err = pcall(function()
        -- Ranged attacker with no active auras: 0 modifier calls on both units.
        local rSrc = makeUnit(20, { ranged = true })
        local rDst = makeUnit(21, { ranged = false })
        CreateAandDSystem(rSrc, "B", "W")
        CreateAandDSystem(rDst, "B", "W")
        assert(combat:DamageFilter({ entindex_attacker_const = 20, entindex_victim_const = 21, damagetype_const = DAMAGE_TYPE_PHYSICAL, damage = 100 }))
        assert(rSrc.modCalls == 0 and rDst.modCalls == 0, "expected 0 modCalls with no active sources")

        -- Melee attacker with only G1_10a + G2_10a active: queries only those 2 modifiers.
        local mSrc = makeUnit(22, { ranged = false })
        local mDst = makeUnit(23, { ranged = false })
        CreateAandDSystem(mSrc, "B", "W")
        CreateAandDSystem(mDst, "B", "W")
        AbilityManager:AddAndSet(mSrc, "jn_G1_10a")
        AbilityManager:AddAndSet(mDst, "jn_G2_10a")
        mSrc.modifiers.modifier_jn_G1_10a_buff = true
        mDst.modifiers.modifier_jn_G2_10a_buff = true
        assert(combat:DamageFilter({ entindex_attacker_const = 22, entindex_victim_const = 23, damagetype_const = DAMAGE_TYPE_PHYSICAL, damage = 100 }))
        -- 100 * 0.8 (B vs W) = 80; G1_10a = 30% -> 24 heal; G2_10a = 15% -> 12 reflect.
        assert(mSrc.modCalls == 1 and mDst.modCalls == 1)
        assert(math.abs(mSrc.healed - 24) < 1e-6)
        assert(#appliedHits == 1 and math.abs(appliedHits[1].damage - 12) < 1e-6)

        -- Ranged attacker ignores melee-only G1_10a / G1_00
        rSrc.modifiers.modifier_jn_G1_10a_buff = true
        rSrc.modCalls, rDst.modCalls = 0, 0
        assert(combat:DamageFilter({ entindex_attacker_const = 20, entindex_victim_const = 21, damagetype_const = DAMAGE_TYPE_PHYSICAL, damage = 100 }))
        assert(rSrc.modCalls == 0 and rSrc.healed == 0, "ranged attacker checked melee-only G1 aura")

        -- Armament 24 short-circuited when G1_10a (0.30) is already active.
        local invChecks = 0
        local hero = {
            HasItemInInventory = function(_, name)
                invChecks = invChecks + 1
                return name == "item_armament_24_level2"
            end,
        }
        PlayerS[1] = { Hero = hero, show_damage_message = false, MVP_DamageToKing = 0 }
        local auraAb = { ApplyDataDrivenModifier = function() end }
        local aSrc = makeUnit(24, { owner = 0, ranged = false })
        CreateAandDSystem(aSrc, "B", "W")
        armaments.item_armament_24({ Mode = 1, caster = aSrc, target = aSrc, ability = auraAb })
        aSrc.modifiers.modifier_jn_G1_10a_buff = true
        aSrc.modifiers.modifier_armament_24_buff = true
        assert(combat:DamageFilter({ entindex_attacker_const = 24, entindex_victim_const = 23, damagetype_const = DAMAGE_TYPE_PHYSICAL, damage = 100 }))
        assert(invChecks == 0 and math.abs(aSrc.healed - 24) < 1e-6, "G1_10a did not short-circuit armament_24 check")

        -- G1_00 (0.15) allows armament_24_level2 (0.20) to win.
        aSrc.modifiers.modifier_jn_G1_10a_buff = nil
        aSrc.modifiers.modifier_jn_G1_00_buff = true
        aSrc.healed = 0
        AbilityManager:AddAndSet(aSrc, "jn_G1_00")
        assert(combat:DamageFilter({ entindex_attacker_const = 24, entindex_victim_const = 23, damagetype_const = DAMAGE_TYPE_PHYSICAL, damage = 100 }))
        assert(invChecks > 0 and math.abs(aSrc.healed - 16) < 1e-6, "armament_24_level2 did not override G1_00")

        -- Inheritance via AbilityManager:AddAndSet: jn_Q3_20a, jn_E5_10b, jn_king_50
        resetEnv()
        local inh = makeUnit(25, { name = "npc_unit_E2_11_BS", ranged = false })
        local dst = makeUnit(26, { ranged = false })
        CreateAandDSystem(inh, "B", "W")
        CreateAandDSystem(dst, "B", "W")
        local q3Ab = AbilityManager:AddAndSet(inh, "jn_Q3_20a")
        q3Ab.specials = { lifesteal = 40 }
        inh.modObjects = { modifier_jn_Q3_20a = { GetAbility = function() return q3Ab end } }
        inh.modifiers.modifier_jn_Q3_20a = true
        AbilityManager:AddAndSet(inh, "jn_king_50")
        inh.modifiers.modifier_jn_king_50_buff = true
        AbilityManager:AddAndSet(inh, "jn_E5_10b")
        inh.modifiers.modifier_jn_E5_10b_buff = true -- 0.32 < 0.40, must not override
        assert(combat:DamageFilter({ entindex_attacker_const = 25, entindex_victim_const = 26, damagetype_const = DAMAGE_TYPE_PHYSICAL, damage = 100 }))
        -- 80 * (0.15 + 0.40) = 44
        assert(math.abs(inh.healed - 44) < 1e-6, "expected 44 heal from inherited king_50 + Q3_20a, got " .. inh.healed)
        -- Plain unit without jn_king_50 never checks modifier_jn_king_50_buff
        local plain = makeUnit(27, { ranged = true })
        CreateAandDSystem(plain, "B", "W")
        assert(combat:DamageFilter({ entindex_attacker_const = 27, entindex_victim_const = 26, damagetype_const = DAMAGE_TYPE_PHYSICAL, damage = 100 }))
        assert(plain.modCalls == 0)

        -- Q3_10 and Q3_20a innate fallback when passive modifier is absent
        resetEnv()
        local q3 = makeUnit(28, { name = "npc_unit_Q3_10_BZ", ranged = false })
        local qDst = makeUnit(29, { ranged = false })
        CreateAandDSystem(q3, "B", "W")
        CreateAandDSystem(qDst, "B", "W")
        local q10Ab = AbilityManager:AddAndSet(q3, "jn_Q3_10")
        q10Ab.specials = { lifesteal = 18 }
        assert(combat:DamageFilter({ entindex_attacker_const = 28, entindex_victim_const = 29, damagetype_const = DAMAGE_TYPE_PHYSICAL, damage = 100 }))
        assert(math.abs(q3.healed - 14.4) < 1e-6, "Q3_10 innate fallback failed: " .. q3.healed)

        local q20 = makeUnit(280, { name = "npc_unit_Q3_20_BZ", ranged = false })
        CreateAandDSystem(q20, "B", "W")
        local q20InnateAb = AbilityManager:AddAndSet(q20, "jn_Q3_20a")
        q20InnateAb.specials = { lifesteal = 40 }
        assert(combat:DamageFilter({ entindex_attacker_const = 280, entindex_victim_const = 29, damagetype_const = DAMAGE_TYPE_PHYSICAL, damage = 100 }))
        assert(math.abs(q20.healed - 32) < 1e-6, "Q3_20a innate fallback failed: " .. q20.healed)

        -- Direct AddAndSet activation of jn_G1_00, jn_general_3, and jn_G2_00
        resetEnv()
        local gSrc = makeUnit(281, { ranged = false })
        local gDst = makeUnit(282, { ranged = false })
        CreateAandDSystem(gSrc, "B", "W")
        CreateAandDSystem(gDst, "B", "W")
        AbilityManager:AddAndSet(gSrc, "jn_G1_00")
        AbilityManager:AddAndSet(gDst, "jn_G2_00")
        gSrc.modifiers.modifier_jn_G1_00_buff = true
        gDst.modifiers.modifier_jn_G2_00_buff = true
        assert(combat:DamageFilter({ entindex_attacker_const = 281, entindex_victim_const = 282, damagetype_const = DAMAGE_TYPE_PHYSICAL, damage = 100 }))
        assert(math.abs(gSrc.healed - 12) < 1e-6 and #appliedHits == 1 and math.abs(appliedHits[1].damage - 8) < 1e-6)
        AbilityManager:AddAndSet(gSrc, "jn_general_3")
        gSrc.modifiers.modifier_jn_G1_00_buff = nil
        gSrc.modifiers.modifier_jn_general_3_buff = true
        gSrc.healed = 0
        assert(combat:DamageFilter({ entindex_attacker_const = 281, entindex_victim_const = 282, damagetype_const = DAMAGE_TYPE_PHYSICAL, damage = 100 }))
        assert(math.abs(gSrc.healed - 12) < 1e-6, "jn_general_3 lifesteal failed: " .. gSrc.healed)

        -- Hot-reload rescan: ArmMatchTracking recovers self abilities, lingering aura buffs, hero armament_24, and hero X5 shields.
        resetEnv()
        local k = makeUnit(30, { ranged = false })
        CreateAandDSystem(k, "B", "W")
        local kAb = k:AddAbility("jn_king_50")
        k._abilityList = { kAb }
        k.modifiers.modifier_jn_king_50_buff = true
        k.modifiers.modifier_jn_G2_00_buff = true
        k.modifiers.modifier_jn_X5_10c_buff = true
        k.contexts.jn_X5_10c_absorb = 120
        king_left = k
        local linger = makeUnit(31, { ranged = false })
        CreateAandDSystem(linger, "B", "W")
        linger.modifiers.modifier_jn_hire_10b_buff = true
        linger.modifiers.modifier_armament_24_buff = true
        local hero24 = makeUnit(32, { ranged = false }) -- outside AandDSystemTable
        hero24.HasItemInInventory = function(_, n) return n == "item_armament_24_level3" end
        hero24.modifiers.modifier_jn_X5_10c_buff = true
        hero24.contexts.jn_X5_10c_absorb = 90
        PlayerS[1] = { Hero = hero24, show_damage_message = false, MVP_DamageToKing = 0 }
        combat:ResetCaches()
        assert(not combat:IsMatchTracking())
        combat:ArmMatchTracking()
        assert(combat:IsMatchTracking())
        assert(k._hasKing50 and k._x5Shield10 == 120 and hero24._x5Shield10 == 90)
        appliedHits = {}
        DamageManager:SpellDamage(linger, k, 50)
        assert(#appliedHits == 0 and k._x5Shield10 == 70 and k.contexts.jn_X5_10c_absorb == 70)
        DamageManager:SpellDamage(linger, hero24, 40)
        assert(#appliedHits == 0 and hero24._x5Shield10 == 50 and hero24.contexts.jn_X5_10c_absorb == 50)
        linger.owner = 0
        assert(combat:DamageFilter({ entindex_attacker_const = 31, entindex_victim_const = 30, damagetype_const = DAMAGE_TYPE_PHYSICAL, damage = 100 }))
        -- B vs W = 80; hire_10b (0.20) + armament_24_level3 (0.30) = 0.50 -> 40 heal; G2_00 reflect = 8.
        assert(math.abs(linger.healed - 40) < 1e-6, "hot-reload rescan missed hire/arm24: " .. linger.healed)
        assert(#appliedHits == 1 and math.abs(appliedHits[1].damage - 8) < 1e-6)
    end)
    UnitManager.AddDefaultAbility = prevAddDefault
    if not ok then error(err, 0) end
end

-- 3. Unified X5 shield fast path, purge safety, and zero/negative SpellDamage early exit.
local function testUnifiedX5Shields()
    resetEnv()
    local caster = makeUnit(40)
    local plain = makeUnit(41)
    local shielded = makeUnit(42)

    -- Zero/negative SpellDamage early exit (0 IsValidEntity / HasModifier calls)
    local prevValid = IsValidEntity
    local validCalls = 0
    IsValidEntity = function(e) validCalls = validCalls + 1; return prevValid(e) end
    local okZero, errZero = pcall(function()
        DamageManager:SpellDamage(caster, plain, 0)
        DamageManager:SpellDamage(caster, plain, -10)
    end)
    IsValidEntity = prevValid
    if not okZero then error(errZero, 0) end
    assert(validCalls == 0 and plain.modCalls == 0 and #appliedHits == 0)

    -- DamageManager must not gain new keys (verify-gameplay.lua parity)
    local dmKeys = {}
    for k in pairs(DamageManager) do dmKeys[k] = true end
    assert(dmKeys.SpellDamage and dmKeys.CustomDamage)
    for k in pairs(dmKeys) do
        assert(k == "SpellDamage" or k == "CustomDamage", "unexpected DamageManager key: " .. tostring(k))
    end

    -- No X5 active -> 0 HasModifier calls
    DamageManager:SpellDamage(caster, plain, 50)
    assert(plain.modCalls == 0 and #appliedHits == 1 and appliedHits[1].damage == 50)

    -- Activate X5_10c via raceX.jn_X5_10c
    local specialReads = 0
    local x5Ab = {
        GetSpecialValueFor = function(_, k)
            assert(k == "absorb")
            specialReads = specialReads + 1
            return 100
        end,
        ApplyDataDrivenModifier = function(_, _, target, modName)
            target.modifiers[modName] = true
        end,
    }
    raceX.jn_X5_10c({ caster = caster, ability = x5Ab, target = shielded, ModifierName = "modifier_jn_X5_10c_buff" })
    raceX.jn_X5_10c({ caster = caster, ability = x5Ab, target = shielded, ModifierName = "modifier_jn_X5_10c_buff" })
    assert(specialReads == 1, "expected X5_10c absorb cached after first read")

    -- Unshielded unit still takes 0 HasModifier calls
    plain.modCalls = 0
    appliedHits = {}
    DamageManager:SpellDamage(caster, plain, 30)
    assert(plain.modCalls == 0 and #appliedHits == 1 and appliedHits[1].damage == 30)

    -- Shielded unit absorbs with 0 GetContext calls and keeps SetContextNum synced
    shielded.ctxCalls, shielded.modCalls = 0, 0
    appliedHits = {}
    DamageManager:SpellDamage(caster, shielded, 60)
    assert(shielded.ctxCalls == 0 and shielded.modCalls == 1)
    assert(shielded._x5Shield10 == 40 and shielded.contexts.jn_X5_10c_absorb == 40 and #appliedHits == 0)

    -- Breaking hit removes modifier and deals overflow; next hit makes 0 HasModifier calls
    DamageManager:SpellDamage(caster, shielded, 75)
    assert(#appliedHits == 1 and appliedHits[1].damage == 35)
    assert(not shielded.modifiers.modifier_jn_X5_10c_buff and shielded._x5Shield10 == -35 and shielded.contexts.jn_X5_10c_absorb == -35)
    shielded.modCalls = 0
    appliedHits = {}
    DamageManager:SpellDamage(caster, shielded, 20)
    assert(shielded.modCalls == 0 and #appliedHits == 1 and appliedHits[1].damage == 20)

    -- Purge safety: external removal clears _x5Shield10 on next hit, then skips HasModifier
    raceX.jn_X5_10c({ caster = caster, ability = x5Ab, target = shielded, ModifierName = "modifier_jn_X5_10c_buff" })
    shielded.modifiers.modifier_jn_X5_10c_buff = nil
    shielded.modCalls = 0
    appliedHits = {}
    DamageManager:SpellDamage(caster, shielded, 40)
    assert(shielded.modCalls == 1 and shielded._x5Shield10 == 0 and #appliedHits == 1 and appliedHits[1].damage == 40)
    shielded.modCalls = 0
    DamageManager:SpellDamage(caster, shielded, 40)
    assert(shielded.modCalls == 0)

    -- Combined tracked X5_00c -> X5_10c absorption order
    local dual = makeUnit(43)
    local x500Ab = {
        GetSpecialValueFor = function() return 30 end,
        ApplyDataDrivenModifier = function(_, _, target, modName) target.modifiers[modName] = true end,
    }
    local x510Ab = {
        GetSpecialValueFor = function() return 25 end,
        ApplyDataDrivenModifier = function(_, _, target, modName) target.modifiers[modName] = true end,
    }
    raceX.jn_X5_00c({ caster = caster, ability = x500Ab, target = dual, ModifierName = "modifier_jn_X5_00c_buff" })
    raceX.jn_X5_10c({ caster = caster, ability = x510Ab, target = dual, ModifierName = "modifier_jn_X5_10c_buff" })
    appliedHits = {}
    DamageManager:SpellDamage(caster, dual, 20)
    assert(#appliedHits == 0 and dual._x5Shield00 == 10 and dual._x5Shield10 == 25)
    DamageManager:SpellDamage(caster, dual, 50)
    assert(dual._x5Shield00 == -40 and dual._x5Shield10 == -15)
    assert(not dual.modifiers.modifier_jn_X5_00c_buff and not dual.modifiers.modifier_jn_X5_10c_buff)
    assert(#appliedHits == 1 and appliedHits[1].damage == 15)
end

-- 4. Hot combat callback caching (R3_10, R3_00, D1_00, Q1_21a) and CreateUnitByBuilding G3/Q7 guard.
local function testCallbackCaches()
    resetEnv()
    local prevFind = FindUnitsInRadius
    local prevCustom = DamageManager.CustomDamage
    local prevSpell = DamageManager.SpellDamage
    local prevCreate = CreateUnitByName
    local ok, err = pcall(function()
        -- jn_R3_10 caches damage %
        local r3Reads, r3Dmg = 0, 0
        local r3Ab = {
            GetSpecialValueFor = function(_, k)
                assert(k == "damage")
                r3Reads = r3Reads + 1
                return 2
            end,
        }
        local src, dst = makeUnit(50), makeUnit(51, { maxHp = 200 })
        DamageManager.SpellDamage = function(_, _, _, amt) r3Dmg = r3Dmg + amt end
        raceR.jn_R3_10({ caster = src, ability = r3Ab, target = dst })
        raceR.jn_R3_10({ caster = src, ability = r3Ab, target = dst })
        assert(r3Reads == 1 and math.abs(r3Dmg - 4) < 1e-6)

        -- jn_R3_00 caches radius1/radius2/damagepercent1/damagepercent2 and caster._splashAttackType
        local spReads, spNames = 0, 0
        local spSrc = {
            GetTeamNumber = function() return 2 end,
            GetUnitName = function() spNames = spNames + 1; return "npc_unit_R3_00_LW" end,
        }
        local spAb = {
            GetSpecialValueFor = function(_, k)
                spReads = spReads + 1
                if k == "radius1" then return 100 end
                if k == "radius2" then return 250 end
                if k == "damagepercent1" then return 50 end
                return 25
            end,
        }
        local tMain, tIn, tOut = makeUnit(52), makeUnit(53), makeUnit(54)
        FindUnitsInRadius = function(_, _, _, r) return r == 100 and { tMain, tIn } or { tMain, tIn, tOut } end
        DamageManager.CustomDamage = function() end
        raceR.jn_R3_00({ caster = spSrc, target = tMain, ability = spAb, Damage = 100 })
        assert(spReads == 4 and spNames == 1)
        raceR.jn_R3_00({ caster = spSrc, target = tMain, ability = spAb, Damage = 100 })
        assert(spReads == 4 and spNames == 1, "splashDamage re-read cached values")

        -- jn_D1_00 caches radius/damage/pct/attackType and d1_10b values (does not cache nil d1_10b)
        local d1Reads, d1Names, d1bReads = 0, 0, 0
        local d1bAb = {
            GetSpecialValueFor = function(_, k)
                d1bReads = d1bReads + 1
                return k == "damage" and 15 or 7
            end,
        }
        local d1Src = makeUnit(55, { name = "npc_unit_D1_10_MW" })
        function d1Src:GetUnitName() d1Names = d1Names + 1; return self.name end
        function d1Src:GiveMana() end
        local d1Ab = {
            GetSpecialValueFor = function(_, k)
                d1Reads = d1Reads + 1
                if k == "radius" then return 200 end
                if k == "damage" then return 20 end
                return 50
            end,
        }
        local dMain, dSummon = makeUnit(56), makeUnit(57)
        dSummon._labels = { SummonUnit = true }
        local prevHasLabel = HasLabel
        HasLabel = function(u, lbl) return u._labels and u._labels[lbl] == true end
        local okLabel, errLabel = pcall(function()
            FindUnitsInRadius = function() return { dMain, dSummon } end
            raceD.jn_D1_00({ Mode = 2, caster = d1Src, target = dMain, ability = d1Ab, Damage = 100 })
            assert(d1Reads == 3 and d1Names == 1 and d1bReads == 0)
            d1Src.abilities.jn_D1_10b = d1bAb -- inherited later
            raceD.jn_D1_00({ Mode = 2, caster = d1Src, target = dMain, ability = d1Ab, Damage = 100 })
            assert(d1Reads == 3 and d1Names == 1 and d1bReads == 2, "nil d1_10b should not be cached")
            raceD.jn_D1_00({ Mode = 2, caster = d1Src, target = dMain, ability = d1Ab, Damage = 100 })
            assert(d1bReads == 2, "d1_10b values should be cached")
        end)
        HasLabel = prevHasLabel
        if not okLabel then error(errLabel, 0) end

        -- jn_Q1_21a: 0 RandomInt/special reads on cooldown; PRNG draw preserved when ready & HP > 35% with 0 radius/damage reads.
        local prevRandomInt = RandomInt
        local rngCalls, qReads, qReady = 0, 0, false
        RandomInt = function(lo) rngCalls = rngCalls + 1; return lo end
        local okQ, errQ = pcall(function()
            local qAb = {
                IsCooldownReady = function() return qReady end,
                GetManaCost = function() return 10 end,
                GetCooldown = function() return 5 end,
                StartCooldown = function() end,
                GetSpecialValueFor = function(_, k)
                    qReads = qReads + 1
                    if k == "chance" then return 100 end
                    if k == "radius" then return 200 end
                    return 50
                end,
            }
            local qSrc = makeUnit(58, { hp = 80, mana = 50 })
            FindUnitsInRadius = function() return { tMain } end
            raceQ.jn_Q1_21a({ caster = qSrc, ability = qAb })
            assert(rngCalls == 0 and qReads == 0, "jn_Q1_21a rolled or read specials on cooldown")
            qReady = true
            raceQ.jn_Q1_21a({ caster = qSrc, ability = qAb })
            assert(rngCalls == 1 and qReads == 1, "jn_Q1_21a must preserve PRNG draw when ready and read only chance above 35% HP")
            qSrc.hp = 20
            raceQ.jn_Q1_21a({ caster = qSrc, ability = qAb })
            assert(rngCalls == 2 and qReads == 3)
            raceQ.jn_Q1_21a({ caster = qSrc, ability = qAb })
            assert(rngCalls == 3 and qReads == 3)
        end)
        RandomInt = prevRandomInt
        if not okQ then error(errQ, 0) end

        -- CreateUnitByBuilding skips HasAbility("jn_G3_00b") / ("jn_Q7_21") for other units, and still spawns extras for G3/Q7.
        local hasAbCalls, spawnedCount = 0, 0
        local plainHero = { HasItemInInventory = function() return false end }
        PlayerS[1] = { Hero = plainHero }
        local prevAddDefault = UnitManager.AddDefaultAbility
        UnitManager.AddDefaultAbility = function() end
        CreateUnitByName = function(name)
            spawnedCount = spawnedCount + 1
            local u = makeUnit(60 + spawnedCount, { name = name, owner = 0 })
            function u:SetOwner() end
            function u:AddNewModifier() end
            function u:SetContextThink() end
            function u:HasAbility(abName)
                hasAbCalls = hasAbCalls + 1
                return (name == "npc_unit_G3_00_MB" and abName == "jn_G3_00b")
                    or (name == "npc_unit_Q7_21_BS" and abName == "jn_Q7_21")
            end
            return u
        end
        local bldg = makeUnit(59, { name = "npc_unit_Q1_10_BZ", owner = 0 })
        assert(UnitManager:CreateUnitByBuilding(bldg) ~= nil)
        assert(hasAbCalls == 0 and spawnedCount == 1, "expected 0 G3/Q7 HasAbility checks for Q1_10, got " .. hasAbCalls)
        spawnedCount = 0
        assert(UnitManager:CreateUnitByBuilding(makeUnit(60, { name = "npc_unit_G3_00_MB", owner = 0 })) ~= nil)
        assert(spawnedCount == 2, "expected 2 spawns for G3_00_MB, got " .. spawnedCount)
        spawnedCount = 0
        assert(UnitManager:CreateUnitByBuilding(makeUnit(61, { name = "npc_unit_Q7_21_BS", owner = 0 })) ~= nil)
        assert(spawnedCount == 4, "expected 4 spawns for Q7_21_BS, got " .. spawnedCount)
        UnitManager.AddDefaultAbility = prevAddDefault
    end)
    FindUnitsInRadius = prevFind
    DamageManager.CustomDamage = prevCustom
    DamageManager.SpellDamage = prevSpell
    CreateUnitByName = prevCreate
    if not ok then error(err, 0) end
end

local failures = {}
for _, fn in ipairs({ testNonPhysicalFastExit, testTrackedDispatch, testUnifiedX5Shields, testCallbackCaches }) do
    local ok, err = pcall(fn)
    if not ok then failures[#failures + 1] = err end
end
assert(#failures == 0, table.concat(failures, "\n"))
print("PASS phase3 combat: fast exit, tracked dispatch, inheritance, hot-reload rescan, unified X5 shields and callback caches")
