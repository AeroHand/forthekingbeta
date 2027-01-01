-- 在热载入前已有 Unit/Hire 数组的对局里，旧兵和已出发的雇佣兵都不应累积。
local root = "game/dota_addons/wangzhetest/scripts/vscripts/"
local function noop() end
local env = setmetatable({
    DOTA_TEAM_GOODGUYS = 2, DOTA_TEAM_BADGUYS = 3, DOTA_UNIT_ORDER_ATTACK_MOVE = 4,
    DOTA_GAMERULES_STATE_POST_GAME = 11,
    IsValidEntity = function(u) return u and not u.removed end,
    PlayerS = {}, PlayerResource = {}, PlayerCalc = {}, Entities = {}, GameRules = {},
    CreateAandDSystem = noop, EmitGlobalSound = noop, AddLabel = noop,
    DoUniqueString = function(name) return name end, RandomInt = function() return 1 end,
}, {__index = _G})
env._G = env
function env.require(name)
    return assert(loadfile(root .. name .. ".lua", "t", env))()
end
env.require("systems/unit_abilities")
env.require("systems/unit_spawn")
local deployment = env.require("systems/round_deployment")
local function vector(x)
    return setmetatable({x = x}, {__add = function(a, b) return vector(a.x + b.x) end})
end
env.Vector = vector
env.RandomVector = function() return vector(0) end
for pos = 1, 8 do
    env.PlayerS[pos] = {Hero = {HasItemInInventory = noop}, NewHire = {}, Unit = {}, Hire = {}}
end
local nextFrame, orders, now, serial, phase = {}, {}, 0, 0, 10
local function schedule(_, key, fn, delay)
    assert(delay == (key == "HireUnit" and 1 or 0))
    table.insert(nextFrame, fn)
end
local function flush()
    for _, fn in ipairs(nextFrame) do assert(fn() == nil) end
    nextFrame = {}
end
env.GameRules.SetContextThink = schedule
function env.GameRules:IsGamePaused() return self.paused end
function env.GameRules:GetGameTime() return now end
function env.GameRules:State_Get() return phase end
function env.GameRules:GetGameModeEntity() return self end
function env.Entities:FindAllByClassnameWithin() return {} end
function env.PlayerResource:GetTeam(pid) return pid == 0 and 2 or 3 end
function env.PlayerCalc:GetPlayerPositionByID(pid)
    if pid == 0 then return 1 end
    if pid == 7 then return 5 end
end
function env.ExecuteOrderFromTable(order)
    assert(order.OrderType == 4 and not orders[order.UnitIndex])
    orders[order.UnitIndex] = order.Position.x
end
local unit = {SetContextThink = schedule, AddNewModifier = noop, SetControllableByPlayer = noop,
    HasAbility = noop, AddAbility = noop, RemoveAbility = noop, RemoveModifierByName = noop}
function unit:entindex() return self.id end
function unit:IsAlive() return not self.dead end
function unit:GetAbsOrigin() return self.origin end
function unit:GetUnitName() return self.name end
function unit:GetPlayerOwnerID() return self.pid end
function unit:FindAbilityByName() return {SetLevel = noop} end
function unit:SetOwner(hero) self.owner = hero end
function env.CreateUnitByName(name, origin)
    serial = serial + 1
    return setmetatable({name = name, origin = origin, id = serial}, {__index = unit})
end
function env.FindClearSpaceForUnit(u, portal)
    assert(env.IsValidEntity(u) and u:IsAlive() and phase == 10, "invalid deployment")
    u.origin = portal
