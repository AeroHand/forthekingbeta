-- 从仓库根目录运行 lua scripts/tests/commander-compat.lua。
-- 直接调用 KV 绑定的技能入口。Stop、Kill 和 CreateUnitByName 都可能同步触发另一个回调。
local root = "game/dota_addons/wangzhetest/scripts/vscripts/"
local function noop() end
local function scenario()
    local s = {now = 20, phase = 10, creates = 0, released = 0, orders = {}, group = {}, statues = {}}
    local env = setmetatable({
        DOTA_TEAM_GOODGUYS = 2, DOTA_TEAM_BADGUYS = 3, DOTA_GAMERULES_STATE_POST_GAME = 11,
        DOTA_UNIT_CAP_MOVE_NONE = 1, DOTA_UNIT_CAP_NO_ATTACK = 2, DOTA_UNIT_ORDER_ATTACK_MOVE = 4,
        FIND_ANY_ORDER = 3, PlayerCalc = {}, PlayerResource = {}, PlayerS = {},
        GameRules = {}, HudFeedback = {}, UnitManager = {}, AbilityManager = {}, Entities = {},
        IsValidEntity = function(u) return u and not u.removed end,
        Vector = function(x, y, z) return {x = x, y = y, z = z} end,
        DoUniqueString = function(n) return n end, EmitSoundOnLocationWithCaster = noop,
        ParticleManager = {SetParticleControl = noop, SetParticleControlEnt = noop},
    }, {__index = _G})
    env._G = env
    function env.require(name) return assert(loadfile(root .. name .. ".lua", "t", env))() end
    function env.GameRules:State_Get() return s.phase end
    function env.GameRules:IsGamePaused() return s.paused end
    function env.GameRules:GetGameTime() return s.now end
    function env.PlayerCalc:GetPlayerPositionByID(pid) return ({[0] = 1, [7] = 5})[pid] end
    function env.PlayerResource:GetTeam(pid) return pid == 0 and 2 or 3 end
    function env.PlayerResource:GetPlayer(pid) return env.PlayerS[env.PlayerCalc:GetPlayerPositionByID(pid)] end
    function env.HudFeedback:ShowMessage(pid, reason) s.error = reason end
    function env.UTIL_Remove(u) u:RemoveSelf() end
    function env.ParticleManager:CreateParticle() s.created = (s.created or 0) + 1 return s.created end
    function env.ParticleManager:ReleaseParticleIndex() s.released = s.released + 1 end
    function env.FindUnitsInRadius(_, _, _, radius, _, _, _, order)
        assert(order == env.FIND_ANY_ORDER and radius == s.radius)
        return s.group
    end
    function env.Entities:FindAllByClassnameWithin(_, _, radius) assert(radius == 1200) return s.group end
    function env.ExecuteOrderFromTable(order)
        assert(order.OrderType == 4)
        s.orders[order.UnitIndex] = order.Position.x
    end
    local unit = {EmitSound = noop}
    function unit:IsAlive() assert(not self.removed) return not self.dead end
    function unit:GetUnitName() return self.name end
    function unit:GetPlayerOwnerID() return self.pid end
    function unit:GetTeamNumber() return self.team end
    function unit:GetAbsOrigin() assert(not self.removed) return self.point end
    unit.GetOrigin = unit.GetAbsOrigin
    function unit:entindex() return self.index end
    function unit:IsChanneling() return self.channeling == true end
    function unit:GetHullRadius() return 24 end
    function unit:HasAbility(name) return self.abilities[name] ~= nil end
    function unit:FindAbilityByName(name) return self.abilities[name] end
    function unit:AddAbility(name)
        assert(not self.abilities[name], "duplicate ability " .. name)
        if self.failAdd then self.failAdd = false return nil end
        local a = {name = name, level = 0, cooldowns = 0}
        function a:GetAbilityName() return name end
        function a:GetLevel() return self.level end
        function a:SetLevel(level) self.level = level end
        function a:ApplyDataDrivenModifier(_, target, modifier)
            assert(name == "ability_dummy" and self.level == 1)
            target.modifier = modifier
        end
        function a:EndCooldown() assert(not self.removed) self.cooldowns = self.cooldowns + 1 end
        function a:GetSpecialValueFor(key) assert(key == "duration") return 70 end
        self.abilities[name] = a
        return a
    end
    function env.AbilityManager:AddAndSet(u, name) u:AddAbility(name):SetLevel(1) end
    function unit:RemoveAbility(name)
        self.abilities[name].removed = true
        self.abilities[name] = nil
        if self.onRemove then self.onRemove() end
    end
    function unit:Stop() self.stopped = true if self.onStop then self.onStop() end end
    function unit:RemoveSelf() assert(not self.removed) self.removed = true end
    function unit:SetControllableByPlayer(pid, yes) assert(self.pid == pid and yes) self.control = pid end
    function unit:SetMoveCapability(mode) assert(mode == env.DOTA_UNIT_CAP_MOVE_NONE) end
    function unit:SetAttackCapability(mode) assert(mode == env.DOTA_UNIT_CAP_NO_ATTACK) end
    function unit:SetContextThink(name, callback, delay)
        if name == "order_later" then self.advance = callback return end
        self.expire, self.delay = callback, delay
    end
    function unit:SetMaximumGoldBounty(v) self.maxGold = v end
    function unit:SetMinimumGoldBounty(v) self.minGold = v end
    function unit:Kill(_, _) assert(self:IsAlive()) self.dead = true if self.onKill then self.onKill() end end
    function unit:ForceKill() self:Kill() end
    local index = 0
    function s.entity(pid, name)
        index = index + 1
        return setmetatable({pid = pid, name = name, index = index, abilities = {},
            team = env.PlayerResource:GetTeam(pid), point = env.Vector(10, 20, 30)}, {__index = unit})
    end
    function env.UnitManager:CreateUnitByName(name, point, clear, pid, team)
        assert(name == "npc_dummy_gushoubei" and not clear and env.PlayerResource:GetTeam(pid) == team)
        s.creates = s.creates + 1
        if s.duringCreate then s.duringCreate() end
        if s.fail then return nil end
        s.monument = s.entity(pid, name)
        return s.monument
    end
    -- 圣礼必须经过实际出兵和单位技能表，才能覆盖只在副本上发生的遗漏。
    function s.loadDeployment()
        env.require("systems/unit_abilities")
        env.require("systems/unit_spawn")
        local common = env.require("abilities/common")
        env.AddLabel, env.HasLabel = common.AddLabel, common.HasLabel
        s.hasLabel = env.HasLabel
        env.require("CHUANSONG/teleport")
        local vector = {}
        function env.Vector(x, y, z) return setmetatable({x = x, y = y, z = z}, vector) end
        function vector.__add(a, b) return env.Vector(a.x + b.x, a.y + b.y, a.z + b.z) end
        for pos = 1, 8 do env.PlayerS[pos] = env.PlayerS[pos] or {} end
        unit.AddNewModifier, unit.HasItemInInventory = noop, noop
        function unit:SetOwner(hero) self.owner = hero end
        function unit:HasModifier(name) return self.modifier == name end
        function env.CreateUnitByName(name, point, _, hero)
            s.creates = s.creates + 1
            if point.fail or s.creates == s.failAt then return nil end
            local u = s.entity(hero.pid, name)
            u.minGold, u.maxGold = 2, 2
            table.insert(s.statues, u)
            return u
        end
        function env.CreateAandDSystem(u)
            u._aandd = true
            env.UnitManager:AddDefaultAbility(u)
        end
        function env.GetAandDSystem(u) return u and u._aandd end
        -- 穿过传送门仍会进攻，但不能触发首破或赏金结算。
        env.RandomInt = function() return 1 end
        env.FindClearSpaceForUnit = noop
        env.FirstBlood = false
        function env.Entities:FindByName() return s.entity(0, "exit") end
        function s.cross(u)
            env.OnStartRight({activator = u})
            assert(s.orders[u.index] == 8010 and not env.FirstBlood)
        end
        return env.UnitManager
    end
    s.players = env.PlayerS
    s.cmd = assert(loadfile(root .. "building/commander.lua", "t", env))()
    function s.cast(pid, name)
        local hero = s.entity(pid, "commander")
        local ability = hero:AddAbility(name or "legion_gushou")
        local ps = {Hero = hero, playerid = pid, Score = 5000, Abhere = false}
        s.players[env.PlayerCalc:GetPlayerPositionByID(pid)] = ps
        local keys = {caster = hero, ability = ability, target = s.entity(pid, "npc_dummy_build_base"),
            target_points = {hero.point}, Duration = "70"}
        hero.onStop = function() s.cmd.gushouCancel(keys) end
        return keys, ps
    end
    return s
