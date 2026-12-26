-- 单人本地机器人专用。调用会改动本局战场、伤亡和经济，须在可丢弃的测试局执行。
local maps = {["1v1"] = true, ["2v2"] = true, ["3v3"] = true}

-- 本地组队阶段默认只有三秒。仅在装有探针的对战图上留出输入 dota_bot_populate 的时间。
if IsServer() and IsInToolsMode() and not GameRules._wzWaveSetup then
    GameRules._wzWaveSetup = ListenToGameEvent("game_rules_state_change", function()
        if maps[GetMapName()] and GameRules:State_Get() == DOTA_GAMERULES_STATE_CUSTOM_GAME_SETUP then
            GameRules:SetCustomGameSetupAutoLaunchDelay(24)
            print("[WZ_WAVES] setup: use dota_bot_populate")
        end
    end, nil)
end

local function ready()
    if not IsServer() or not IsInToolsMode() or not maps[GetMapName()]
        or GameRules:State_Get() ~= DOTA_GAMERULES_STATE_GAME_IN_PROGRESS then return false end
    local humans = 0
    for _, position in ipairs(AllPlayers or {}) do
        local pid = PlayerS[position].playerid
        if not PlayerResource:IsFakeClient(pid) then
            if PlayerResource:GetConnectionState(pid) ~= DOTA_CONNECTION_STATE_CONNECTED then return false end
            humans = humans + 1
        end
    end
    for _, position in ipairs({1, 5}) do
        local state = PlayerS[position]
        if not state or not state.StartPoint or not IsValidEntity(state.Hero) then return false end
    end
    return humans == 1
end

local function getRoster()
    local excluded = require("config/round").excludedBuildings
    local names, roster = {}, {}
    for name in pairs(assert(LoadKeyValues("scripts/npc/npc_units_custom.txt"))) do
        if (name:match("^npc_unit_%u%d") or name:match("^npc_unit_armament_")
            or name:match("^npc_hire_") or name:match("^npc_general_")) and not excluded[name] then
            roster[#roster + 1] = name
            names[name] = true
        end
    end
    for name in pairs(UnitManager.AbilityTable) do
        assert(names[name], "unit missing from wave coverage: " .. name)
    end
    table.sort(roster)
    return roster
end

local function deploy(position, name, slot, batch, counts)
    local state = PlayerS[position]
    local x = 310 + math.floor(slot / 6) * 146
    local y = state.StartPoint.y - 385 + slot % 6 * 142
    local point = GetGroundPosition(Vector(position == 1 and -x or x, y, 240), nil)
    local building = {
        GetUnitName = function() return name end,
        GetAbsOrigin = function() return point end,
        GetPlayerOwnerID = function() return state.playerid end
    }
    -- 每个条目只创建一个主单位。额外出兵和商店专有逻辑另用正常建造、购买入口测试。
    local unit = UnitManager:CreateUnitByBuilding(building, "wz_wave_check")
    assert(IsValidEntity(unit), "missing unit")
    batch[#batch + 1] = unit
    counts.spawned = counts.spawned + 1
    -- 镜像双方使用相同兵种。只查一次初始远程模型，缺挂点与出兵、学技能失败分开报告。
    if position == 1 and unit:IsRangedAttacker() then
        counts.ranged = counts.ranged + 1
        if unit:ScriptLookupAttachment("attach_attack1") <= 0 then
            counts.missing = counts.missing + 1
            print("[WZ_WAVES] missing attach_attack1", name, unit:GetModelName(),
                "hitloc", unit:ScriptLookupAttachment("attach_hitloc"))
        end
    end
    for _, key in ipairs(UnitManager.AbilityTable[name] or {}) do
        local skill = unit:FindAbilityByName(key)
        if IsValidEntity(skill) and skill:GetLevel() == 1 then
            counts.abilities = counts.abilities + 1
        else
            counts.errors = counts.errors + 1
            print("[WZ_WAVES] missing ability", position, name, key)
        end
    end
end

function GameRules:VerifyWzWaves()
    if self._wzCheckingWaves or not ready() then
        print("[WZ_WAVES] blocked: use one local Tools player with a bot opponent")
        return
    end
    local roster, index = getRoster(), 0
    local counts = {spawned = 0, abilities = 0, errors = 0, ranged = 0, missing = 0}
    local batch = {}
    local schedule = require("core/schedule_game_time")
    self._wzCheckingWaves = true
    print("[WZ_WAVES] start", #roster)
    schedule(self:GetGameModeEntity(), "wz_wave_check", 0.1, function()
        for _, unit in ipairs(batch) do
            if IsValidEntity(unit) and unit:IsAlive() then UTIL_Remove(unit) end
        end
        batch = {}
        local active = ready()
        if not active or index == #roster then
            local passed = index > 0 and counts.spawned == index * 2 and counts.abilities > 0 and counts.errors == 0
            self._wzCheckingWaves = nil
            print("[WZ_WAVES] ranged", counts.ranged, "missing", counts.missing)
            print("[WZ_WAVES]", not active and "ABORT" or passed and "PASS" or "FAIL",
                index, counts.spawned, counts.abilities, counts.errors)
            return
        end
        local first, last = index + 1, math.min(index + 10, #roster)
        print("[WZ_WAVES] batch", first, last, roster[first], roster[last])
        for i = first, last do
            for _, position in ipairs({1, 5}) do
                local name = roster[position == 1 and i or first + last - i]
                local ok, reason = pcall(deploy, position, name, i - first, batch, counts)
                if not ok then
                    counts.errors = counts.errors + 1
                    print("[WZ_WAVES] error", position, name, reason)
                end
            end
        end
        index = last
        return 13
    end)
end
