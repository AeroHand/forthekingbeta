-- Lua 5.3+，在仓库根目录运行。只模拟引擎边界，不启动游戏或发送请求。
local root = "game/dota_addons/wangzhetest/scripts/vscripts/"
local function baseline(name)
    local pipe = assert(io.popen("git show baa6c70:" .. root .. name .. ".lua"))
    local source = pipe:read("*a")
    assert(pipe:close(), "需要重构前的提交 baa6c70")
    return source
end

local function loadMode(old)
    local env = setmetatable({
        class = function(t) return t end,
        LinkLuaModifier = function() end,
        DOTA_TEAM_GOODGUYS = 2, DOTA_TEAM_BADGUYS = 3, DOTA_GAMERULES_STATE_PRE_GAME = 4,
        PlayerS = {}, AllPlayers = {},
        CrystalShop = {SyncPlayerStock = function() end},
        Entities = {
            FindByName = function() return {GetAbsOrigin = function() return 0 end} end,
            FindAllByClassnameWithin = function() return {} end
        },
        GameRules = {State_Get = function() return 4 end},
        PlayerResource = {GetTeam = function(_, id) return id % 2 + 2 end},
        GetRound = function() return 15 end,
    }, {__index = _G})
    env._G = env
    local modules = {}
    function env.require(name)
        if modules[name] then return modules[name] end
        if name == "systems/crystal_shop" or name == "systems/round_thinker" or name == "systems/king_revival" then return {} end
        if not (name == "building/reroll" or name:match("^mode/") or name:match("^config/") or name:match("^systems/")
            or name == "core/player_positions" or name == "core/helpers") then return {} end
        modules[name] = assert(loadfile(root .. name .. ".lua", "t", env))() or true
        return modules[name]
    end
    local entry = old and {"global_function", "addon_game_mode"} or {"addon_game_mode"}
    for _, name in ipairs(entry) do
        if old then
            assert(load(baseline(name), name, "t", env))()
        else
            assert(loadfile(root .. name .. ".lua", "t", env))()
        end
    end
    env.runTable()
    return env
end

local function equal(a, b, path)
    assert(type(a) == type(b), path .. " type")
    if type(a) == "table" then
        for k,v in pairs(a) do equal(v, b[k], path .. "." .. k) end
        for k in pairs(b) do assert(a[k] ~= nil, path .. " extra " .. k) end
    elseif type(a) ~= "function" then
        assert(a == b, path .. " " .. tostring(a) .. " vs " .. tostring(b))
    end
end

local before, after = loadMode(true), loadMode(false)
-- 新增的引擎入口单独验证绑定，原入口继续与重构前逐一对照。
local newHooks = {OnKingKilled = "mode/entities", OnArmamentPurchased = "mode/filters"}
for name, module in pairs(newHooks) do
    local hook = after.require(module)[name]
    assert(type(hook) == "function" and after.CbtfGameMode[name] == hook, name .. " not bound")
end
local previousBindings = {}
for name, method in pairs(after.CbtfGameMode) do
    if not newHooks[name] then previousBindings[name] = method end
end
equal(before.CbtfGameMode, previousBindings, "CbtfGameMode")
-- 旧表将 19 号卷轴划到 18，漏掉传送权杖。所有其他映射仍逐项对照。
before.ItemName[23058] = "item_armament_19"
before.ItemName[23119] = "item_armament_39"
before.LevelItemName.item_armament_39 = "item_armament_39"
before.LevelItemName.item_armament_40 = "item_armament_39"
-- CustonDamage 已更正拼写为 CustomDamage。
before.DamageManager.CustomDamage = before.DamageManager.CustonDamage
before.DamageManager.CustonDamage = nil
for _, key in ipairs({"UnitManager", "DamageManager", "HeroNameTable",
    "AandD_table", "ItemName", "LevelItemName", "levelupitemtable", "NoDeathAnimationUnitNameTable"}) do
    equal(before[key], after[key], key)
end
assert(after.AandD_table.unknown == 1)
local slots = {"Q","W","E","D","F","G","R","X"}
local function setup(env, count, test)
    env.AllPlayers, env.PlayerS, env.PlayerCount, env.test_mode = {}, {}, count, test
    for pid = 0, count - 1 do
        local pos = 1 + math.floor(pid/2) + (pid%2)*4
        env.CbtfGameMode:InitPlayer(pid, pos)
        assert(env.PlayerCalc:GetPlayerPositionByID(pid) == pos)
    end