end

for _, first in ipairs({0, 7}) do
    local s = scenario()
    local a, own = s.cast(first)
    local b, other = s.cast(7 - first)
    s.cmd.gushouStart(a)
    s.cmd.gushouStart(b)
    s.cmd.gushou({caster = a.caster, ability = a.ability})
    s.cmd.gushou(b)
    assert(own.Abhere and a.target.removed and not a.caster:HasAbility("legion_gushou"))
    assert(not other.Abhere and not b.target.removed and b.caster:HasAbility("legion_gushou"), "both sides held the same lane")
    assert(s.creates == 1 and s.monument.control == first and s.error == "#CantGushou")
end

do
    local s = scenario()
    local a, own = s.cast(0)
    local b, other = s.cast(7)
    s.cmd.gushouStart(a)
    s.cmd.gushouStart(b)
    s.duringCreate = function()
        s.duringCreate = nil
        s.cmd.gushou(b)
    end
    s.cmd.gushou(a)
    assert(own.Abhere and not other.Abhere and s.creates == 1 and b.ability.cooldowns == 1)
end

for _, kind in ipairs({"cancel", "gone", "dead", "sold", "swapped", "building", "owner", "hero", "player",
        "score", "postgame", "createFailed", "swapAtSpawn"}) do
    local s = scenario()
    local k, owner = s.cast(0)
    s.players[5] = {}
    s.cmd.gushouStart(k)
    if kind == "cancel" then s.cmd.gushouCancel(k) s.cmd.gushouCancel(k) end
    if kind == "gone" then k.target.removed = true end
    if kind == "dead" then k.target.dead = true end
    if kind == "sold" then k.target._selling = true end
    if kind == "swapped" then k.target._swapping = true end
    if kind == "building" then k.target._reservedBuild = {} end
    if kind == "owner" then k.target.pid = 7 end
    if kind == "hero" then k.caster.pid = 7 end
    if kind == "player" then s.players[1] = {playerid = 0, Hero = k.caster, Score = 5000} end
    if kind == "score" then owner.Score = 4999 end
    if kind == "postgame" then s.phase = 11 end
    if kind == "createFailed" then s.fail = true end
    if kind == "swapAtSpawn" then s.duringCreate = function() k.target._swapping = true end end
    s.cmd.gushou(k)
    s.cmd.gushou(k)
    assert(not owner.Abhere and not s.players[1].Abhere and k.caster:HasAbility("legion_gushou"), kind)
    assert(kind == "gone" or not k.target.removed, kind)
    assert(not s.monument or s.monument.removed, kind)
    assert(k.ability.cooldowns == 1, kind)
