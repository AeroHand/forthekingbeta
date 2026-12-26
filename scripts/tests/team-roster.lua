-- 只有两支队伍的玩家占用路线。观战席和空 ID 不能截断另一方。
local root = "game/dota_addons/wangzhetest/scripts/vscripts/"
local cases = 0
local function check(sequence, layout)
    local slots, expected, count = {}, {}, {[2] = 0, [3] = 0}
    for i, team in ipairs(sequence) do
        local id = i - 1
        if layout == "spectator" then
            slots[0] = 1
            id = i
        elseif layout == "sparse" then
            slots[2] = 1
            id = i == #sequence and 23 or i * 3
        end
        count[team] = count[team] + 1
        slots[id] = team
        expected[i] = {pid = id, position = (team == 2 and 0 or 4) + count[team]}
    end
    local calls, spawn, sync = 0, 0, 0
    local env = setmetatable({
        DOTA_TEAM_GOODGUYS = 2, DOTA_TEAM_BADGUYS = 3, DOTA_MAX_PLAYERS = 64,
        DOTA_GAMERULES_STATE_HERO_SELECTION = 4, Rank_mode = true,
        GameRules = { State_Get = function() return 4 end },
        PlayerResource = {
            IsValidPlayerID = function(_, id) return slots[id] ~= nil end,
            GetTeam = function(_, id) return assert(slots[id]) end,
            GetPlayerCountForTeam = function(_, team) return count[team] end,
        },
        
        NetTableSync = { SyncPlayers = function() sync = sync + 1 end },
        require = function(m) if m == "mode/king_spawn" then return { SpawnKings = function() spawn = spawn + 1 end } end return {} end,
    }, {__index = _G})
    env._G = env
    local mode = assert(loadfile(root .. "mode/lifecycle.lua", "t", env))()
    function mode:InitPlayer(pid, position)
        calls = calls + 1
        assert(pid == expected[calls].pid and position == expected[calls].position)
    end
    mode:OnGameRulesStateChange({})
    assert(spawn == 1 and sync == 1 and calls == #sequence and env.PlayerCount == #sequence)
    assert(env.GameRules.LeftPlayerCount == count[2] and env.GameRules.RightPlayerCount == count[3])
    assert(env.GameRules.LeftLife == math.ceil(#sequence/2) and env.GameRules.RightLife == env.GameRules.LeftLife)
    assert(env.Rank_mode == (#sequence >= 4))
    cases = cases + 1
end

local function combinations(seq, left, right)
    if left + right == 0 then
        for _, layout in ipairs({"normal", "spectator", "sparse"}) do check(seq, layout) end
        return
    end
    if left > 0 then
        seq[#seq + 1] = 2
        combinations(seq, left - 1, right)
        seq[#seq] = nil
    end
    if right > 0 then
        seq[#seq + 1] = 3
        combinations(seq, left, right - 1)
        seq[#seq] = nil
    end
end
for left = 0, 3 do
    for right = 0, 3 do
        if left + right > 0 then combinations({}, left, right) end
    end
end
print("PASS team slots: " .. cases .. " orders, spectators, gaps, life and ranking mode")
