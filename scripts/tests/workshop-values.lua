-- 只验证回归工具本身。真实的技能数值由 Workshop 中的 VerifyWzValues 核对。
local definitions = {
    npc_abilities_custom = {
        spell = {AbilityValues = {damage = "7 11", range = "480"},
            AbilityGoldCost = "1 2", AbilityManaCost = "3 6", AbilityCastRange = "%range"}
    },
    npc_items_custom = {
        item_base = {ItemCost = "10"},
        item_scroll = {ItemCost = "15", ItemResult = "item_final", ItemRequirements = {["01"] = "item_base"}},
        item_final = {ItemCost = "15"}
    },
    npc_abilities_override = {extra = {AbilityValues = {duration = "0.25"}}}
}
local tick, log, runs, removed, detached = nil, {}, 0, 0, 0
local tools, paused, map, broke = true, false, "testmode", nil
local rules = {
    State_Get = function() return 10 end,
    IsGamePaused = function() return paused end,
    GetGameModeEntity = function(self) return self end,
    SetContextThink = function(_, _, callback) tick = callback end
}
local function newAbility(name)
    local level = 0
    return {
        GetLevelSpecialValueFor = function(_, key, index)
            if name == "extra" then assert(key == "duration") return 0.25 end
            if key == "range" then return 480 end
            return ({7, broke == "damage" and 0 or 11})[index + 1]
        end,
        GetGoldCost = function(_, index) return index + 1 end,
        GetManaCost = function(_, index) return (index + 1) * 3 end,
        GetLevel = function() return level end,
        SetLevel = function(_, n) level = n end,
        GetCastRange = function() assert(level == 1) return 480 end,
        GetCost = function()
            if broke == name then error("invalid cost") end
            return ({item_base = 10, item_scroll = 15, item_final = 25})[name]
        end
    }
end
local env = setmetatable({
    GameRules = rules, DOTA_GAMERULES_STATE_GAME_IN_PROGRESS = 10, AllPlayers = {5},
    PlayerS = {[5] = {StartPoint = 3, Hero = {GetTeamNumber = function() return 3 end}}},
    GetMapName = function() return map end, IsServer = function() return true end,
    IsInToolsMode = function() return tools end, Vector = function() return 0 end,
    IsValidEntity = function(obj) return obj and not obj.removed end,
    LoadKeyValues = function(path) return definitions[path:match("^scripts/npc/(%w[%w_]+)%.txt$")] end,
    CreateUnitByName = function()
        runs = runs + 1
        return {
            IsAlive = function() return true end, SetIdleAcquire = function() end,
            AddAbility = function(_, name) return newAbility(name) end,
            RemoveAbility = function() detached = detached + 1 end
        }
    end,
    CreateItem = newAbility,
    UTIL_Remove = function(obj)
        assert(not obj.removed)
        obj.removed, removed = true, removed + 1
    end,
    print = function(...) log[#log + 1] = table.concat({...}, " ") end
}, {__index = _G})
assert(loadfile("scripts/workshop/verify-values.lua", "t", env))()
assert(not tick and runs == 0)
local function start() rules:VerifyWzValues() end
tools = false
start()
tools, map = true, "2v2"
start()
map, env.AllPlayers = "testmode", {5, 6}
start()
assert(not tick and runs == 0 and #log == 3)
env.AllPlayers = {5}
start()
start()
paused = true
assert(runs == 1 and tick() == 0.1 and removed == 0 and detached == 0)
paused = false
assert(tick() == 0.06 and tick() == nil and not rules._wzCheckingValues)
assert(log[#log] == "[WZ_VALUES] PASS 5 4 8 0", log[#log])
assert(removed == 4 and detached == 2)

for _, fault in ipairs({"damage", "item_final"}) do
    broke = fault
    start()
    assert(tick() == 0.06 and tick() == nil and not rules._wzCheckingValues)
    -- 异常退出的 GetCost 没有返回读数。成功读取的错误值则算一次比对。
    local expected = fault == "damage" and "FAIL 5 4 8 1" or "FAIL 5 4 7 1"
    assert(log[#log] == "[WZ_VALUES] " .. expected, log[#log])
    local marker = fault == "damage" and "mismatch spell damage 2 11 0" or "error item_final"
    assert(log[#log - 1]:find(marker, 1, true))
    assert(removed == runs * 4 and detached == runs * 2)
end
start()
map = "1v1"
assert(tick() == nil and log[#log] == "[WZ_VALUES] ABORT 0 0 0 0")
assert(removed == 13 and not rules._wzCheckingValues)
map, definitions = "testmode", {npc_abilities_custom = {}, npc_items_custom = {}, npc_abilities_override = {}}
start()
assert(tick() == nil and log[#log] == "[WZ_VALUES] EMPTY 0 0 0 0" and removed == 14)
print("PASS Workshop validator: isolation, level indices, recipe costs, pause, mismatch, abort and cleanup")