end
print("PASS commander: both sides racing, interruption, replacement, owner changes, failed creation")

do
    local s = scenario()
    local k, ps = s.cast(0)
    ps.Score = 4999
    s.cmd.gushouStart(k)
    s.cmd.gushou(k)
    assert(k.caster.stopped and k.ability.cooldowns == 1 and s.error == "#NoEnoughScore5000")
    ps.Score = 5000
    s.cmd.gushouStart(k)
    local nextKeys = {caster = k.caster, ability = k.ability, target = s.entity(0, "npc_dummy_build_base")}
    s.cmd.gushouStart(nextKeys)
    s.cmd.gushouCancel(k)
    s.cmd.gushou(k)
    assert(s.creates == 0 and not ps.Abhere)
    s.duringCreate = function() s.cmd.gushou(nextKeys) end
    k.caster.onRemove = function() s.cmd.gushouCancel(nextKeys) end
    s.cmd.gushou(nextKeys)
    assert(s.creates == 1 and ps.Abhere and nextKeys.target.removed and not k.target.removed)
    assert(k.ability.cooldowns == 1)
end

do
    local s = scenario()
    local k = s.cast(0, "fakabing")
    s.radius = 200
    local a, b = s.entity(0), s.entity(7)
    local busy, statue = s.entity(7), s.entity(0)
    busy.channeling = true
    statue:AddAbility("build_base")
    s.group = {a, b, busy, statue, {removed = true}}
    s.cmd.fangkabing(k)
    assert(s.orders[a.index] == 5120 and s.orders[b.index] == -5120)
    assert(not s.orders[busy.index] and not s.orders[statue.index] and k.caster:HasAbility("fakabing"))
end

for _, stale in ipairs({"caster", "ability", "replacement", "owner", "point", "postgame"}) do
    local s = scenario()
    local k, ps = s.cast(0, "legion_zhenya")
    if stale == "caster" then k.caster.removed = true end
    if stale == "ability" then k.ability.removed = true end
    if stale == "replacement" then ps.Hero = s.entity(0, "commander") end
    if stale == "owner" then k.caster.pid = 7 end
    if stale == "point" then k.target_points = nil end
    if stale == "postgame" then s.phase = 11 end
    s.cmd.zhenya(k)
    assert(not s.created and not k.caster:HasAbility("legion_nice"), stale)
end