end
local function reroll(env, mask)
    local keys, sequence = {PlayerID = 0}, {}
    local p = env.PlayerS[1]
    p.buildtype, p.PreGameRerolled = {}, nil
    for i,slot in ipairs(slots) do
        p.buildtype[slot] = i
        keys[slot] = math.floor(mask / 2^(i-1)) % 2
    end
    env.GetRandomBuild = function(slot, old)
        table.insert(sequence, slot)
        return old + 10
    end
    local base = {
        IsAlive = function() return true end,
        GetUnitName = function() return "npc_dummy_build_base" end,
        GetPlayerOwnerID = function() return 0 end,
        GetAbilityCount = function() return 3 end,
        GetAbilityByIndex = function(_, index)
            return {GetAbilityName = function() return index == 0 and "kexuanmajia" or "slot" .. index end}
        end,
        RemoveAbility = function(_, name) table.insert(sequence, "remove " .. name) end,
        RemoveModifierByName = function(_, name) table.insert(sequence, "unlock " .. name) end,
        _openingLock = {
            IsNull = function() return false end,
            Destroy = function() table.insert(sequence, "unlock modifier_rerollbuilds") end,
        },
    }
    env.IsValidEntity = function() return true end
    env.Entities.FindAllByClassnameWithin = function() return {base} end
    env.playerstarts = {RollBuilds = function() table.insert(sequence, "roll") end}
    env.Reroll(nil, keys)
    env.Reroll(nil, keys)
    return {p.PreGameRerolled, p.buildtype, sequence}
end
local function settle(env, seed)
    for _,pos in pairs(env.AllPlayers) do
        local p = env.PlayerS[pos]
        for i,key in ipairs({"MVP_DamageToKing","MVP_KillCount","MVP_BreakGold","Score","Income","Arms","ranking_level"}) do
            p[key] = (pos * seed + i) % (i + 1)
        end
        p.Abandon = (pos + seed) % 5 == 0
    end
    env.Rank_mode, env.WinnerTeam = true, seed % 2 + 2
    local result
    env.CustomGameEventManager = {Send_ServerToAllClients = function(_, name, data)
        assert(name == "end_screen_player_states")
        result = data
    end}
    env.ComputeAndSendPlayerStates()
    return assert(result)
end
for _, count in ipairs({1, 2, 4, 6}) do
    setup(before, count, count == 1)
    setup(after, count, count == 1)
    for pos, legacy in pairs(before.PlayerS) do
        -- 旧空数组过去只写不读，改为只持有等待出兵的 NewHire。
        assert(not next(legacy.Unit) and not next(legacy.Hire))
        legacy.Unit, legacy.Hire = nil, nil
        if count == 1 then
            -- 测试图的选人占位余额由引擎给出，不再伪造一个随后被覆盖的 99999。
            assert(legacy.Gold == 99999 and after.PlayerS[pos].Gold == nil)
            legacy.Gold = nil
        end
    end
    equal(before.PlayerS, after.PlayerS, "players")
    for seed = 0, 63 do
        equal(settle(before, seed), settle(after, seed), "settlement " .. seed)
    end
end
for mask = 0, 255 do
    equal(reroll(before, mask), reroll(after, mask), "reroll " .. mask)
end

local function abilities(env, name)
    local added = {}
    env.AbilityManager.AddAndSet = function(_, _, ability)
        table.insert(added, ability)
        return {ApplyDataDrivenModifier = function() end}
    end
    env.UnitManager:AddDefaultAbility({
        GetUnitName = function() return name end,
        GetPlayerOwnerID = function() return 0 end
    })
    return added
end
local function stripLazyDummy(list, label)
    assert(list[#list] == "ability_dummy", label .. " missing baseline ability_dummy")
    table.remove(list)
    return list
end
local n = 0
for name in pairs(before.UnitManager.AbilityTable) do
    equal(stripLazyDummy(abilities(before, name), name), abilities(after, name), name)
    n = n + 1
end
equal(stripLazyDummy(abilities(before, "unknown"), "fallback"), abilities(after, "unknown"), "fallback")
print(("PASS mode: %d units, 256 rerolls, 256 settlements, armor and armament mappings"):format(n))
