-- Lua 5.3. Compare observable writes against the map before the allocation changes.
-- Pass --benchmark for optional timings. No performance threshold depends on machine speed.
assert(
    not arg[1] or (arg[1] == "--benchmark" and not arg[2]),
    "Usage: lua scripts/tests/nettable-sync.lua [--benchmark]"
)
local path = "game/dota_addons/wangzhetest/scripts/vscripts/core/nettable_sync.lua"
local pipe = assert(io.popen("git show baa6c70:" .. path))
local baseline = pipe:read("*a")
assert(pipe:close() and #baseline > 0, "This comparison requires commit baa6c70")

local function original(env) assert(load(baseline, "@baa6c70:" .. path, "t", env))() end
local function candidate(env) assert(loadfile(path, "t", env))() end

local function same(a, b, where)
    if a == b then return end
    if type(a) ~= "table" or type(b) ~= "table" then
        error(("%s: expected %s (%s), got %s (%s)"):format(where, tostring(a), type(a), tostring(b), type(b)))
    end
    for k, v in pairs(a) do
        same(v, b[k], where .. "." .. tostring(k))
    end
    for k in pairs(b) do
        assert(a[k] ~= nil, where .. ": unexpected key " .. tostring(k))
    end
end

local function copy(a)
    if type(a) ~= "table" then return a end
    local t = {}
    for k, v in pairs(a) do
        t[k] = copy(v)
    end
    return t
end

local function world(loadSync, trace)
    local e = setmetatable({
        DOTA_TEAM_GOODGUYS = 2, DOTA_TEAM_BADGUYS = 3, PlayerS = {}, AllPlayers = {},
        gameTime = 532.75, round = 7, server = true, GameRules = {LeftLife = 2, RightLife = 3},
        CustomNetTables = {}, PlayerCalc = {}, PlayerResource = {}, gold = {}, team = {},
        writes = {}, held = {}, sent = 0, reads = 0
    }, {__index = _G})
    e._G = e
    local function read(value)
        e.reads = e.reads + 1
        return value
    end
    function e.GameRules:GetGameTime() return read(e.gameTime) end
    function e.GetRound() return read(e.round) end
    function e.IsServer() return read(e.server) end
    function e.IsValidEntity(entity) return read(entity and entity.valid) end
    function e.PlayerCalc:GetPlayerIDByPosition(pos) return read(e.PlayerS[pos].playerid) end
    function e.PlayerResource:GetGold(id) return read(e.gold[id]) end
    function e.PlayerResource:GetTeam(id) return read(e.team[id]) end
    function e.CustomNetTables:SetTableValue(name, key, row)
        e.sent = e.sent + 1
        if not trace then return end
        local payload = copy(row)
        e.writes[#e.writes + 1] = { name, key, payload }
        -- The engine may retain payloads while matching clients receive updates.
        if e.playersSync then e.held[#e.held + 1] = { row, payload, name .. "." .. key } end
        if e.afterSend then e.afterSend(name, key, row) end
    end
    function e.king(id)
        local king = { valid = true, id = id, attackdamagelevel = id, healthlevel = 3, healthregenlevel = 5 }
        function king:GetContext(key) return read(self[key]) end
        function king:GetEntityIndex() return read(self.id) end
        return king
    end
    e.king_left = e.king(20)
    e.king_right = e.king(41)
    function e.join(position, id)
        local hero = { valid = true, items = {} }
        function hero:GetItemInSlot(slot) return read(self.items[slot]) end
        for _, slot in ipairs({ 0, 3, 5, 6 }) do
            local item = { cost = id * 100 + slot * 5 }
            function item:GetCost() return read(self.cost) end
            hero.items[slot] = item
        end
        e.PlayerS[position] = {
            playerid = id, Hero = hero, Lumber = 15 * id + 200, FarmerNum = 3, Tech = 4,
            BaseIncome = 120, Income = 15, Score = 90 * id, CurFood = 11, FullFood = 48,
            ranking_level = id + 1, ranking_appellation = id + 5, ranking_score = 2500 - id,
            ranking_rank = id + 37, ADLevel = 2, HLevel = 3, HRLevel = 4
        }
        e.AllPlayers[#e.AllPlayers + 1] = position
        e.gold[id] = id * 200 + 100
        e.team[id] = position <= 4 and 2 or 3
    end
    function e.reload() loadSync(e) end
    e.reload()
    return e
end

-- Compare return values, rows and their order. A different number of reads is allowed.
local function differential()
    local ref, curr = world(original, true), world(candidate, true)
    local n = 0
    local function step(label, action)
        n = n + 1
        ref.writes = {}
        curr.writes = {}
        local a, b = action(ref, ref.NetTableSync), action(curr, curr.NetTableSync)
        same(a, b, label .. ".return")
        same(ref.writes, curr.writes, label .. ".writes")
        same(ref.NetTableSync._cache, curr.NetTableSync._cache, label .. "._cache")
        for k, p in pairs(ref.PlayerS) do
            same(p.Arms, curr.PlayerS[k].Arms, label .. ".Arms")
            same(p.Gold, curr.PlayerS[k].Gold, label .. ".Gold")
        end
        return #ref.writes
    end
    local function sync(label, setup, expect)
        local writes = step(label, function(e, s)
            if setup then setup(e, s) end
            e.playersSync = true
            s:SyncPlayers()
            e.playersSync = false
        end)
        if expect then same(expect, writes, label .. ".expectedWrites") end
    end
    sync("not server", function(e) e.server = false end, 0)
    sync("no roster", function(e)
        e.server = true
        e.AllPlayers = nil
    end, 0)
    sync("no kings", function(e)
        e.king_left = nil
        e.king_right = nil
        e.AllPlayers = { 1 }
    end, 1)
    sync("no player records", nil, 0)
    sync("one king", function(e)
        e.king_left = e.king(5)
        e.AllPlayers = {}
        e.join(1, 0)
    end, 3)
    sync("1v1", function(e)
        e.king_right = e.king(6)
        e.join(5, 8)
    end, 3)
    sync("unchanged", nil, 0)
    sync("enemy reveal", function(e) e.round = 8 end, 1)
    same(1, curr.writes[1][3].showtoother, "round 8")
    sync("2v2", function(e)
        e.join(2, 3)
        e.join(6, 2)
    end, 4)
    sync("3v3 unordered", function(e)
        e.join(7, 5)
        e.join(3, 4)
    end, 4)
    sync("no changes with six players", nil, 0)
    sync("king upgraded", function(e) e.king_right.attackdamagelevel = 17 end, 3)
    sync("three life fields", function(e)
        e.GameRules.LeftLife = 0
        e.GameRules.RightLife = nil
        e.king_left.id = nil
    end, 1)
    sync("king invalidated", function(e) e.king_left.valid = false end, 4)
    sync("king respawn", function(e)
        e.king_left = e.king(3)
        e.king_left.healthregenlevel = nil
    end, 4)
    sync("gold only", function(e) e.gold[3] = 199 end, 1)
    sync("backpack excluded", function(e) e.PlayerS[1].Hero.items[6].cost = 777 end, 0)
    sync("slot cost changed", function(e) e.PlayerS[1].Hero.items[5].cost = 546 end, 1)
    sync("hero invalid uses last Arms", function(e) e.PlayerS[1].Hero.valid = false end, 0)
    sync("zero and missing values", function(e)
        e.PlayerS[2] = { playerid = 3 }
        e.team[3] = nil
        e.gold[3] = nil
    end, 2)
    sync("no team", nil, 0)
    sync("team restored", function(e) e.team[3] = 2 end, 2)
    sync("player ID missing", function(e) e.PlayerS[2].playerid = nil end, 2)
    sync("player ID restored with existing cache", function(e) e.PlayerS[2].playerid = 3 end, 1)
    sync("same income sum", function(e)
        e.PlayerS[1].Income = 5
        e.PlayerS[1].BaseIncome = 130
    end, 1)
    sync("false defaults", function(e)
        e.PlayerS[1].Income = false
        e.PlayerS[1].BaseIncome = false
        e.PlayerS[2].FarmerNum = false
        e.PlayerS[2].ranking_level = false
        e.PlayerS[2].ranking_appellation = false
    end, 2)
    sync("missing roster entry", function(e) e.PlayerS[2] = nil end, 0)
    sync("reconnect and reset", function(e, s)
        s:ResetCache()
        e.AllPlayers = { 1, 5, 7, 3, 6 }
        e.join(2, 3)
    end, 13)
    sync("slot move", function(e)
        e.PlayerS[2], e.PlayerS[3] = e.PlayerS[3], e.PlayerS[2]
    end, 2)
    sync("same frame after move", nil, 0)
    -- A nested sync must not borrow a row still owned by the outer call or alias its cache.
    local function reenter(e, expectedTable, expectedKey, change)
        e.afterSend = function(name, key, row)
            e.afterSend = nil
            assert(name == expectedTable and key == expectedKey, "unexpected re-entry at " .. name .. "." .. key)
            row.extra = "engine"
            assert(not e.NetTableSync._cache[name][key].extra, "outgoing row aliases cache for " .. name .. "." .. key)
            row.extra = nil
            change()
            e.NetTableSync:SyncPlayers()
        end
    end
    sync("nested player callback", function(e)
        e.gold[0] = 6020
        reenter(e, "player_state", "p_0", function() e.PlayerS[1].Tech = e.PlayerS[1].Tech + 1 end)
    end)
    sync("nested meta callback", function(e)
        e.GameRules.RightLife = 7
        reenter(e, "scoreboard", "meta", function() e.GameRules.LeftLife = 15 end)
    end)
    sync("nested scoreboard callback", function(e)
        e.PlayerS[1].ADLevel = 11
        reenter(e, "scoreboard", "pos_1", function() e.PlayerS[1].HRLevel = 15 end)
    end)
    step("reload", function(e) e.reload() end)
    sync("hot reload preserves cache", nil, 0)
    step("round defaults", function(e, s) s:SyncRound(nil, nil, nil) end)
    step("round defaults unchanged", function(e, s) s:SyncRound() end)
    step("zero times", function(e, s) s:SyncRound(0, 0, 0) end)
    step("fractional times", function(e, s) s:SyncRound(12, 150.333, 38) end)
    step("catalog", function(e, s)
        e.catalog = {
            boss = {lumber_cost = 58, max_level = 20},
            units = {{stock = 1, next = 0}, {stock = 0, next = 61}}
        }
        return s:Set("crystal_shop", "catalog", e.catalog)
    end)
    step("catalog equal clone", function(e, s) return s:Set("crystal_shop", "catalog", copy(e.catalog)) end)
    step("catalog nested edit", function(e, s)
        e.catalog.units[1].stock = 0
        return s:Set("crystal_shop", "catalog", e.catalog)
    end)
    step("catalog nested removal", function(e, s)
        e.catalog.boss.max_level = nil
        return s:Set("crystal_shop", "catalog", e.catalog)
    end)
    step("catalog nested false + add", function(e, s)
        e.catalog.boss.max_level = false
        e.catalog.units[3] = {}
        return s:Set("crystal_shop", "catalog", e.catalog)
    end)
    step("stale extra key", function(e, s)
        local row = copy(s._cache.scoreboard.pos_1)
        row.unexpected = true
        return s:Set("scoreboard", "pos_1", row)
    end)
    sync("recover schema", nil, 1)
    for i, v in ipairs({ false, false, 0, 0, true, true, "text", {}, { {} }, { {} } }) do
        step("generic payload " .. i, function(e, s) return s:Set("misc", "a", v) end)
    end
    step("remove", function(e, s) return s:Set("misc", "a", nil) end)
    -- Identical mutations in both worlds, independent of the machine RNG.
    local seed = 93148
    local function rnd(max)
        seed = seed * 16807 % 2147483647
        return 1 + seed % max
    end
    local fields = {
        "Lumber", "FarmerNum", "Tech", "BaseIncome", "Income", "Score", "CurFood", "FullFood",
        "ranking_level", "ranking_appellation", "ranking_score", "ranking_rank", "ADLevel", "HLevel", "HRLevel"
    }
    for i = 1, 1000 do
        local mode, index, field, value = rnd(13), rnd(6), fields[rnd(#fields)], rnd(60000) - 2000
        sync("mutation " .. i, function(e, s)
            local ps = e.PlayerS[e.AllPlayers[index]]
            local id = ps.playerid
            if mode == 1 then ps[field] = nil
            elseif mode == 2 then e.round = value % 15
            elseif mode == 3 then e.gold[id] = value / 2
            elseif mode == 4 then e.team[id] = value % 2 + 2
            elseif mode == 5 then e.king_right.valid = not e.king_right.valid
            elseif mode == 6 then ps.Hero.valid = not ps.Hero.valid
            elseif mode == 7 then e.king_left.healthlevel = value % 20
            elseif mode == 8 then ps.Hero.items[3].cost = value
            elseif mode == 9 then e.GameRules.RightLife = value % 4
            elseif mode == 10 then ps[field] = value
            elseif mode == 11 then ps[field] = 0
            elseif mode == 12 and i % 19 == 0 then s:ResetCache()
            end
        end)
    end
    for i, record in ipairs(curr.held) do
        same(record[2], record[1], "payload retained " .. record[3] .. " #" .. i)
    end
    print(("PASS NetTableSync: %d paired operations, %d engine reads, %d net writes, %d retained player payloads"):
        format(n, curr.reads, curr.sent, #curr.held))
end

local ticks = 2000
local function bench(loadSync, mode)
    local e = world(loadSync, false)
    for id, pos in ipairs({ 1, 2, 3, 5, 6, 7 }) do
        e.join(pos, id - 1)
    end
    local s = e.NetTableSync
    for i = 1, 8 do
        s:SyncPlayers()
    end
    e.sent, e.reads = 0, 0
    collectgarbage("collect")
    collectgarbage("stop")
    local mem = collectgarbage("count")
    local start = os.clock()
    for i = 1, ticks do
        if mode == "mixed" then
            e.gold[0] = i
            if i % 14 == 0 then
                for _, ps in pairs(e.PlayerS) do
                    ps.Lumber = i
                end
            end
            if i % 76 == 0 then
                for _, ps in pairs(e.PlayerS) do
                    ps.Score = i
                end
            end
        elseif mode == "all_dirty" then
            e.GameRules.LeftLife = i
            for _, ps in pairs(e.PlayerS) do
                ps.Score = i
            end
        end
        s:SyncPlayers()
    end
    local seconds = os.clock() - start
    local heap = collectgarbage("count") - mem
    collectgarbage("restart")
    return seconds * 1000000 / ticks, heap * 1024 / ticks, e.reads, e.sent
end

local function median(samples)
    table.sort(samples)
    return samples[(#samples + 1) // 2]
end

local function benchmark()
    print(("Offline %s, GC paused, 6 players, %d ticks, median of 5 alternating runs"):format(_VERSION, ticks))
    for _, mode in ipairs({"idle", "mixed", "all_dirty"}) do
        local old = {load = original, times = {}, heaps = {}}
        local new = {load = candidate, times = {}, heaps = {}}
        local first, second = old, new
        for trial = 1, 5 do
            for _, series in ipairs({first, second}) do
                series.times[trial], series.heaps[trial], series.reads, series.writes = bench(series.load, mode)
            end
            same(old.writes, new.writes, mode .. ".write_count")
            first, second = second, first
        end
        local format = "%-10s %6.1f -> %6.1f us/tick, %8.1f -> %8.1f heap bytes/tick, %d -> %d reads, %d writes"
        print(format:format(mode, median(old.times), median(new.times), median(old.heaps), median(new.heaps),
            old.reads, new.reads, new.writes))
    end
end

differential()
if arg[1] == "--benchmark" then benchmark() end
