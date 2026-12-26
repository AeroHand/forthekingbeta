-- 工具隔离、名单来源、出兵分批和中途退出。独立于实际 Workshop 的战斗效果检查。
local vs = "game/dota_addons/wangzhetest/scripts/vscripts/"
local started, setup, tick, count, cleaned = 0, nil, nil, 0, 0
local state, map, secondHuman, missing = 2, "testmode", false, false
local kv = {npc_unit_Q3_2z = {}, npc_unit_R8_00_RT = {}, npc_unit_huweidui_left_BZ = {}, npc_dummy_build_base = {}}
for i = 1, 8 do kv["npc_unit_Q" .. i .. "_00_BZ"] = {} end
kv.npc_general_1_LH = {}
local ranged = {
    npc_hire_4_MZ = {
        model = "models/creeps/neutral_creeps/n_creep_ogre_lrg/n_creep_ogre_lrg.vmdl",
        attach_attack1 = 0, attach_hitloc = 1
    },
    npc_unit_R2_00_PW = {model = "models/heroes/viper/viper.vmdl", attach_attack1 = 2, attach_hitloc = 1}
}
for name in pairs(ranged) do kv[name] = {} end
local rules = {
    GetGameModeEntity = function(self) return self end, State_Get = function() return state end,
    SetCustomGameSetupAutoLaunchDelay = function(_, delay) assert(delay == 24) started = started + 1 end
}
local function schedule(owner, name, delay, callback)
    assert(owner == rules and name == "wz_wave_check" and delay > 0)
    tick = callback
end
local units = {AbilityTable = {npc_general_1_LH = {"spell"}}}
local order, last, warnings, summary = {}, "", {}, ""
function units:CreateUnitByBuilding(building, origin)
    local name = building:GetUnitName()
    assert(origin and building:GetAbsOrigin())
    local id = building:GetPlayerOwnerID()
    order[id] = order[id] or {}
    table.insert(order[id], name)
    count = count + 1
    local sample = ranged[name]
    return {
        IsAlive = function() return true end,
        IsRangedAttacker = function() return sample ~= nil end,
        GetModelName = function() return sample.model end,
        ScriptLookupAttachment = function(_, key)
            assert(id == 0, "one attachment sample per unit type")
            assert(sample, "melee unit in ranged check")
            assert(sample[key] ~= nil, key)
            return sample[key]
        end,
        FindAbilityByName = function(_, skill)
            assert(name == "npc_general_1_LH" and skill == "spell")
            if not missing then return {GetLevel = function() return 1 end} end
        end
    }
end
local env = setmetatable({
    IsServer = function() return true end, IsInToolsMode = function() return true end,
    GetMapName = function() return map end, GameRules = rules, UnitManager = units,
    DOTA_GAMERULES_STATE_CUSTOM_GAME_SETUP = 2, DOTA_GAMERULES_STATE_GAME_IN_PROGRESS = 10,
    DOTA_CONNECTION_STATE_CONNECTED = 2, AllPlayers = {1, 5},
    PlayerS = {[1] = {playerid = 0, Hero = {}, StartPoint = {y = 0}}, [5] = {playerid = 1, Hero = {}, StartPoint = {y = 0}}},
    PlayerResource = {IsFakeClient = function(_, id) return id == 1 and not secondHuman end,
        GetConnectionState = function() return 2 end},
    ListenToGameEvent = function(_, cb) assert(not setup) setup = cb return 1 end,
    Vector = function(x, y, z) return {x, y, z} end, GetGroundPosition = function(v) return v end,
    IsValidEntity = function(obj) return obj and not obj.removed end,
    UTIL_Remove = function(unit) assert(not unit.removed) unit.removed = true cleaned = cleaned + 1 end,
    LoadKeyValues = function(path) assert(path == "scripts/npc/npc_units_custom.txt") return kv end,
    print = function(...)
        last = table.concat({...}, " ")
        if last:find("missing attach_attack1", 1, true) then table.insert(warnings, last) end
        if last:find("[WZ_WAVES] ranged", 1, true) then summary = last end
    end,
    require = function(name)
        if name == "core/schedule_game_time" then return schedule end
        assert(name == "config/round")
        return dofile(vs .. "config/round.lua")
    end
}, {__index = _G})
local loadProbe = assert(loadfile("scripts/workshop/verify-waves.lua", "t", env))
loadProbe()
loadProbe()
setup()
assert(started == 0)
map = "1v1"
setup()
assert(started == 1)
rules:VerifyWzWaves()
assert(not tick)
state, secondHuman = 10, true
rules:VerifyWzWaves()
assert(not tick)
secondHuman = false
rules:VerifyWzWaves()
assert(tick() == 13 and count == 20 and cleaned == 0)
rules:VerifyWzWaves()
assert(last:find("blocked", 1, true))
for i = 1, 10 do assert(order[0][i] == order[1][11 - i]) end
assert(tick() == 13 and count == 22 and cleaned == 20)
assert(tick() == nil and cleaned == count and last == "[WZ_WAVES] PASS 11 22 2 0")
assert(#warnings == 1 and warnings[1] == "[WZ_WAVES] missing attach_attack1 npc_hire_4_MZ "
    .. ranged.npc_hire_4_MZ.model .. " hitloc 1")
assert(summary == "[WZ_WAVES] ranged 2 missing 1")
missing = true
rules:VerifyWzWaves()
assert(tick() == 13 and tick() == 13 and not tick() and last == "[WZ_WAVES] FAIL 11 22 0 2")
assert(#warnings == 2 and summary == "[WZ_WAVES] ranged 2 missing 1")
rules:VerifyWzWaves()
assert(tick() == 13)
secondHuman = true
assert(not tick() and last == "[WZ_WAVES] ABORT 10 20 0 2" and cleaned == count)
assert(not rules._wzCheckingWaves)
print("PASS Workshop waves: exclusions, one human, mirrored batches, ranged attachments, missing skills, abort and cleanup")
