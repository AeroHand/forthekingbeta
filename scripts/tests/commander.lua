-- Lua 5.3+，在仓库根目录运行 lua scripts/tests/commander.lua。
local root = "game/dota_addons/wangzhetest/scripts/vscripts/"
local selection, strategy, pregame, active = 3, 4, 5, 6
local pid, position = 0, 5
local invalid = setmetatable({}, {__index = function() error("used a stale handle") end})
local function noop() end

local function hero()
    local unit = {grants = 0}
    function unit:SetControllableByPlayer(owner, enabled)
        assert(owner == pid and enabled == true)
        self.grants = self.grants + 1
    end
    return unit
end

local function setup()
    local state = {playerid = pid, Build = {}}
    local s = {state = state, phase = active, random = 0, draws = 0, creates = 0, choice = 1}
    local env = setmetatable({
        DOTA_GAMERULES_STATE_HERO_SELECTION = selection, DOTA_GAMERULES_STATE_STRATEGY_TIME = strategy,
        DOTA_GAMERULES_STATE_PRE_GAME = pregame, DOTA_GAMERULES_STATE_GAME_IN_PROGRESS = active,
        DOTA_GAMERULES_STATE_POST_GAME = 11,
        PlayerS = {[position] = state}, AllPlayers = {position}, PlayerCalc = {},
        GameRules = {State_Get = function() return s.phase end, GetGameTime = function() return 0 end,
            GetGameModeEntity = function() return {SetContextThink = noop} end},
        PlayerResource = {
            GetPlayer = function(_, id) assert(id == pid) return s.player end,
            GetSelectedHeroEntity = function(_, id) assert(id == pid) return s.selected end,
            HasSelectedHero = function(_, id) assert(id == pid) return s.chosen end,
            GetTeam = function() return 2 end, SetCameraTarget = noop,
        },
        Entities = {FindByName = function() return {GetAbsOrigin = noop} end},
        UnitManager = {CreateUnitByName = function(_, name, _, _, owner)
            assert(owner == pid and state.Hero ~= invalid)
            local unit = hero()
            unit.owner, unit.name = state.Hero, name
            function unit:GetOwner() return self.owner end
            function unit:SetOwner(newOwner)
                assert(newOwner ~= invalid and newOwner ~= self.owner)
                self.owner = newOwner
            end
            return unit
        end},
        playerstarts = {playertable = noop}, NetTableSync = {SyncRound = noop, SyncPlayers = noop},
        SetLastTime = noop, GetRound = noop, DoUniqueString = noop,
        IsValidEntity = function(entity) return entity ~= nil and entity ~= invalid end,
    }, {__index = _G})
    env._G = env
    function env.require(name) return assert(loadfile(root .. name .. ".lua", "t", env))() end
    env.require("core/player_positions")
    env.require("mode/players")
    local mode = env.require("mode/lifecycle")
    mode.StartGlobalThink = noop
    s.player = {
        GetAssignedHero = function() return s.assigned end,
        MakeRandomHeroSelection = function() s.random = s.random + 1 end,
    }
    function env.RandomInt(low, high)
        if low == 100000000 then return low end -- Match_id
        assert(low == 1 and high == 3)
        s.draws = s.draws + 1
        return s.choice
    end
    function env.PrecacheUnitByNameAsync(name, callback, owner)
        assert(owner == pid and not s.pending, "duplicate precache")
        s.name, s.pending = name, callback
    end
    function env.CreateHeroForPlayer(name, player)
        assert(name == s.name and player == s.player and env.IsValidEntity(player))
        s.creates = s.creates + 1
        return s.result
    end
    function s.change(phase)
        s.phase = phase
        mode:OnGameRulesStateChange({})
    end
    function s.reconnect() mode:OnPlayerReconnected({PlayerID = pid}) end
    function s.finish()
        local callback = assert(s.pending)
        s.pending = nil
        callback()
    end
    local entities = env.require("mode/entities")
    env.ShowCustomHeaderMessage = noop
    env.UTIL_Remove = function(unit) unit.removed = true end
    env.playerstarts.init = function(_, unit) unit.inits = (unit.inits or 0) + 1 end
    function s.spawn(unit)
        env.EntIndexToHScript = function() return unit end
        unit.GetTeamNumber = function() return 2 end
        unit.IsRealHero = function() return true end
        unit.GetPlayerOwnerID = function() return pid end
        unit.GetItemInSlot, unit.SetAbilityPoints = noop, noop
        unit.entindex = function() return 7 end
        unit.GetAbilityCount = function() return 0 end
        entities:OnNPCSpawned({entindex = unit:entindex()})
    end
    s.players = env.PlayerS
    return s
end

