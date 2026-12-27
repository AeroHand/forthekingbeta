-- Lua 5.3+. From the repository root: lua scripts/tests/round-thinker.lua
-- Run the actual old/new entry points in isolated environments with the same engine events.
local root = "game/dota_addons/wangzhetest/scripts/vscripts/"
local pipe = assert(io.popen("git show baa6c70:" .. root .. "RoundThinker.lua"))
local baseline = pipe:read("*a")
assert(pipe:close(), "The comparison requires commit baa6c70")

local function simulate(old, scenario, initialWave, frames)
    local env = setmetatable({
        DOTA_TEAM_GOODGUYS = 2, DOTA_TEAM_BADGUYS = 3, DOTA_UNIT_ORDER_ATTACK_MOVE = 4,
        DOTA_GAMERULES_STATE_POST_GAME = 11,
        king_left = "left", king_right = "right", AllPlayers = scenario.positions, PlayerS = {},
        PlayerCalc = {}, PlayerResource = {}, GameRules = {}, Entities = {}, AbilityManager = {}, UnitManager = {}
    }, {__index = _G})
    env._G = env
    local log, gold, teams, queue = {}, {}, {}, {}
    local chargeSet, guardSet = {}, {}
    local stepCharges, stepGuards = 0, 0
    local now, serials, guards, seed = 0, {}, 0, 7
    local reads = {name = 0, pid = 0, team = 0, gold = 0}
    local function record(...)
        local args = {}
        for i = 1, select("#", ...) do args[i] = tostring(select(i, ...)) end
        local line = table.concat(args, "|")
        local tag = args[1]
        if tag == "charge" then
            -- Compare spawned building IDs as a multiset; symmetric interleaving reorders pseudo-random seed steps.
            chargeSet[#chargeSet + 1] = "charge|" .. (args[2] or "")
            stepCharges = stepCharges + 1
            return
        end
        if tag == "guard" then
            -- Normalize interleaved spawn ID so multiset checks exact wave guards regardless of batch order.
            local norm = {}
            for i = 3, #args do norm[#norm + 1] = args[i] end
            guardSet[#guardSet + 1] = "guard|" .. table.concat(norm, "|")
            stepGuards = stepGuards + 1
            return
        end
        if tag == "combat" or tag == "min" or tag == "max" or tag == "hp" or tag == "modifier" then
            guardSet[#guardSet + 1] = tag .. "|" .. (args[3] or "") .. "|" .. (args[4] or "") .. "|" .. (args[5] or "")
            return
        end
        if tag == "timer" and args[3] and args[3]:match("^order_later") then
            guardSet[#guardSet + 1] = "order_later|" .. (args[4] or "")
            return
        end
        if tag == "think" and args[2] and args[2]:match("^order_later") then
            guardSet[#guardSet + 1] = "think_order_later|" .. (args[3] or "")
            return
        end
        if tag == "order" and (args[6] == "4160,22.8232,265" or args[6] == "-4172.98,22.8232,265") then
            guardSet[#guardSet + 1] = "guard_order|" .. (args[3] or "") .. "|" .. (args[6] or "") .. "|" .. (args[7] or "")
            return
        end
        if tag == "timer" and args[3] and args[3]:match("^WaveDeploy") then
            return
        end
        if tag == "think" and args[2] and args[2]:match("^WaveDeploy") then
            return
        end
        log[#log + 1] = line
    end
    local vector = {}
    function env.Vector(x, y, z) return setmetatable({x = x, y = y, z = z}, vector) end
    function vector.__add(a, b) return env.Vector(a.x + b.x, a.y + b.y, a.z + b.z) end
    function vector.__tostring(v) return v.x .. "," .. v.y .. "," .. v.z end
    function env.DoUniqueString(tag)
        serials[tag] = (serials[tag] or 0) + 1
        return tag .. serials[tag]
    end
    function env.GameRules:GetGameTime() return now end
    function env.GameRules:IsGamePaused() return false end
    function env.GameRules:State_Get() return 10 end
    function env.GameRules:GetGameModeEntity() return self end
    function env.GameRules:SetContextThink(key, fn, delay)
        local hire = key:match("^HireUnit")
        if hire then assert(delay == (old and 0 or 1)) end
        record("timer", self.id, key, hire and 1 or delay, now)
        queue[#queue + 1] = {key = key, fn = fn, at = now + delay, deployAt = hire and now + 1}
    end
    function env.PlayerCalc:GetPlayerIDByPosition(pos)
        reads.pid = reads.pid + 1
        return env.PlayerS[pos].playerid
    end
    function env.PlayerResource:GetGold(id)
        reads.gold = reads.gold + 1
        return gold[id]
    end
    env.PlayerResource.GetUnreliableGold = env.PlayerResource.GetGold
    function env.PlayerResource:GetTeam(id)
        reads.team = reads.team + 1
        return teams[id]
    end
    function env.PlayerResource:SetGold(id, value, reliable)
        record("gold", id, value, reliable)
        gold[id] = math.min(997, value) -- force abandoned-player redistribution to read the credited amount
    end
    function env.PopupHealing(unit, value) record("heal", unit.id, value) end
    function env.PopupGoldGain(unit, value) record("popup", unit.id, value) end
    function env.EmitGlobalSound(name) record("sound", name) end
    function env.AbilityManager:AddAndSet(unit, name) record("skill", unit, name) end
    function env.UnitManager:CreateUnitByBuilding(build)
        seed = seed * 13 % 97
        record("charge", build.id, seed)
    end
    function env.CreateAandDSystem(unit, a, d) record("combat", unit.id, a, d) end
    function env.FindClearSpaceForUnit(unit, point, clear) record("move", unit.id, point, clear) end
    function env.ExecuteOrderFromTable(o)
        record("order", o.UnitIndex, o.OrderType, o.TargetIndex, o.AbilityIndex, o.Position, o.Queue)
    end
    local function snapshot()
        for _, pos in pairs(env.AllPlayers) do
            local ps = env.PlayerS[pos]
            record("state", pos, gold[ps.playerid], ps.Lumber, ps.BaseIncome, ps.Income,
                ps.MVP_TotalGold, ps.MVP_TotalLumer, #ps.NewBuild, #ps.NewHire)
        end
    end
    if not scenario.noSync then
        env.NetTableSync = {
            SyncPlayers = function() record("players", env.GetRound()); snapshot() end,
            SyncRound = function(_, wave, time, period) record("round", wave, time, period); snapshot() end
        }
    end

    local unit = {SetContextThink = env.GameRules.SetContextThink}
    local function entity(id, params)
        params = params or {}
        params.id = id
        return setmetatable(params, {__index = unit})
    end
    function env.IsValidEntity(u) return u and not u.invalid end
    function unit:IsAlive() return not self.dead end
    function unit:entindex() return self.id end
    function unit:GetContext(key) assert(key == "Score"); return 101 end
    function unit:SetContextNum(...) record("sale", self.id, ...) end
    function unit:GetItemInSlot(i)
        if i == 0 or i == 3 or i >= 5 then
            return {
                GetName = function() return i == 3 and "other" or "item_Sale_Build" end,
                SetLevel = function(_, level) record("item", self.id, i, level) end
            }
        end
    end
    function unit:GetUnitName() reads.name = reads.name + 1; return self.name or "soldier" end
    function unit:GetPlayerOwnerID() return self.owner end
    function unit:HasAbility(name) assert(name == "build_base"); return not self.dummy end
    function unit:RemoveAbility(name) record("remove", self.id, name) end
    function unit:RemoveModifierByName(name) record("unfreeze", self.id, name) end
    function unit:SetBaseDamageMin(v) record("min", self.id, v) end
    function unit:SetBaseDamageMax(v) record("max", self.id, v) end
    function unit:SetBaseMaxHealth(v) record("hp", self.id, v) end
    function unit:AddNewModifier(caster, ability, name, options)
        record("modifier", self.id, caster, ability, name, options.duration)
    end
    function env.CreateUnitByName(...)
        guards = guards + 1
        record("guard", guards, ...)
        return entity(guards)
    end
    function env.Entities:FindAllByClassnameWithin(class, point, range)
        record("query", class, point, range)
        return point.buildings
    end

    for _, pos in pairs(env.AllPlayers) do
        local pid = 10 - pos
        teams[pid] = pos <= 4 and 2 or 3
        gold[pid] = pos == 1 and 990 or 500 + pos
        local origin = env.Vector(pos <= 4 and -4100 + 600 * pos or 6600 - 600 * pos, pos, 20)
        local build = entity("own" .. pos, {owner = pid})
        local invalid = entity("invalid", {invalid = true})
        local dead = entity("dead", {dead = true})
        origin.buildings = {
            invalid, dead, entity("first" .. pos, {owner = pid}),
            entity("Q3", {owner = pid, name = "npc_unit_Q3_2z"}),
            entity("R8a", {owner = pid, name = "npc_unit_R8_00_RT"}),
            entity("R8b", {owner = pid, name = "npc_unit_R8_10_RT"}),
            entity("base", {owner = pid, dummy = true}), entity("other", {owner = pid + 1}), build
        }
        env.PlayerS[pos] = {
            playerid = pid, Hero = pos == 4 and invalid or entity("hero" .. pos), StartPoint = origin,
            NewBuild = {invalid, entity("selling", {_selling = true}), dead, build},
            NewHire = pos % 2 == 0 and {} or {entity("hire" .. pos)},
            Lumber = 41 + pos, MVP_TotalLumer = 1, Tech = pos % 3, FarmerNum = pos % 2,
            Farmer = {entity("worker" .. pos)}, BaseIncome = 101, Income = pos % 3,
            MVP_TotalGold = 0, Abandon = scenario.abandoned[pos]
        }
        if pos == 8 then env.PlayerS[pos].Tech = nil end
        if scenario.empty then
            local ps = env.PlayerS[pos]
            ps.Farmer, ps.NewBuild, ps.NewHire, origin.buildings = {}, {}, {}, {}
        end
    end

    function env.require(module)
        return assert(loadfile(root .. module .. ".lua", "t", env))()
    end
    if old then assert(load(baseline, "original", "t", env))()
    else assert(loadfile(root .. "systems/round_thinker.lua", "t", env))() end
    record("init", env.GetRound(), env.RoundThinker_Period, env.RoundThinker_i, env.RoundThinker_next,
        env.RoundThinker_lumber_i, env.RoundThinker_Last_time1, env.RoundThinker_Last_time2)
    env.RoundThinker_wave = initialWave
    if scenario.period then env.RoundThinker_Period = scenario.period end
    env.SetLastTime(1, 1)
    env.SetLastTime(0, 2)
    env.SetLastTime(777, 3)
    for _, frame in ipairs(frames) do
        now = frame + 11.5 -- delayed hires use GameRules time, not the caller's timestamp
        local before = env.GetRound()
        stepCharges, stepGuards = 0, 0
        env.RoundThinker(frame)
        if not old then
            assert(stepCharges <= 8 and stepGuards <= 6,
                ("tick 0 exceeded batch cap: %d/%d"):format(stepCharges, stepGuards))
        end
        if before ~= env.GetRound() then
            -- The portal is captured now, but the hire queue can change before deployment.
            for _, pos in pairs(env.AllPlayers) do
                local ps = env.PlayerS[pos]
                local portal = ps.StartPoint
                ps.StartPoint = env.Vector(portal.x + 1, portal.y + 10, portal.z)
                ps.StartPoint.buildings = portal.buildings
                if pos % 2 == 0 then ps.NewHire = {} end
                if not scenario.empty and pos % 3 ~= 0 then table.insert(ps.NewHire, entity("late" .. pos)) end
            end
        end
        -- Drain staggered WaveDeploy and guard order_later callbacks within the wave window.
        local waveSavedNow = now
        while true do
            local waveTaskIdx
            for idx, task in ipairs(queue) do
                if task.key:match("^WaveDeploy") or task.key:match("^order_later") then
                    waveTaskIdx = idx
                    break
                end
            end
            if not waveTaskIdx then break end
            local task = table.remove(queue, waveTaskIdx)
            now = task.at
            if task.key:match("^WaveDeploy") then
                stepCharges, stepGuards = 0, 0
                local delay = task.fn()
                assert(stepCharges <= 8 and stepGuards <= 6,
                    ("WaveDeploy exceeded batch cap: %d/%d"):format(stepCharges, stepGuards))
                if delay ~= nil then
                    queue[#queue + 1] = {key = task.key, fn = task.fn, at = now + delay}
                end
            else
                assert(task.fn() == nil)
            end
        end
        now = waveSavedNow
        local due = queue
        queue = {}
        for _, task in ipairs(due) do
            if now < task.at then
                queue[#queue + 1] = task
            else
                local delay = task.fn()
                if task.deployAt then reads.hireWakes = (reads.hireWakes or 0) + 1 end
                if delay ~= nil then
                    -- 只有基线的逐帧空轮询允许在一秒前返回。出发帧及所有可见效果仍逐条比较。
                    assert(old and delay == 0 and task.deployAt and now < task.deployAt)
                    queue[#queue + 1] = task
                else
                    assert(not task.deployAt or now >= task.deployAt)
                    record("think", task.key, delay)
                end
            end
        end
        record("frame", frame, env.GetRound(), env.RoundThinker_Last_time1, env.RoundThinker_Last_time2, #queue)
        snapshot()
    end
    assert(#queue == 0, "pending hire or guard after final frame")
    table.sort(chargeSet)
    table.sort(guardSet)
    return log, reads, chargeSet, guardSet
end

local scenarios = {
    {positions = {}, abandoned = {}},
    {positions = {1}, abandoned = {[1] = true}, noSync = true},
    {positions = {5, 1}, abandoned = {[1] = true}},
    {positions = {5, 1, 2, 6}, abandoned = {[1] = true, [5] = true}},
    {positions = {4, 2, 1, 5, 8, 7}, abandoned = {[1] = true, [7] = true}},
    {positions = {4, 2, 1, 5, 8, 7, 3, 6}, abandoned = {[4] = true, [8] = true, [7] = true}},
    {positions = {1, 2, 5, 6}, abandoned = {[1] = true, [2] = true, [5] = true, [6] = true}},
    {positions = {[1] = 2, [3] = 3, [7] = 8}, abandoned = {[2] = true}, empty = true}
}

local cases, events, totals = 0, 0, {}
local function compare(index, wave, frames)
    local expected, before, expCharges, expGuards = simulate(true, scenarios[index], wave - 1, frames)
    local actual, after, actCharges, actGuards = simulate(false, scenarios[index], wave - 1, frames)
    for i = 1, math.max(#expected, #actual) do
        if expected[i] ~= actual[i] then
            error(("scenario %d wave %d event %d: %s != %s"):format(index, wave, i,
                tostring(expected[i]), tostring(actual[i])))
        end
    end
    assert(#expCharges == #actCharges, ("scenario %d wave %d charge count mismatch: %d != %d"):format(index, wave, #expCharges, #actCharges))
    for i = 1, #expCharges do
        assert(expCharges[i] == actCharges[i], ("scenario %d wave %d charge %d: %s != %s"):format(index, wave, i, expCharges[i], actCharges[i]))
    end
    assert(#expGuards == #actGuards, ("scenario %d wave %d guard count mismatch: %d != %d"):format(index, wave, #expGuards, #actGuards))
    for i = 1, #expGuards do
        assert(expGuards[i] == actGuards[i], ("scenario %d wave %d guard %d: %s != %s"):format(index, wave, i, expGuards[i], actGuards[i]))
    end
    for key, n in pairs(before) do
        local counts = totals[key] or {0, 0}
        totals[key] = counts
        counts[1], counts[2] = counts[1] + n, counts[2] + after[key]
    end
    cases, events = cases + 1, events + #expected
end

for index = 1, #scenarios do
    for _, wave in ipairs({1, 9, 10, 11, 19, 20, 21, 29, 30, 31, 39, 40, 41, 49, 50, 51,
        59, 60, 61, 69, 70, 71, 80, 90, 99, 100, 101, 102}) do
        compare(index, wave, {38.99, 39, 39.5, 39.999, 40})
    end
    -- Simultaneous collection and wave, then a large clock jump without catch-up.
    compare(index, 9, {0, 6.99, 7, 14, 39, 39.2, 40, 46, 76.99, 77, 78, 200, 201})
end
table.insert(scenarios, {positions = {1, 2, 5, 6}, abandoned = {[1] = true}, period = 5})
compare(#scenarios, 99, {5.99, 6, 6.999, 7, 10.99, 11, 12, 16, 17})
print(("PASS RoundThinker vs baa6c70: %d cases, %d effects and snapshots"):format(cases, events))
for _, key in ipairs({"name", "pid", "team", "gold", "hireWakes"}) do
    local counts = totals[key]
    assert(counts[2] <= counts[1], "more engine reads for " .. key)
    print(("  %s reads: %d -> %d"):format(key, counts[1], counts[2]))
end
assert(totals.hireWakes[2] < totals.hireWakes[1])
