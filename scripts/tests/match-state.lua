-- Lua 5.3+。固定地基集合和引擎回调顺序，验证开局、引导、断线和脚本重载。
local root = "game/dota_addons/wangzhetest/scripts/vscripts/"
package.path = root .. "?.lua;" .. package.path
local roll = require("building/reroll")
local build = require("building/construction")
local hero, base, another = {}, {}, {}
local player = {Hero = hero, playerid = 0, buildtype = {Q = 1}, Lumber = 60, StartPoint = 123}
PlayerS, AllPlayers = {player}, {1}
PlayerCalc = {GetPlayerPositionByID = function(_, id) if id == 0 then return 1 end end}
function IsValidEntity(e) return e ~= nil and not e.deleted end
function hero:GetPlayerOwnerID() return 0 end
local stops, refresh, changed = 0, 0, 0
function hero:Stop() stops = stops + 1 end
AllTypes = {Q = {"Q1_00", "Q2_00"}}
function GetRandomBuild(kind, n)
    changed = changed + 1
    assert(kind == "Q" and n == 1)
    return 2
end
local a = {level = 2, locks = {}}
function a:GetLevel() return self.level end
function a:GetManaCost(l) assert(l == -1) return self.level == 2 and 50 or 100 end
function a:GetGoldCost() return 0 end
function a:SetLevel(l) self.level = l end
function a:EndCooldown() end
function a:ApplyDataDrivenModifier(h, b, name, properties)
    assert(h == hero and b == base and name == "modifier_rerollbuilds")
    local lock = {opening = properties.Duration ~= nil}
    function lock:IsNull() return self.gone end
    function lock:Destroy() assert(not self.gone) self.gone = true end
    self.locks[#self.locks + 1] = lock
    return lock
end
Entities = {FindAllByClassnameWithin = function(_, name, point, radius)
    assert(point == 123 and radius == 3000)
    return {base, another}
end}
function base:IsAlive() return true end
function base:GetUnitName() return "npc_dummy_build_base" end
function base:GetPlayerOwnerID() return 0 end
function base:GetAbilityCount() return 0 end
function another:IsAlive() return false end
playerstarts = {RollBuilds = function(_, b) assert(b == base) refresh = refresh + 1 end}
HudFeedback = {ShowMessage = function(_, id, reason) assert(id == 0 and reason == "#NoEnoughLumber") end}

local keys = {caster = hero, ability = a, build_type = "Q"}
roll.lockOpening(base, hero, a)
roll.ReRollBuildsStart(keys)
roll.ReRollBuildsStart(keys)
assert(player.Lumber == 10 and #a.locks == 2)
roll.releaseOpeningLock(base)
roll.releaseOpeningLock(base)
assert(a.locks[1].gone and not a.locks[2].gone and changed == 0)
roll.ReRollCancel({caster = hero, ability = {}})
assert(player.Lumber == 10)
a.level = 3
roll.ReRollCancel(keys)
roll.ReRollCancel(keys)
roll.ReRollBuilds(keys)
assert(a.locks[2].gone and player.Lumber == 60 and refresh == 0 and changed == 0)
roll.ReRollBuildsStart(keys)
roll.ReRollCancel(keys)
assert(stops == 1 and player.Lumber == 60 and #a.locks == 2)
a.level = 2
roll.ReRollBuildsStart(keys)
roll.ReRollBuilds(keys)
roll.ReRollBuilds(keys)
roll.ReRollCancel(keys)
assert(player.Lumber == 10 and player.buildtype.Q == 2 and refresh == 1 and changed == 1)
assert(a.locks[3].gone and a.level == 3)

local seals = {}
function hero:GetItemInSlot(i) return seals[i] end
function hero:RemoveItem(item) seals[item.slot] = nil end
for i = 1, 6 do
    local slot = i == 1 and 7 or i - 1
    seals[slot] = {slot = slot, GetName = function() return "item_score_" .. i end}
end
player.Score = 879
build.unlockScoreSlots(hero, player)
assert(seals[7] and not player.ItemNum)
player.Score = 880
build.unlockScoreSlots(hero, player)
assert(not seals[7] and player.ItemNum == 1)
player.Score = 20000
build.unlockScoreSlots(hero, player)
build.unlockScoreSlots(hero, player)
assert(player.ItemNum == 4 and seals[4] and seals[5])
print("PASS independent opening and channel locks, charge once, stale callbacks, score and research seals")

-- 放弃只按引擎终态记录一次；观众或已重连玩家不保活定时器。
DOTA_GAMERULES_STATE_HERO_SELECTION, DOTA_GAMERULES_STATE_POST_GAME = 4, 11
DOTA_CONNECTION_STATE_CONNECTED, DOTA_CONNECTION_STATE_DISCONNECTED = 2, 3
DOTA_CONNECTION_STATE_ABANDONED, DOTA_CONNECTION_STATE_LOADING, DOTA_CONNECTION_STATE_FAILED = 4, 5, 6
local callback, connection, state = nil, 2, 10
GameRules = {
    State_Get = function() return state end, GetGameModeEntity = function(self) return self end,
    SetContextThink = function(_, key, fn, delay) assert(key == "abandon" and delay == 1) callback = fn end
}
PlayerResource = {GetConnectionState = function(_, id) assert(id == 0) return connection end}
function GetRound() return 13 end
local players = require("mode/players")
local function tick()
    assert(callback, "engine no longer schedules a completed think")
    local delay = callback()
    if not delay then callback = nil end
    return delay
end
players:OnPlayerDisconnect({})
assert(not tick())
connection = 3
players:OnPlayerDisconnect({})
assert(tick() == 1)
connection = 2
assert(not tick() and not player.Abandon)

-- 房间掉线早于选人建表，之后才能根据实际路线判断是否放弃。
AllPlayers, state, connection = {}, 2, 3
players:OnPlayerDisconnect({})
assert(tick() == 1, "wait for hero selection before sampling the roster")
state, AllPlayers = 4, {1, 5}
assert(tick() == 1)
connection = 5
assert(tick() == 1)
connection = 4
assert(not tick() and player.Abandon and player.AbandonRound == 13)
player.Abandon = false
AllPlayers = {}
players:OnPlayerDisconnect({})
assert(not tick(), "no participants after selection")
AllPlayers = {1}
state = 11
players:OnPlayerDisconnect({})
assert(not tick() and not player.Abandon)

-- script_reload 在同一全局环境中重执行脚本，包括 require 的模块。
local reloadStats = {cleanup = 0, gameEvents = 0, customEvents = 0, filters = 0, thinks = {}}
local modeEntity = {
    SetExecuteOrderFilter = function() reloadStats.filters = reloadStats.filters + 1 end,
    SetDamageFilter = function() reloadStats.filters = reloadStats.filters + 1 end,
    SetModifyGoldFilter = function() reloadStats.filters = reloadStats.filters + 1 end,
}
local startedWith
local env = setmetatable({
    require = function(name)
        if name == "mode/round_clock" then
            return { StartGlobalThink = function(_, lastTime) startedWith = lastTime end }
        end
        return {}
    end,
    class = function(t) return t end, LinkLuaModifier = function() end,
    DOTA_TEAM_GOODGUYS = 2,
    DOTA_GAMERULES_STATE_PRE_GAME = 8,
    DOTA_GAMERULES_STATE_GAME_IN_PROGRESS = 10,
    DOTA_GAMERULES_STATE_POST_GAME = 11,
    Dynamic_Wrap = function(cls, name) return cls[name] end,
    GameRules = {
        State_Get = function() return 10 end,
        GetGameModeEntity = function() return modeEntity end,
    },
    EventRegistry = {
        Cleanup = function() reloadStats.cleanup = reloadStats.cleanup + 1 end,
        ListenGameEvent = function() reloadStats.gameEvents = reloadStats.gameEvents + 1 end,
        RegisterCustomEvent = function() reloadStats.customEvents = reloadStats.customEvents + 1 end,
        SetGameThink = function(_, name) reloadStats.thinks[name] = true end,
    },
}, {__index = _G})
env._G = env
local function reload()
    for _, path in ipairs({"addon_game_mode", "systems/round_thinker"}) do
        assert(loadfile(root .. path .. ".lua", "t", env))()
    end
end
reload()
assert(reloadStats.cleanup == 0, "must not call Reload before Activate sets GameRules.btf")
env.test_mode, env.Rank_mode, env.FirstBlood = true, false, true
env.WinnerTeam, env.Match_id, env.PlayerCount = 3, 123, 6
env.RoundThinker_wave = 31
env.SetLastTime(1337, 1)
env.SetLastTime(1338, 2)
env.GameRules.btf = setmetatable({_roundLastTime = 42}, {__index = env.CbtfGameMode})
reload()
assert(env.test_mode and not env.Rank_mode and env.FirstBlood)
assert(env.WinnerTeam == 3 and env.Match_id == 123 and env.PlayerCount == 6)
assert(env.GetRound() == 31 and env.RoundThinker_Last_time1 == 1337 and env.RoundThinker_Last_time2 == 1338)
assert(reloadStats.cleanup == 1)
assert(reloadStats.gameEvents == 7)
assert(reloadStats.customEvents == 5)
assert(reloadStats.filters == 3)
assert(reloadStats.thinks.NetTableSync)
assert(startedWith == 42)
print("PASS reconnect, abandonment, postgame and script_reload state")
