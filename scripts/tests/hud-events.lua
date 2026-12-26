-- 在仓库根目录运行 lua scripts/tests/hud-events.lua。
local root = "game/dota_addons/wangzhetest/scripts/vscripts/"
local pending, broadcasts, private, camera = {}, {}, {}, {}
local scans, grants, effects = 0, 0, 0
local left, ally, right = 4, 1, 0
local function check(test)
    assert(test, "Unexpected control or reconnect side effect")
end
local function unit(team)
    return {
        team = team, GetTeamNumber = function() return team end,
        SetControllableByPlayer = function(self, id, flag)
            check(flag)
            grants = grants + 1
            self.last = id
        end,
    }
end
local slots = {
    [1] = {playerid = left, Hero = {}}, [2] = {playerid = ally, Hero = {}}, [5] = {playerid = right, Hero = {}}
}
local mode = {SetContextThink = function(_, name, callback, delay)
    pending[name] = {callback, delay}
end}
local function flush(delay)
    local now = pending
    pending = {}
    for name, entry in pairs(now) do
        if entry[2] == delay then entry[1]() else pending[name] = entry end
    end
end
local env = setmetatable({
    AllPlayers = {1, 2, 5}, PlayerS = slots, PlayerCalc = {},
    DOTA_TEAM_GOODGUYS = 2, DOTA_TEAM_BADGUYS = 3, DOTA_GAMERULES_STATE_HERO_SELECTION = 3,
    DOTA_GAMERULES_STATE_POST_GAME = 11,
    IsValidEntity = function(u) return u ~= nil and not u.invalid end,
    GameRules = {
        State_Get = function() return 10 end, GetGameModeEntity = function() return mode end,
        GetGameTime = function() return 42 end,
    },
    PlayerResource = {
        GetPlayer = function(_, id) return {id = id} end,
        GetTeam = function(_, id) return id == right and 3 or 2 end,
        SetCameraTarget = function(_, id, boss) camera[id] = boss end,
    },
    CustomGameEventManager = {
        Send_ServerToAllClients = function(_, event, data)
            check(event == "updatebosscontrollable")
            table.insert(broadcasts, data)
        end,
        Send_ServerToPlayer = function(_, player, event, data)
            check(event == "updatebosscontrollable")
            table.insert(private, {id = player.id, payload = data})
        end,
    },
    Entities = {FindAllByClassname = function(_, kind)
        check(kind == "npc_dota_creature")
        scans = scans + 1
        return {{
            FindAbilityByName = function(_, name)
                if name == "portal" then
                    return {ApplyDataDrivenModifier = function() effects = effects + 1 end}
                end
            end,
            RemoveModifierByName = function(_, mod) check(mod == "modifier_portal_partic") end,
        }}
    end},
}, {__index = _G})
env._G = env
local modules = {}
function env.require(name)
    if not modules[name] then modules[name] = assert(loadfile(root .. name .. ".lua", "t", env))() or true end
    return modules[name]
end
env.require("core/player_positions")
env.require("mode/players")
env.require("mode/king_control")
local life = env.require("mode/lifecycle")
local function request(id) env.SetBossControllableEvent(0, {PlayerID = id}) end
local function toggle(id, value) env.UpdatePlayerSettings(0, {PlayerID = id, show_damage_message = value}) end

request(left)
env.king_left, env.king_right = unit(2), unit(3)
env.king_left.invalid = true
request(left)
env.king_left.invalid = false
request(47)
toggle(47, 1)
check(grants == 0 and not next(pending) and not next(camera))
request(left)
request(ally)
request(right)
check(env.king_left.last == ally and env.king_right.last == right and grants == 3)
check(camera[left] == env.king_left and camera[right] == env.king_right)
check(#broadcasts == 3 and broadcasts[2].player == ally and broadcasts[3].team == 3)
flush(0.2)
check(not next(camera))
toggle(left, 1)
check(slots[1].show_damage_message == true)
toggle(left, 0)
check(slots[1].show_damage_message == false)
toggle(left, 1)
for _, id in ipairs({left, left, right}) do life:OnPlayerReconnected({PlayerID = id}) end
check(slots[1].show_damage_message == false)
flush(2)
check(grants == 3 and #broadcasts == 3 and #private == 2)
for _, result in ipairs(private) do
    local who, info = result.id, result.payload
    check(who == left and info.player == ally and info.team == 2 or
          who == right and info.player == right and info.team == 3)
end
check(scans == 1 and effects == 1 and not next(pending))
print("PASS HUD events: controls, absent king, settings, team-only reconnect and shared effect refresh")
