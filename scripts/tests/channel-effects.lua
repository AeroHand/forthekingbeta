-- Lua 5.3+。逐项检查 DataDriven 分派结构和回调，模拟引擎丢失目标、重复结束与施法失败。
local root = "game/dota_addons/wangzhetest/scripts/"
package.path = root .. "vscripts/?.lua;" .. package.path
require("abilities")

local function readKV(name)
    local file = assert(io.open(root .. "npc/kv/abilities/" .. name .. ".kv", "rb"))
    local data = file:read("*a")
    file:close()
    return data
end
local function block(data, key)
    return assert(data:match('"' .. key .. '"%s*(%b{})'), key)
end
local function callback(data, event, name)
    local body = block(data, event)
    local _, count = body:gsub('"RunScript"', "")
    assert(count == 1, name .. "/" .. event .. " RunScript count " .. count)
    assert(block(body, "RunScript"):match('"Function"%s*"' .. name .. '"') and _G[name], event)
end
local w, x = readKV("race_w"), readKV("race_x")
local function shackleData()
    for _, tier in ipairs({"10", "20", "21"}) do
        local data = block(w, "jn_W5_" .. tier)
        local duration = ({["10"] = "2", ["20"] = "5", ["21"] = "6"})[tier]
        local amount = ({["10"] = "40", ["20"] = "80", ["21"] = "100"})[tier]
        local values = block(data, "AbilityValues")
        assert(data:match('"AbilityChannelTime"%s*"(%d+)"') == duration)
        assert(values:match('"duration"%s*"(%d+)"') == duration)
        assert(values:match('"damage"%s*"(%d+)"') == amount and values:match('"heal"%s*"(%d+)"') == amount)
        callback(data, "OnChannelFinish", "jn_W5_10_channelfinish")
        callback(data, "OnChannelInterrupted", "jn_W5_10_channelfinish")
        callback(data, "OnOwnerDied", "jn_W5_10_channelfinish")
        callback(data, "OnSpellStart", "jn_W5_10_channelstart")
        local buff = block(data, "modifier_jn_W5_" .. tier .. "_buff")
        callback(buff, "OnIntervalThink", "SpellDamage")
        assert(block(buff, "OnIntervalThink"):find('"Heal"'))
    end
end
local function illusionData()
    for _, name in ipairs({"jn_X3_00c", "jn_X3_10c"}) do
        local data = block(x, name)
        local buff = block(data, "modifier_" .. name .. "_buff")
        callback(buff, "OnCreated", name)
        callback(buff, "OnDestroy", name)
        assert(block(buff, "OnDestroy"):match('"Mode"%s*"2"'))
    end
end

