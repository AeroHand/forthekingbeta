-- Lua 5.3+. Run from the repository root: lua scripts/tests/phase2-spawn.lua
local root = "game/dota_addons/wangzhetest/scripts/vscripts/"
package.path = root .. "?.lua;" .. package.path

local function noop() end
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

-- 1. modifier_global_miss_alert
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
    assert(modifier_global_miss_alert:RemoveOnDeath() == false)

    modifier_global_miss_alert:OnAttackFail({ attacker = combat })
    modifier_global_miss_alert:OnAttackFail({ attacker = legacy })
    modifier_global_miss_alert:OnAttackFail({ attacker = dummy })
    modifier_global_miss_alert:OnAttackFail({ attacker = gone })
    modifier_global_miss_alert:OnAttackFail({ attacker = nil })
    modifier_global_miss_alert:OnAttackFail(nil)
    assert(#events == 1 and events[1].entity == combat and events[1].kind == OVERHEAD_ALERT_MISS)

    serverSide = false
    modifier_global_miss_alert:OnAttackFail({ attacker = combat })
    assert(#events == 1)
    serverSide = true
end

-- 2. systems/miss_alert.lua
do
    local created = 0
    local thinkers = {}
    CreateModifierThinker = function(caster, ab, modName, params, pos, team, blocker)
        assert(caster == nil and ab == nil and modName == "modifier_global_miss_alert")
        assert(team == DOTA_TEAM_NEUTRALS and blocker == false)
        created = created + 1
        local th = { mods = { [modName] = true } }
        function th:HasModifier(n) return self.mods[n] == true end
        function th:AddNewModifier(_, _, n) self.mods[n] = true end
        thinkers[#thinkers + 1] = th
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

    -- Recreates if stale
    t1.removed = true
    local t4 = missAlert.ensure()
    assert(created == 2 and t4 ~= t1 and GameRules._missAlertThinker == t4)

    -- Client no-op
    serverSide = false
    assert(missAlert.ensure() == nil and created == 2)
    serverSide = true
end

-- 3. DuoChongGongJiDamage uses GetAandDSystem first, falls back to HasAbility("AandD")
do
    local hits = {}
    DamageManager = { CustomDamage = function(_, _, dst) hits[#hits + 1] = dst end }
    UnitManager = { GetAttackTypeFromName = function() return "normal" end }

    local reg = { GetUnitName = function() return "npc_unit_Q1_00_BZ" end, HasAbility = function() return false end }
    local leg = { GetUnitName = function() return "npc_unit_Q1_00_BZ" end, HasAbility = function(_, n) return n == "AandD" end }
    local non = { GetUnitName = function() return "npc_dummy_build_base" end, HasAbility = function() return false end }
    local atk = { GetUnitName = function() return "npc_king_left_LC" end, GetAttackDamage = function() return 100 end }
    GetAandDSystem = function(u) return u == reg and {} or nil end

    DuoChongGongJiDamage({ caster = atk, target = reg })
    DuoChongGongJiDamage({ caster = atk, target = leg })
    DuoChongGongJiDamage({ caster = atk, target = non })
    assert(#hits == 2 and hits[1] == reg and hits[2] == leg)
end

-- 4. mode/entities.lua:OnNPCSpawned facing skip
do
    local ents = {}
    EntIndexToHScript = function(idx) return ents[idx] end
    local function mk(id, team, fwdX)
        local u = { id = id, team = team, fwd = Vector(fwdX, 0, 0) }
        function u:GetTeamNumber() return self.team end
        function u:GetForwardVector() return self.fwd end
        function u:SetForwardVector(v) self.fwd = v; self.fwdCalls = (self.fwdCalls or 0) + 1 end
        function u:SetAngles(x, y, z) self.angles = { x, y, z }; self.angleCalls = (self.angleCalls or 0) + 1 end
        function u:IsRealHero() return false end
        ents[id] = u
        return u
    end

    local radOk = mk(1, DOTA_TEAM_GOODGUYS, 1)
    local radBad = mk(2, DOTA_TEAM_GOODGUYS, -1)
    local direOk = mk(3, DOTA_TEAM_BADGUYS, -1)
    local direBad = mk(4, DOTA_TEAM_BADGUYS, 1)
    for _, u in ipairs({ radOk, radBad, direOk, direBad }) do
        entitiesMode:OnNPCSpawned({ entindex = u.id })
    end
    assert(not radOk.angleCalls and not radOk.fwdCalls)
    assert(radBad.angleCalls == 1 and radBad.angles[2] == 0)
    assert(not direOk.angleCalls and not direOk.fwdCalls)
    assert(direBad.angleCalls == 1 and direBad.angles[2] == 180)
end

print("PASS phase2-spawn: global miss alert, thinker lifecycle, DuoChongGongJiDamage and OnNPCSpawned facing skip")