-- 句柄非空仍可能失效。策略期和准备期只补选，不抢先授权。
for _, source in ipairs({"assigned", "selected", "cached", "chosen"}) do
    local s, existing = setup(), hero()
    s.selected, s.assigned, s.state.Hero = invalid, invalid, invalid
    if source == "cached" then s.spawn(existing)
    elseif source == "chosen" then s.chosen = true
    else s[source] = existing end
    s.change(strategy)
    s.change(pregame)
    assert(s.random == 0 and existing.grants == 0, "unexpected selection for " .. source)
    s.change(active)
    s.reconnect()
    assert(s.random == 0 and s.draws == 0, "unexpected fallback for " .. source)
    if source == "chosen" then
        assert(s.state.Hero == nil and s.state.Banner.owner == nil)
    else
        assert(s.state.Hero == existing and existing.grants == (source == "cached" and 0 or 1))
    end
end

local priority = setup()
priority.selected, priority.assigned, priority.state.Hero = hero(), hero(), hero()
priority.change(active)
assert(priority.state.Hero == priority.selected and priority.selected.grants == 1 and priority.assigned.grants == 0)

for _, phase in ipairs({selection, strategy, pregame}) do
    local s = setup()
    s.selected, s.assigned, s.state.Hero = invalid, invalid, invalid
    s.phase = phase
    if phase == selection then s.reconnect() else s.change(phase) end
    assert(s.random == 1 and s.draws == 0)
    s.chosen = true
    s.reconnect()
    assert(s.random == 1 and s.draws == 0)
end

for _, absent in ipairs({false, invalid}) do
    local s = setup()
    s.player = absent or nil
    s.change(strategy)
    s.change(pregame)
    s.change(active)
    s.reconnect()
    assert(s.random == 0 and s.draws == 0)
end

-- 预载期间引擎可能补全选人信息，或由 npc_spawned 先登记英雄。
for _, source in ipairs({"assigned", "selected", "cached", "chosen", "gone", "replaced"}) do
    local s, existing = setup(), hero()
    s.selected = invalid
    s.reconnect()
    assert(s.pending and s.state._creatingHero)
    if source == "cached" then s.spawn(existing)
    elseif source == "chosen" then s.chosen = true
    elseif source == "gone" then s.player = nil
    elseif source == "replaced" then s.players[position] = {playerid = 1, _creatingHero = true}
    else s[source] = existing end
    s.finish()
    assert(s.creates == 0 and s.draws == 1, "unexpected creation for " .. source)
    if source == "replaced" then
        assert(s.players[position]._creatingHero and not s.players[position].Hero)
    else
        assert(not s.state._creatingHero)
        if source == "assigned" or source == "selected" then
            assert(s.state.Hero == existing and existing.grants == 1)
        elseif source == "cached" then
            assert(s.state.Hero == existing and existing.grants == 0)
            local duplicate = hero()
            s.spawn(existing)
            s.spawn(duplicate)
            assert(existing.inits == 1 and duplicate.removed and s.state.Hero == existing)
        end
    end
end

for index, name in ipairs({"npc_dota_hero_legion_commander", "npc_dota_hero_kunkka", "npc_dota_hero_furion"}) do
    local s = setup()
    s.selected, s.assigned, s.state.Hero = invalid, invalid, invalid
    s.choice, s.result = index, hero()
    s.change(active)
    s.reconnect()
    assert(s.name == name and s.pending and s.draws == 1 and s.creates == 0)
    s.finish()
    s.reconnect()
    assert(s.state.Hero == s.result and s.result.grants == 1)
    for _, field in ipairs({"Lib", "Pig", "Banner"}) do
        local unit = s.state[field]
        assert(unit.name == "npc_dummy_" .. field:lower() and unit.owner == s.result and unit.grants == 2)
    end
    assert(s.creates == 1 and s.draws == 1 and not s.state._creatingHero)
end

-- 选人先返回 HasSelectedHero，实体在建筑创建之后才到达。
local late = setup()
late.chosen = true
late.change(active)
local commander = hero()
assert(not late.state.Lib.owner and late.state.Lib.grants == 1)
late.state.Pig = invalid
late.spawn(commander)
assert(late.state.Lib.owner == commander and late.state.Lib.grants == 2)
assert(late.state.Banner.owner == commander and late.state.Banner.grants == 2)

local retry = setup()
retry.result = invalid
retry.reconnect()
retry.finish()
assert(not retry.state._creatingHero and not retry.state.Hero)
retry.result = hero()
retry.reconnect()
retry.finish()
assert(retry.creates == 2 and retry.state.Hero == retry.result and retry.result.grants == 1)

local finished = setup()
finished.phase = 11
finished.reconnect()
assert(finished.draws == 0 and not finished.pending and finished.state.Hero == nil)

-- 预载可能跨过结算边界。既不能新发英雄，也不能补授权限。
for _, phase in ipairs({11, 12}) do
    for _, existing in ipairs({false, true}) do
        local s = setup()
        s.result = hero()
        s.reconnect()
        assert(s.pending and s.state._creatingHero)
        s.phase = phase
        if existing then s.selected = s.result end
        s.finish()
        assert(not s.state._creatingHero and s.state.Hero == nil)
        assert(s.creates == 0 and s.result.grants == 0, "commander granted after postgame")
    end
end

print("Commander selection, reconnect and deferred creation passed")