do
    local s = scenario()
    local k = s.cast(0, "legion_zhenya")
    local unit, other, statue = s.entity(7), s.entity(7), s.entity(7)
    statue:AddAbility("build_base")
    s.radius, s.group = 600, {unit, other, statue}
    unit.onKill = function()
        other.removed = true
        s.cmd.zhenya(k)
    end
    s.cmd.zhenya(k)
    s.cmd.zhenya(k)
    assert(unit.dead and not statue.dead and s.created == 1 and s.released == 1)
    assert(k.caster:FindAbilityByName("legion_nice").level == 1)
end

do
    local s = scenario()
    local k = s.cast(7, "legion_liejiu")
    k.target_points = nil -- KV 的效果由 CreateThinker 完成，RunScript 没有指定目标。
    local nice = k.caster:AddAbility("legion_nice")
    k.caster.onRemove = function() s.cmd.liejiu(k) end
    s.cmd.liejiu(k)
    s.cmd.liejiu(k)
    assert(k.caster:FindAbilityByName("legion_nice") == nice and k.ability.removed)
end

for _, change in ipairs({"retry", "changed", "ended"}) do
    local s = scenario()
    local k = s.cast(0, "legion_liejiu")
    k.caster.failAdd = true
    s.cmd.liejiu(k)
    assert(k.caster.delay == 0 and not k.caster:HasAbility("legion_nice"))
    if change == "changed" then k.caster.pid = 7 end
    if change == "ended" then s.phase = 11 end
    assert(k.caster.expire() == nil)
    assert(k.caster:HasAbility("legion_nice") == (change == "retry"))
end

for _, duration in ipairs({"70", "%duration"}) do
    local s = scenario()
    s.loadDeployment()
    local k = s.cast(7, "legion_shengli")
    k.Duration = duration
    for i = 1, 9 do
        local b = s.entity(i == 5 and 0 or 7, "npc_unit_Q1_10_BZ")
        b:AddAbility("build_base")
        if i == 2 then b.point.fail = true end
        if i == 3 then b._swapping = true end
        if i == 4 then b._selling = true end
        if i == 6 then b.name = "npc_unit_R8_00_RT" end
        table.insert(s.group, b)
    end
    s.cmd.legion_shengli(k)
    s.cmd.legion_shengli(k)
    assert(#s.statues == 4 and s.created == 5 and s.released == 5)
    local a, b, c, d = table.unpack(s.statues)
    assert(a.minGold == 0 and a.maxGold == 0 and s.hasLabel(a, "SummonUnit") and not a:HasAbility("ability_dummy") and a.delay == 70)
    assert(a.expire() == 70)
    s.now = 89
    assert(a.expire() == 1 and not a.dead)
    s.now, b.removed, c.dead = 90, true, true
    s.paused = true
    assert(a.expire() > 0 and not a.dead)
    s.paused = false
    assert(a.expire() == nil and a.dead and a.expire() == nil)
    assert(b.expire() == nil and c.expire() == nil)
    s.phase = 11
    assert(d.expire() == nil and not d.dead)
    assert(k.caster:FindAbilityByName("legion_nice").level == 1)
end
print("PASS active commands: stale targets, late callbacks, single-use abilities, summon ownership and timers")

local function multiSpawn(name, count, failAt)
    local s = scenario()
    local manager = s.loadDeployment()
    local k = s.cast(0, "legion_shengli")
    local b = s.entity(0, name)
    b:AddAbility("build_base")
    local normal = manager:CreateUnitByBuilding(b)
    assert(normal == s.statues[1] and #s.statues == count)
    s.group, s.creates, s.failAt = {b}, 0, failAt
    s.cmd.legion_shengli(k)
    assert(#s.statues == count * 2 - (failAt and 1 or 0), name)
    assert(s.created == 2 and s.released == 2, "one cast effect and one effect per statue")
    s.now = 90
    for i, u in ipairs(s.statues) do
        assert(u.owner == k.caster and not u:HasAbility("buff_register"))
        u.advance()
        assert(s.orders[u.index] == 6400)
        if i <= count then
            assert(u.minGold == 2 and u.maxGold == 2 and not s.hasLabel(u, "SummonUnit") and not u:HasAbility("ability_dummy") and not u.expire)
        else
            assert(u.minGold == 0 and u.maxGold == 0 and s.hasLabel(u, "SummonUnit") and not u:HasAbility("ability_dummy"), name .. " summon #" .. (i - count))
            s.cross(u)
            assert(u.delay == 70 and u.expire() == nil and u.dead)
        end
    end
end
multiSpawn("npc_unit_G3_00_MB", 2)
multiSpawn("npc_unit_Q7_21_BS", 4)
multiSpawn("npc_unit_Q7_21_BS", 4, 2)
print("PASS G3/Q7: normal wave vs sacred summons, including a failed extra spawn")