end
local manager = env.UnitManager
local function wave(pid, position, direction)
    local lane = position + 1
    local portal = vector(-4000 * direction)
    local base = env.CreateUnitByName("npc_unit_Q1_10_BZ", portal)
    base.pid = pid
    function env.Entities:FindByName(_, name)
        assert(name == "hire_" .. lane or name == (direction == 1 and "l_portal1" or "r_portal1"))
        return base
    end
    local owner, target = env.PlayerS[position], env.PlayerS[lane]
    local soldier = manager:CreateUnitByBuilding(base)
    local summon = manager:SummonUnit(base, env.CreateUnitByName("npc_unit_Q1_10_BZ", portal))
    local general = manager:CreateGeneral(pid, "general_1")
    local hire = manager:HireUnit(pid, "item_hire_1", lane)
    assert(not next(orders) and #target.NewHire == 0)
    flush()
    assert(orders[soldier.id] == 4500 * direction and orders[summon.id] == 5120 * direction)
    assert(orders[general.id] == 4500 * direction and not orders[hire.id])
    assert(#owner.NewHire == 0 and target.NewHire[1] == hire and hire.owner == owner.Hero)
    deployment.forPlayer(lane, pid, portal)
    now = now + 1
    flush()
    assert(orders[hire.id] == 4500 * direction and #target.NewHire == 0)
    orders = {}
end
for _ = 1, 100 do
    wave(0, 1, 1)
    wave(7, 5, -1)
end
for _, player in ipairs(env.PlayerS) do
    assert(#player.Unit == 0 and #player.Hire == 0, "expired units retained by player state")
end
print("PASS spawn queues: 100 waves, two teams, cross-lane hire delivery, no historical Unit/Hire entries")

-- 队首失效不能阻塞同队列中的有效单位。回调只属于注册时的玩家和对局。
local function delayedHire(change)
    local player = env.PlayerS[2]
    local hire = env.CreateUnitByName("npc_hire_1_BS", vector(0))
    player.NewHire = {{removed = true}, {dead = true, IsAlive = unit.IsAlive}, hire}
    deployment.forPlayer(2, 1, vector(-4000))
    if change == "replaced" then env.PlayerS[2] = {NewHire = {hire}} end
    if change == "ended" then phase = 11 end
    now = now + 1
    flush()
    if change then
        assert(not orders[hire.id] and #env.PlayerS[2].NewHire > 0)
    else
        assert(orders[hire.id] == 4500 and #player.NewHire == 0)
    end
    env.PlayerS[2], phase, orders = player, 10, {}
end
delayedHire()
delayedHire("replaced")
delayedHire("ended")
print("PASS delayed hires: stale, dead, replaced and postgame")
-- 模拟暂停、早唤醒和临近出发才入队的兵。必须用最初捕获的传送点。
local portal = vector(-4000)
deployment.forPlayer(2, 1, portal)
local due = assert(nextFrame[1])
assert(#nextFrame == 1 and due() == 1)
now = now + 0.75
assert(due() == 0.25)
local hire = env.CreateUnitByName("npc_hire_1_BS", vector(0))
env.PlayerS[2].NewHire = {hire}
env.GameRules.paused = true
now = now + 0.25
assert(due() > 0 and not orders[hire.id])
env.GameRules.paused = false
flush()
assert(orders[hire.id] == 4500 and hire.origin == portal and #env.PlayerS[2].NewHire == 0)
print("PASS hire timer: initial deadline, early wake, pause and late enqueuing")

-- 模拟引擎分配失败。单次失败跳过当前单位，不能中断本波剩余出兵。
local function spawnFailures()
    local create = env.CreateUnitByName
    local base = create("npc_unit_Q1_10_BZ", vector(-4000))
    base.pid = 0
    env.CreateUnitByName = noop
    env.Entities.FindByName = function() return base end
    assert(manager:CreateUnitByBuilding(base) == nil)
    assert(manager:HireUnit(0, "item_hire_1", 2) == nil)
    assert(manager:CreateGeneral(0, "general_1") == nil)
    assert(manager:SummonUnit(base, nil) == nil)
    assert(manager:SummonUnit({removed = true}, base) == nil)
    base.pid = -1
    assert(manager:SummonUnit(base, base) == nil)
    assert(#nextFrame == 0)

    env.CreateUnitByName = create
    local hero = env.PlayerS[1].Hero
    env.PlayerS[1].Hero, base.pid = nil, 0
    assert(manager:CreateUnitByName("npc_dummy_farmer", base.origin, false, 0, 2))
    assert(manager:CreateUnitByBuilding(base) == nil)
    assert(manager:HireUnit(0, "item_hire_1", 2) == nil)
    assert(manager:CreateGeneral(0, "general_1") == nil)
    env.PlayerS[1].Hero = hero
    env.Entities.FindByName = noop
    assert(manager:HireUnit(0, "item_hire_1", 2) == nil)
    assert(manager:CreateGeneral(0, "general_1") == nil)
    assert(#nextFrame == 0)

    local count = 0
    function env.CreateUnitByName(...)
        count = count + 1
        if count ~= 3 then return create(...) end
    end
    unit.SetBaseDamageMin, unit.SetBaseDamageMax, unit.SetBaseMaxHealth = noop, noop, noop
    deployment.guards(1)
    assert(count == 18 and #nextFrame == 17)
    flush()
    env.CreateUnitByName, orders = create, {}
end
spawnFailures()
print("PASS spawn failures: buildings, summons, hires, generals, missing markers and surviving guards")

-- 使用真实传送入口，独立记录入账、移动和指令。pid=0、空对位及跨路均应保留。
local balances, events = {}, {}
local function record(tag) table.insert(events, tag) end
local function credit(pid, amount)
    balances[pid] = (balances[pid] or 0) + amount
    record("gold" .. pid)
end
local loadModule = env.require
function env.require(name)
    if name == "core/gold" then return {credit = credit} end
    return loadModule(name)
end
env.require("CHUANSONG/teleport")
local positions = {[0] = 1, [1] = 2, [7] = 5, [8] = 6}
function env.PlayerCalc:GetPlayerPositionByID(pid) return positions[pid] end
function env.PlayerResource:GetTeam(pid) return pid < 7 and 2 or 3 end
function env.PopupGoldGain(target) assert(env.IsValidEntity(target)) end
function env.GameRules:SendCustomMessage(msg) record(msg) end
function env.HasLabel(u, name) return name == "SummonUnit" and u.summon end
function env.GetUnitLane(u) return u.lane end
function unit:GetTeamNumber() return self.team end
function unit:GetGoldBounty() return 9 end
function unit:GetHealth() return 100 end
function unit:SetHealth(value) assert(value == 5) record("hold") end
function unit:AddNewModifier(_, _, name, opts)
    assert(name == "modifier_phased" and opts.duration == 0.3)
    record("phase")
end
function unit:EmitSound() record("sound") end
function env.FindClearSpaceForUnit(u, point) u.origin = point record("move") end
local issue = env.ExecuteOrderFromTable
function env.ExecuteOrderFromTable(order) issue(order) record("order") end

local function crossing(team, kind)
    local left = team == 3
    local pid, ally, defender = 0, 1, 7
    if left then pid, ally, defender = 7, 8, 0 end
    balances, events, orders = {}, {}, {}
    env.FirstBlood = false
    env.AllPlayers = {positions[pid], positions[ally]}
    for id, pos in pairs(positions) do
        local portal = env.CreateUnitByName("npc_dummy_portal", vector(pos * 1000))
        env.PlayerS[pos] = {playerid = id, Portal = portal, Hero = {}, Abhere = false,
            MVP_BreakGold = 0, MVP_TotalGold = 0}
    end
    local owner = env.PlayerS[positions[pid]]
    local other = env.PlayerS[positions[defender]]
    if kind == "empty" then
        other.playerid = nil
    else
        other.Abhere = true
        table.insert(env.AllPlayers, positions[defender])
    end
    owner.Abhere = kind == "hold"
    local u = env.CreateUnitByName(kind == "hire" and "npc_hire_1_BS" or "npc_unit_Q1_10_BZ", vector(0))
    u.pid, u.team, u.lane, u.summon = pid, team, 2, kind == "summon"
    local trigger = {activator = u}
    local cross = left and env.OnStartLeft or env.OnStartRight
    local approach = left and env.order_portal_player2 or env.order_portal_player
    approach(trigger)
    assert(orders[u.id] == (left and 1900 or 6100), "approach must follow the actual lane")
    orders, events = {}, {}
    local exit = env.CreateUnitByName("point", vector(left and 4000 or -4000))
    function env.Entities:FindByName(_, name)
        assert(name == (left and "r_portal1" or "l_portal1"))
        if kind ~= "missing" then return exit end
    end
    if kind == "unowned" then u.pid = -1 end
    if kind == "wrong" then u.pid = defender end
    if kind == "removed" then u.removed = true end
    if kind == "postgame" then phase = 11 end
    cross(trigger)
    phase = 10
    if kind == "unowned" or kind == "wrong" or kind == "removed" or kind == "missing" or kind == "postgame" then
        assert(not env.FirstBlood and not next(events))
        return
    end
    assert(orders[u.id] == (left and -4000 or 4000) and u.origin == exit.origin)
    local path = left and "phase,move,sound,order" or "move,order"
    if kind == "hire" or kind == "summon" then
        assert(not next(balances) and not env.FirstBlood and table.concat(events, ",") == path)
        return
    end
    local bonus = kind == "hold" and 0 or 18
    assert(env.FirstBlood and balances[pid] == 28 + bonus and balances[ally] == 28)
    assert(owner.MVP_BreakGold == bonus and owner.MVP_TotalGold == balances[pid])
    local prefix = kind == "hold" and "hold," or "gold" .. pid .. ","
    if kind == "normal" then
        assert(balances[defender] == 9 and other.MVP_TotalGold == 9)
        prefix = prefix .. "gold" .. defender .. ","
    else
        assert(not balances[defender])
    end
    local message = left and "#firstblood_right" or "#firstblood_left"
    assert(table.concat(events, ",") == prefix .. path .. ",gold" .. pid .. ",gold" .. ally .. "," .. message)
    orders = {}
    cross(trigger)
    assert(balances[pid] == 28 + 2 * bonus and balances[ally] == 28, "duplicate first blood")
end
for team = 2, 3 do
    for _, kind in ipairs({"normal", "empty", "hold", "hire", "summon", "unowned", "wrong", "removed", "missing", "postgame"}) do
        crossing(team, kind)
    end
end
-- Loading systems/portal_teleport must not leak globals, and a second trigger scope must re-bind from the cached module.
do
    local modEnv = setmetatable({
        require = function(name)
            if name == "core/gold" then return {credit = credit} end
            return loadModule(name)
        end,
    }, {__index = _G})
    modEnv._G = modEnv
    local cached = assert(loadfile(root .. "systems/portal_teleport.lua", "t", modEnv))()
    for _, name in ipairs({"OnStartLeft", "OnStartRight", "StopHero", "order_portal_player", "order_portal_player2"}) do
        assert(rawget(modEnv, name) == nil, "portal module leaked to _G: " .. name)
    end
    local msgs, stopped = {}, 0
    local scope = setmetatable({
        require = function(name)
            assert(name == "systems/portal_teleport")
            return cached
        end,
    }, {__index = env})
    scope._G = scope
    assert(loadfile(root .. "CHUANSONG/teleport.lua", "t", scope))()
    for _, name in ipairs({"OnStartLeft", "OnStartRight", "StopHero", "order_portal_player", "order_portal_player2"}) do
        assert(type(rawget(scope, name)) == "function", "shim missing " .. name)
    end
    local hero = {
        pid = 0, team = 2, origin = vector(999),
        IsAlive = function() return true end,
        IsHero = function() return true end,
        GetPlayerOwnerID = function(self) return self.pid end,
        GetTeamNumber = function(self) return self.team end,
        Stop = function() stopped = stopped + 1 end,
    }
    env.PlayerS[1].StartPoint = vector(123)
    modEnv.IsValidEntity = env.IsValidEntity
    modEnv.DOTA_GAMERULES_STATE_POST_GAME = env.DOTA_GAMERULES_STATE_POST_GAME
    modEnv.GameRules = env.GameRules
    modEnv.PlayerCalc = env.PlayerCalc
    modEnv.PlayerS = env.PlayerS
    modEnv.PlayerResource = env.PlayerResource
    modEnv.FindClearSpaceForUnit = env.FindClearSpaceForUnit
    modEnv.HudFeedback = {ShowMessage = function(_, pid, msg) msgs[#msgs + 1] = {pid = pid, msg = msg} end}
    scope.StopHero({activator = hero})
    assert(hero.origin.x == 123 and stopped == 1 and #msgs == 1 and msgs[1].pid == 0 and msgs[1].msg == "#StopHeroWarning")
end
print("PASS portals: both sides, cross-lane, hold, vacant opponent, first blood, invalid activators, shim scope and StopHero")

local function staggeredWave()
    local spawnLog, guardLog, scheduled = {}, {}, {}
    local savedSchedule = env.GameRules.SetContextThink
    local savedCreateUnit = env.CreateUnitByName
    local savedCreateByBuild = manager.CreateUnitByBuilding
    env.GameRules.SetContextThink = function(_, key, fn, delay)
        if key:match("^WaveDeploy") then
            scheduled[#scheduled + 1] = { key = key, fn = fn, delay = delay }
        else
            savedSchedule(_, key, fn, delay)
        end
    end
    local function makeBuilding(id, pid, side)
        return setmetatable({
            id = id, pid = pid, side = side, name = "npc_unit_Q1_10_BZ",
            HasAbility = function(_, ab) return ab == "build_base" end,
        }, {__index = unit})
    end
    local curTick = 0
    local tickBuildingsLeft, tickBuildingsRight = {}, {}
    local tickGuardsLeft, tickGuardsRight = {}, {}
    manager.CreateUnitByBuilding = function(_, b)
        if b.side == "L" then
            tickBuildingsLeft[curTick] = (tickBuildingsLeft[curTick] or 0) + 1
        else
            tickBuildingsRight[curTick] = (tickBuildingsRight[curTick] or 0) + 1
        end
        spawnLog[#spawnLog + 1] = { tick = curTick, id = b.id, side = b.side }
    end
    env.CreateUnitByName = function(name, origin, ...)
        if name == "npc_unit_huweidui_left_BZ" then
            tickGuardsLeft[curTick] = (tickGuardsLeft[curTick] or 0) + 1
        else
            tickGuardsRight[curTick] = (tickGuardsRight[curTick] or 0) + 1
        end
        guardLog[#guardLog + 1] = { tick = curTick, name = name }
        local g = savedCreateUnit(name, origin, ...)
        g.SetBaseDamageMin, g.SetBaseDamageMax, g.SetBaseMaxHealth, g.AddNewModifier = noop, noop, noop, noop
        return g
    end

    -- Verify collectLane skips Troop Effigies marked _selling or _swapping.
    local savedFind = env.Entities.FindAllByClassnameWithin
    local keepEffigy = makeBuilding("KEEP", 0, "L")
    local sellingEffigy = makeBuilding("SELL", 0, "L")
    sellingEffigy._selling = true
    local swappingEffigy = makeBuilding("SWAP", 0, "L")
    swappingEffigy._swapping = true
    env.Entities.FindAllByClassnameWithin = function() return { keepEffigy, sellingEffigy, swappingEffigy } end
    local collected = deployment.collectLane(1, 0, vector(-4000))
    assert(#collected == 1 and collected[1].building == keepEffigy, "collectLane included _selling or _swapping Troop Effigy")
    env.Entities.FindAllByClassnameWithin = savedFind

    -- 12 left (across 2 lanes) + 12 right (across 2 lanes) + 18 Royal Guards (Round 5)
    local leftLanes, rightLanes = { {}, {} }, { {}, {} }
    for i = 1, 12 do
        local l = ((i - 1) % 2) + 1
        leftLanes[l][#leftLanes[l] + 1] = { building = makeBuilding("L" .. i, 0, "L"), pid = 0 }
        rightLanes[l][#rightLanes[l] + 1] = { building = makeBuilding("R" .. i, 7, "R"), pid = 7 }
    end
    phase = 10
    now = 100
    deployment.startWave(leftLanes, rightLanes, 5)
    assert(tickBuildingsLeft[0] == 4 and tickBuildingsRight[0] == 4
        and (tickGuardsLeft[0] or 0) == 0 and (tickGuardsRight[0] or 0) == 0,
        "tick 0 must spawn 4L+4R Troop Effigies and 0 Royal Guards")
    assert(#scheduled == 1)
    local cb = scheduled[1].fn
    assert(math.abs(scheduled[1].delay - 0.03) < 1e-6)

    -- Early wake & pause guard
    assert(cb() > 0 and #spawnLog == 8)
    now = now + 0.03
    env.GameRules.paused = true
    assert(cb() > 0 and #spawnLog == 8)
    env.GameRules.paused = false

    -- Mark upcoming Troop Effigies removed, _selling, and _swapping before tick 1
    leftLanes[1][3].building.removed = true -- L5
    rightLanes[1][3].building._selling = true -- R5
    rightLanes[2][3].building._swapping = true -- R6
    curTick = 1
    local d1 = cb()
    assert(d1 and math.abs(d1 - 0.03) < 1e-6)
    assert(tickBuildingsLeft[1] == 4 and tickBuildingsRight[1] == 4, "tick 1 must spawn 4L+4R Troop Effigies after skipping invalid entries")
    for _, e in ipairs(spawnLog) do
        assert(e.id ~= "L5" and e.id ~= "R5" and e.id ~= "R6", "invalid Troop Effigy spawned: " .. e.id)
    end

    -- Drain remaining ticks until Round deployment finishes
    local stepCount = 1
    while true do
        now = now + 0.03
        curTick = curTick + 1
        local nxt = cb()
        stepCount = stepCount + 1
        if not nxt then break end
        assert(stepCount < 10, "staggered Round deployment did not terminate")
    end
    assert(tickBuildingsLeft[2] == 3 and tickBuildingsRight[2] == 2, "tick 2 must spawn remaining 3L+2R Troop Effigies")
    assert(#spawnLog == 21, "expected 21 valid Troop Effigies, got " .. #spawnLog)
    assert(#guardLog == 18, "expected 18 Royal Guards, got " .. #guardLog)
    -- Verify exact Royal Guard symmetry: 3L+3R across 3 ticks
    for t = curTick - 2, curTick do
        assert(tickGuardsLeft[t] == 3 and tickGuardsRight[t] == 3,
            "expected 3L+3R Royal Guards on tick " .. t .. ", got " .. tostring(tickGuardsLeft[t]) .. "/" .. tostring(tickGuardsRight[t]))
    end

    -- Postgame immediately aborts remaining staggered Round spawns
    spawnLog, guardLog, scheduled, curTick = {}, {}, {}, 0
    tickBuildingsLeft, tickBuildingsRight, tickGuardsLeft, tickGuardsRight = {}, {}, {}, {}
    local moreLeft = { { { building = makeBuilding("PL1", 0, "L"), pid = 0 }, { building = makeBuilding("PL2", 0, "L"), pid = 0 },
        { building = makeBuilding("PL3", 0, "L"), pid = 0 }, { building = makeBuilding("PL4", 0, "L"), pid = 0 },
        { building = makeBuilding("PL5", 0, "L"), pid = 0 } } }
    deployment.startWave(moreLeft, {}, 5)
    assert(tickBuildingsLeft[0] == 4 and #scheduled == 1)
    phase = 11
    now = now + 0.03
    assert(scheduled[1].fn() == nil and #spawnLog == 4 and #guardLog == 0)

    phase = 10
    env.GameRules.SetContextThink = savedSchedule
    env.CreateUnitByName = savedCreateUnit
    manager.CreateUnitByBuilding = savedCreateByBuild
    flush()
end
staggeredWave()
print("PASS staggered Round: symmetric 4L+4R Troop Effigies, 3L+3R Royal Guards, invalid skip, pause freeze and postgame abort")
