-- 用真实回合入口验证延迟判负沿用边界快照，且不触碰回收的实体。
local root = "game/dota_addons/wangzhetest/scripts/vscripts/"
local function noop() end
local function scenario(wave, left, right, after, expected, ranked)
    local active, finished, gone = 10, 11, 6
    local state, pending, tick, defeated = active, nil, nil, ""
    local players = {1, 2, 5, 6}
    local absent = {[1] = left >= 1, [2] = left == 2, [5] = right >= 1, [6] = right == 2}
    local env = setmetatable({
        PlayerCount = 4, AllPlayers = players, Rank_mode = true,
        DOTA_TEAM_GOODGUYS = 2, DOTA_TEAM_BADGUYS = 3,
        DOTA_GAMERULES_STATE_GAME_IN_PROGRESS = active, DOTA_GAMERULES_STATE_POST_GAME = finished,
        DOTA_CONNECTION_STATE_ABANDONED = gone, RoundThinker_Period = 38,
        RoundThinker = noop, EmitGlobalSound = noop, GetRound = function() return wave end,
        DoUniqueString = function(name) return name end,
        IsValidEntity = function(u) return u and not u.removed end,
        PlayerCalc = {GetPlayerIDByPosition = function(_, i) return i end},
        PlayerResource = {
            GetTeam = function(_, id) return id < 5 and 2 or 3 end,
            GetConnectionState = function(_, id) return absent[id] and gone or 2 end,
        },
        NetTableSync = {SyncRound = noop, SyncPlayers = noop}, IsServer = function() return true end,
        EventRegistry = {SetGameThink = function(_, name, cb) assert(name == "GlobalThink") tick = cb end},
        GameRules = {
            State_Get = function() return state end, GetGameTime = function() return 38 end,
            GetGameModeEntity = function(self) return self end,
            SetContextThink = function(_, name, cb, delay)
                assert(not pending and name == "abandon_game" and delay == 15)
                pending = cb
            end,
        },
    }, {__index = _G})
    env._G = env
    local function king(side)
        return {
            IsAlive = function(self) assert(not self.removed) return not self.dead end,
            RemoveModifierByName = function(self, name)
                assert(name == "modifier_never_dead" and not self.removed and not self.dead)
                self.ready = true
            end,
            Kill = function(self, spell, attacker)
                assert(self.ready and spell == nil and attacker ~= self)
                defeated = defeated .. side
                self.dead = true
            end,
        }
    end
    env.king_left, env.king_right = king("L"), king("R")
    local clock = assert(loadfile(root .. "mode/round_clock.lua", "t", env))()
    clock:StartGlobalThink(0)
    assert(tick() == 0.05)
    assert((pending ~= nil) == (left == 2 or right == 2), "redundant or missing timer")
    absent = {}
    if after == "finished" then state = finished end
    if after == "removed" then env.king_left.removed = true end
    if after == "dead" then env.king_right.dead = true end
    if pending then pending() end
    assert(defeated == expected and env.Rank_mode == ranked)
    state = finished
    assert(tick() == nil)
end

scenario(5, 0, 0, nil, "", true)
scenario(5, 1, 0, nil, "", false)
scenario(10, 1, 1, nil, "", true)
scenario(9, 2, 0, nil, "L", false)
scenario(10, 0, 2, nil, "R", true)
scenario(12, 2, 2, nil, "RL", false)
scenario(11, 2, 0, "removed", "", true)
scenario(11, 0, 2, "dead", "", true)
scenario(11, 2, 2, "finished", "", true)
print("PASS round clock: nine abandonment snapshots, no idle timers, postgame and stale king guards")