local now, timers, orders = 0, {}, {}
GameRules = {}
function GameRules:GetGameTime() return now end
function GameRules:GetGameModeEntity() return self end
function GameRules:IsGamePaused() return false end
function GameRules:SetContextThink(_, fn, delay) timers[#timers + 1] = {at = now + delay, fn = fn} end
function DoUniqueString(key) return key end
function IsValidEntity(u) return u and not u.gone end
function AttackOrder(event)
    local unit = event.caster
    assert(IsValidEntity(unit) and unit:IsAlive())
    orders[unit] = (orders[unit] or 0) + 1
end
local function advance(seconds)
    local untilTime = now + seconds
    for _ = 1, 25 do
        table.sort(timers, function(a, b) return a.at < b.at end)
        if not timers[1] or timers[1].at > untilTime then now = untilTime; return end
        local timer = table.remove(timers, 1)
        now = timer.at
        local delay = timer.fn()
        if delay then GameRules:SetContextThink(nil, timer.fn, delay) end
    end
    error("unexpected continuous timer")
end
DOTA_UNIT_TARGET_HERO, DOTA_UNIT_TARGET_BASIC = 1, 18
DOTA_UNIT_TARGET_FLAG_NOT_CREEP_HERO, DOTA_UNIT_TARGET_FLAG_NO_INVIS = 131072, 16
local function unit()
    local u = {sounds = {}, stopped = 0}
    function u:IsAlive() assert(not self.gone); return not self.dead end
    function u:GetPlayerOwnerID() return 0 end
    function u:GetMana() return 60 end
    function u:GetTeamNumber() return 2 end
    function u:GetOrigin() return 0 end
    function u:HasModifier() return false end
    function u:CastAbilityOnTarget(target, ability) self.aim, self.ability = target, ability end
    function u:IsChanneling() return self.ability:IsChanneling() end
    function u:EmitSound(name) self.sounds[name] = (self.sounds[name] or 0) + 1 end
    function u:StopSound(name)
        assert(not self.gone and name == "Hero_ShadowShaman.Shackles")
        self.stopped = self.stopped + 1
    end
    function u:RemoveModifierByNameAndCaster(name, caster)
        assert(not self.gone and name == self.buff and caster == self.source)
        self.buff = nil
    end
    return u
end
function HasLabel(u, name) return u[name] end
function AddLabel(u, name) if u.blocked then return false end; u[name] = true; return true end
function RemoveLabel(u, name) assert(not u.gone); u[name] = nil end
local function reserve(tier)
    local caster, target, blocked = unit(), unit(), unit()
    blocked.blocked = true
    local ability = {}
    function ability:IsCooldownReady() return true end
    function ability:IsInAbilityPhase() return self.phase end
    function ability:IsChanneling() return self.channel end
    function ability:GetCastRange() return 600 end
    function ability:GetCastPoint() return 0.3 end
    function ability:GetChannelTime() return ({["10"] = 2, ["20"] = 5, ["21"] = 6})[tier] end
    function ability:GetManaCost(level) assert(level == -1); return 60 end
    function ability:GetAbilityName() return "jn_W5_" .. tier end
    function ability:GetCursorTarget() return target end
    function FindUnitsInRadius() return {blocked, target} end
    local event = {caster = caster, ability = ability, ModifierName = "modifier_jn_W5_" .. tier .. "_buff"}
    jn_W5_10(event)
    assert(caster.aim == target and target.jn_W5_10, "reserved an unlabelled target")
    return event, target
end
local function start(tier)
    local event, target = reserve(tier)
    target.buff, target.source = event.ModifierName, event.caster
    event.ability.channel, event.target = true, target
    jn_W5_10_channelstart(event)
    jn_W5_10_channelstart(event)
    assert(event.caster.sounds["Hero_ShadowShaman.Shackles.Cast"] == 1)
    assert(target.sounds["Hero_ShadowShaman.Shackles"] == 1)
    event.target = nil
    return event, target
end
local function shackles()
    for _, tier in ipairs({"10", "20", "21"}) do
        local event, original = start(tier)
        advance(1)
        assert(original.jn_W5_10 and not orders[event.caster])
        event.ability.channel = false
        jn_W5_10_channelfinish(event)
        jn_W5_10_channelfinish(event)
        assert(not original.buff and not original.jn_W5_10 and original.stopped == 1 and orders[event.caster] == 1)
        local failed, target = reserve(tier)
        advance(1)
        assert(not target.jn_W5_10 and target.stopped == 0 and not orders[failed.caster])
        local dead, victim = start(tier)
        dead.caster.dead = true
        jn_W5_10_channelfinish(dead)
        assert(not victim.jn_W5_10 and not victim.buff and not orders[dead.caster])
        local lost, remaining = start(tier)
        lost.ability.gone, lost.caster.gone = true, true
        advance(8)
        assert(not remaining.jn_W5_10 and remaining.stopped == 1)
        local missing, removed = start(tier)
        removed.gone = true
        jn_W5_10_channelfinish(missing)
        assert(orders[missing.caster] == 1)
    end
    -- 同一单位换技能后，旧技能的迟到回调不应提前结束新技能的 6 秒引导。
    local current, locked = start("21")
    jn_W5_10_channelfinish({caster = current.caster, ability = {gone = true}})
    jn_W5_10_channelfinish({caster = current.caster})
    advance(6)
    assert(locked.jn_W5_10 and locked.buff == current.ModifierName and locked.stopped == 0
        and not orders[current.caster], "detached W5 interrupted another channel")
    current.ability.gone = true
    jn_W5_10_channelfinish(current)
    assert(not locked.jn_W5_10 and not locked.buff and locked.stopped == 1 and orders[current.caster] == 1)
    advance(0.1)
    assert(locked.stopped == 1 and orders[current.caster] == 1)
    local removed, released = start("10")
    removed.ability.gone = true
    jn_W5_10_channelfinish({caster = removed.caster})
    assert(not released.jn_W5_10 and not released.buff and orders[removed.caster] == 1)
    local interrupted, unlocked = start("20")
    interrupted.ability.channel = false
    jn_W5_10_channelfinish({caster = interrupted.caster})
    assert(not unlocked.jn_W5_10 and not unlocked.buff and orders[interrupted.caster] == 1,
        "missing event handle delayed interrupted channel cleanup")
    -- A 正在束缚 B，此时 C 仍可束缚 A。A 的施法记录与身上的锁必须独立。
    local active, victim = start("21")
    local other = unit()
    local second = {caster = other, ability = {GetCastPoint = function() return 0.3 end},
        target = active.caster, ModifierName = "modifier_jn_W5_10_buff"}
    function second.ability:GetChannelTime() return 2 end
    active.caster.buff, active.caster.source = second.ModifierName, other
    jn_W5_10_channelstart(second)
    jn_W5_10_channelfinish(active)
    assert(not victim.jn_W5_10 and active.caster.jn_W5_10)
    jn_W5_10_channelfinish(second)
    assert(not active.caster.jn_W5_10 and orders[other] == 1)
    -- 无结束事件的兜底清理必须尊重完整引导时间，不能吃掉最后一次伤害。
    local timeout, target = start("20")
    advance(5)
    assert(target.jn_W5_10 and target.buff and not orders[timeout.caster])
    advance(0.1)
    assert(not target.jn_W5_10 and not target.buff and orders[timeout.caster] == 1)
    jn_W5_10_channelfinish(timeout)
    assert(orders[timeout.caster] == 1)
    local delayed, unit2 = reserve("10")
    delayed.ability.phase = true
    advance(0.6)
    assert(unit2.jn_W5_10)
    delayed.ability.phase = false
    advance(0.5)
    assert(not unit2.jn_W5_10)
end

function Vector(x, y, z) return {x = x, y = y, z = z} end
local function illusions()
    for _, name in ipairs({"jn_X3_00c", "jn_X3_10c"}) do
        local caller, ab, copies = unit(), {}, 0
        function caller:GetAbsOrigin() return Vector(10, 20, 30) end
        function caller:GetAngles() return Vector(0, 0, 0) end
        function caller:IsIllusion() return false end
        function ab:GetSpecialValueFor(key) return ({duration = 15, incoming_damage = 100, outgoing_damage = -50})[key] end
        function RandomInt() return 1 end
        function FindClearSpaceForUnit(u, pos) assert(u == caller); u.at = pos end
        function CreateIllusionByUnit(owner, skill, at, incoming, outgoing, duration)
            assert(owner == caller and skill == ab and incoming == 100 and outgoing == -50 and duration == 15)
            assert((orders[caller] or 0) == copies)
            if name == "jn_X3_00c" then assert(caller.at.y == 95 and at.y == -55)
            else assert(caller.at.x == -90 and at.x == 10) end
            copies = copies + 1
        end
        local event = {caster = caller, ability = ab, Mode = 2}
        _G[name](event)
        _G[name](event)
        assert(copies == 1 and orders[caller] == 1, "duplicate illusion or missing caster order")
        _G[name]({caster = caller, ability = ab, Mode = "3"})
        _G[name]({target = caller, ability = ab, Mode = "2"})
        assert(copies == 2 and orders[caller] == 2, "next cast blocked")
        caller.dead = true
        _G[name](event)
        ab.gone = true
        _G[name](event)
        _G[name]({})
        assert(copies == 2 and orders[caller] == 2)
    end
end
local failures = {}
for _, check in ipairs({shackleData, illusionData, shackles, illusions}) do
    local ok, err = pcall(check)
    if not ok then failures[#failures + 1] = err end
end
assert(#failures == 0, table.concat(failures, "\n"))
print("channel effects: W5 cleanup, X3 illusions, target loss, failed casts and duplicate callbacks passed")
