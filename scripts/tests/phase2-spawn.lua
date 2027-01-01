-- Lua 5.3+. Run from the repository root: lua scripts/tests/phase2-spawn.lua
local root = "game/dota_addons/wangzhetest/scripts/vscripts/"
package.path = root .. "?.lua;" .. package.path

function class(t) return t or {} end
function IsValidEntity(e) return e ~= nil and not e.removed end
function Vector(x, y, z) return { x = x, y = y, z = z } end

local serverSide = true
IsServer = function() return serverSide end
DOTA_TEAM_GOODGUYS = 2
DOTA_TEAM_BADGUYS = 3
DOTA_TEAM_NEUTRALS = 4
OVERHEAD_ALERT_MISS = 9
MODIFIER_EVENT_ON_ATTACK_FAIL = 202

require("modifiers/modifier_global_miss_alert")
local missAlert = require("systems/miss_alert")
require("abilities/combat_callbacks")
local entitiesMode = require("mode/entities")

-- 1. modifier_global_miss_alert (shared VM + GetAandDSystem fallback)
do
    local events = {}
    SendOverheadEventMessage = function(p1, kind, entity, val, p2)
        events[#events + 1] = { p1 = p1, kind = kind, entity = entity, val = val, p2 = p2 }
    end

    local combat = { IsNull = function() return false end, HasAbility = function() return false end }
    local legacy = { IsNull = function() return false end, HasAbility = function(_, n) return n == "AandD" end }
    local dummy = { IsNull = function() return false end, HasAbility = function() return false end }
    local gone = { IsNull = function() return true end, HasAbility = function() return false end }

    GetAandDSystemUnchecked = function(u)
        if u == combat or u == legacy then return {} end
        return nil
    end

    local decl = modifier_global_miss_alert:DeclareFunctions()
    assert(#decl == 1 and decl[1] == MODIFIER_EVENT_ON_ATTACK_FAIL)
    assert(modifier_global_miss_alert:IsHidden() == true)
    assert(modifier_global_miss_alert:IsPurgable() == false)
    assert(modifier_global_miss_alert:IsDebuff() == false)
    assert(modifier_global_miss_alert:RemoveOnDeath() == false)

    modifier_global_miss_alert:OnAttackFail({ attacker = combat })
    modifier_global_miss_alert:OnAttackFail({ attacker = legacy })
    modifier_global_miss_alert:OnAttackFail({ attacker = dummy })
    modifier_global_miss_alert:OnAttackFail({ attacker = gone })
    modifier_global_miss_alert:OnAttackFail({ attacker = nil })
    modifier_global_miss_alert:OnAttackFail(nil)
    assert(#events == 1 and events[1].entity == combat and events[1].kind == OVERHEAD_ALERT_MISS)

    -- Fallback to GetAandDSystem when GetAandDSystemUnchecked is nil
    local savedUnchecked = GetAandDSystemUnchecked
    GetAandDSystemUnchecked = nil
    GetAandDSystem = function(u) return u == combat and {} or nil end
    modifier_global_miss_alert:OnAttackFail({ attacker = combat })
    modifier_global_miss_alert:OnAttackFail({ attacker = dummy })
    assert(#events == 2 and events[2].entity == combat)
    GetAandDSystemUnchecked = savedUnchecked
    GetAandDSystem = nil

    serverSide = false
    modifier_global_miss_alert:OnAttackFail({ attacker = combat })
    assert(#events == 2)
    serverSide = true
end

-- 2. modifier_global_miss_alert in an isolated LinkLuaModifier VM (no GetAandDSystem* globals)
do
    local isoEvents = {}
    local isoEnv = {
        class = function(t) return t or {} end,
        IsServer = function() return true end,
        MODIFIER_EVENT_ON_ATTACK_FAIL = 202,
        OVERHEAD_ALERT_MISS = 9,
        string = string,
        SendOverheadEventMessage = function(_, kind, entity)
            isoEvents[#isoEvents + 1] = { kind = kind, entity = entity }
        end,
    }
    assert(loadfile(root .. "modifiers/modifier_global_miss_alert.lua", "t", isoEnv))()
    local mod = isoEnv.modifier_global_miss_alert

    local function unit(name, opts)
        opts = opts or {}
        local abs = opts.abs or {}
        return {
            IsNull = function() return false end,
            IsRealHero = function() return opts.hero == true end,
            HasAbility = function(_, n) return abs[n] == true end,
            GetUnitName = function() return name end,
        }
    end

    local combat = unit("npc_unit_Q1_00_BZ")
    local hero = unit("npc_dota_hero_legion_commander", { hero = true })
    local dummy = unit("npc_dummy_build_base")
    local effigy = unit("npc_unit_Q1_00_BZ", { abs = { build_base = true } })
    local kexuan = unit("npc_unit_R8_00_RT", { abs = { kexuanmajia = true } })
    local legacy = unit("npc_unit_Q1_00_BZ", { abs = { AandD = true } })

    for _, u in ipairs({ combat, hero, dummy, effigy, kexuan, legacy }) do
        mod:OnAttackFail({ attacker = u })
    end
    assert(#isoEvents == 1 and isoEvents[1].entity == combat and isoEvents[1].kind == 9)
end

-- 3. systems/miss_alert.lua
do
    local created = 0
    CreateModifierThinker = function(caster, ab, modName, params, pos, team, blocker)
        assert(caster == nil and ab == nil and modName == "modifier_global_miss_alert")
        assert(team == DOTA_TEAM_NEUTRALS and blocker == false)
        created = created + 1
        local th = { mods = { [modName] = true } }
        function th:HasModifier(n) return self.mods[n] == true end
        function th:AddNewModifier(_, _, n)
            if self.failAdd then return nil end
            self.mods[n] = true
            return {}
        end
        return th
    end

    GameRules = {}
    local t1 = missAlert.ensure()
    assert(created == 1 and GameRules._missAlertThinker == t1 and t1:HasModifier("modifier_global_miss_alert"))

    -- Idempotent on reload
    local t2 = missAlert.ensure()
    assert(created == 1 and t2 == t1)

    -- Re-attaches modifier if missing
    t1.mods = {}
    local t3 = missAlert.ensure()
    assert(created == 1 and t3 == t1 and t1:HasModifier("modifier_global_miss_alert"))

    -- Recreates fresh thinker if AddNewModifier fails (mid-destruction window)
    t1.mods = {}
    t1.failAdd = true
    local t4 = missAlert.ensure()
    assert(created == 2 and t4 ~= t1 and GameRules._missAlertThinker == t4)

    -- Recreates if stale
    t4.removed = true
    local t5 = missAlert.ensure()
    assert(created == 3 and t5 ~= t4 and GameRules._missAlertThinker == t5)

    -- Client no-op
    serverSide = false
    assert(missAlert.ensure() == nil and created == 3)
    serverSide = true
end

-- 4. DuoChongGongJiDamage: invalid target guard, Unchecked fast path, GetAandDSystem & HasAbility fallbacks
do
    local hits = {}
    DamageManager = { CustomDamage = function(_, _, dst) hits[#hits + 1] = dst end }
    UnitManager = { GetAttackTypeFromName = function() return "normal" end }

    local reg = { GetUnitName = function() return "npc_unit_Q1_00_BZ" end, HasAbility = function() return false end }
    local leg = { GetUnitName = function() return "npc_unit_Q1_00_BZ" end, HasAbility = function(_, n) return n == "AandD" end }
    local non = { GetUnitName = function() return "npc_dummy_build_base" end, HasAbility = function() return false end }
    local dead = { removed = true, HasAbility = function() error("must not touch invalid target") end }
    local atk = { GetUnitName = function() return "npc_king_left_LC" end, GetAttackDamage = function() return 100 end }

    GetAandDSystemUnchecked = function(u) return u == reg and {} or nil end
    GetAandDSystem = nil
    DuoChongGongJiDamage({ caster = atk, target = nil })
    DuoChongGongJiDamage({ caster = atk, target = dead })
    DuoChongGongJiDamage({ caster = atk, target = reg })
    DuoChongGongJiDamage({ caster = atk, target = leg })
    DuoChongGongJiDamage({ caster = atk, target = non })
    assert(#hits == 2 and hits[1] == reg and hits[2] == leg)

    GetAandDSystemUnchecked = nil
    GetAandDSystem = function(u) return u == reg and {} or nil end
    DuoChongGongJiDamage({ caster = atk, target = reg })
    assert(#hits == 3 and hits[3] == reg)

    GetAandDSystem = nil
    DuoChongGongJiDamage({ caster = atk, target = leg })
    DuoChongGongJiDamage({ caster = atk, target = reg })
    assert(#hits == 4 and hits[4] == leg)
end

-- 5. mode/entities.lua:OnNPCSpawned facing skip, boundary thresholds, NaN, nil fwd, and SetForwardVector fallback
do
    local ents = {}
    EntIndexToHScript = function(idx) return ents[idx] end
    local function mk(id, team, fwdX, noAngles, nilFwd)
        local u = { id = id, team = team, fwd = (not nilFwd) and Vector(fwdX, 0, 0) or nil }
        function u:GetTeamNumber() return self.team end
        function u:GetForwardVector() return self.fwd end
        function u:SetForwardVector(v) self.fwd = v; self.fwdCalls = (self.fwdCalls or 0) + 1 end
        if not noAngles then
            function u:SetAngles(x, y, z) self.angles = { x, y, z }; self.angleCalls = (self.angleCalls or 0) + 1 end
        end
        function u:IsRealHero() return false end
        ents[id] = u
        return u
    end

    local radOk = mk(1, DOTA_TEAM_GOODGUYS, 0.99)
    local radLow = mk(2, DOTA_TEAM_GOODGUYS, 0.98)
    local direOk = mk(3, DOTA_TEAM_BADGUYS, -0.99)
    local direHigh = mk(4, DOTA_TEAM_BADGUYS, -0.98)
    local radNaN = mk(5, DOTA_TEAM_GOODGUYS, 0 / 0)
    local direNil = mk(6, DOTA_TEAM_BADGUYS, 0, false, true)
    local radFallback = mk(7, DOTA_TEAM_GOODGUYS, -1, true)
    local direFallback = mk(8, DOTA_TEAM_BADGUYS, 1, true)

    for _, u in ipairs({ radOk, radLow, direOk, direHigh, radNaN, direNil, radFallback, direFallback }) do
        entitiesMode:OnNPCSpawned({ entindex = u.id })
    end
    assert(not radOk.angleCalls and not radOk.fwdCalls)
    assert(radLow.angleCalls == 1 and radLow.angles[2] == 0)
    assert(not direOk.angleCalls and not direOk.fwdCalls)
    assert(direHigh.angleCalls == 1 and direHigh.angles[2] == 180)
    assert(radNaN.angleCalls == 1 and radNaN.angles[2] == 0)
    assert(direNil.angleCalls == 1 and direNil.angles[2] == 180)
    assert(radFallback.fwdCalls == 1 and radFallback.fwd.x == 1)
    assert(direFallback.fwdCalls == 1 and direFallback.fwd.x == -1)
end

print("PASS phase2-spawn: global miss alert (shared + isolated VM), thinker lifecycle, DuoChongGongJiDamage and OnNPCSpawned facing skip")
