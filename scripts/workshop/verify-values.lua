-- 可选的本地 Workshop Tools 回归。仅加载此文件不会改动对局，调用入口见 docs/workshop-validation.md。
local function readDefinitions()
    local rows, recipes = {}, {}
    for _, file in ipairs({"npc_abilities_custom", "npc_items_custom", "npc_abilities_override"}) do
        local definitions = assert(LoadKeyValues("scripts/npc/" .. file .. ".txt"), file)
        for name, kv in pairs(definitions) do
            if type(kv) == "table" then
                if kv.AbilityValues or kv.AbilityGoldCost or kv.AbilityManaCost or kv.ItemCost or kv.AbilityCastRange then
                    rows[#rows + 1] = {name = name, kv = kv, item = file == "npc_items_custom"}
                end
                if kv.ItemResult then
                    local key, part = next(kv.ItemRequirements)
                    assert(key and not next(kv.ItemRequirements, key) and definitions[part], "unsupported recipe " .. name)
                    recipes[kv.ItemResult] = {scroll = kv, part = definitions[part], name = part}
                end
            end
        end
    end
    table.sort(rows, function(a, b) return a.name < b.name end)
    return rows, recipes
end

-- GetCost 返回成品总价。每个配方包含一张卷轴和前一阶段，前置也可能是合成品。
local function itemCost(row, recipes)
    local seen, sum = {}, 0
    local name, item = row.name, row.kv
    while recipes[name] do
        assert(not seen[name], "cyclic recipe " .. name)
        seen[name] = true
        local recipe = recipes[name]
        sum = sum + tonumber(recipe.scroll.ItemCost)
        name, item = recipe.name, recipe.part
    end
    return sum + tonumber(item.ItemCost)
end

local function verifyRow(row, ability, recipes, counts)
    local kv = row.kv
    local function check(key, values, special)
        if values == nil then return end
        local ref = tostring(values):match("^%%(.+)$")
        if ref then values = assert(kv.AbilityValues[ref], ref) end
        local level = 0
        for token in tostring(values):gmatch("%S+") do
            local expected = assert(tonumber(token), token)
            local actual
            if special then
                actual = ability:GetLevelSpecialValueFor(key, level)
                counts.fields = counts.fields + 1
            else
                if key == "AbilityGoldCost" then actual = ability:GetGoldCost(level)
                elseif key == "AbilityManaCost" then actual = ability:GetManaCost(level)
                elseif key == "ItemCost" then actual = ability:GetCost()
                elseif key == "AbilityCastRange" then
                    -- 本项目的施法距离均为单值。拒绝把 0 级的距离或多级的首项充当完整结果。
                    assert(level == 0, "multi-level range requires a separate check")
                    if ability:GetLevel() == 0 then ability:SetLevel(1) end
                    actual = ability:GetCastRange()
                end
                counts.costs = counts.costs + 1
            end
            if not actual or math.abs(actual - expected) > 0.0001 then
                counts.errors = counts.errors + 1
                print("[WZ_VALUES] mismatch", row.name, key, level + 1, expected, actual)
            end
            level = level + 1
        end
    end
    for key, values in pairs(kv.AbilityValues or {}) do check(key, values, true) end
    check("AbilityGoldCost", kv.AbilityGoldCost)
    check("AbilityManaCost", kv.AbilityManaCost)
    if kv.ItemCost then check("ItemCost", itemCost(row, recipes)) end
    check("AbilityCastRange", kv.AbilityCastRange)
end

local function runRow(host, row, recipes, counts)
    local ability
    if row.item then ability = CreateItem(row.name, nil, nil)
    else ability = host:AddAbility(row.name) end
    assert(IsValidEntity(ability), "missing entity")
    local ok, reason = pcall(verifyRow, row, ability, recipes, counts)
    if row.item then
        if IsValidEntity(ability) then UTIL_Remove(ability) end
    elseif IsValidEntity(host) then
        host:RemoveAbility(row.name)
    end
    assert(ok, reason)
end

local function ready()
    return IsServer() and IsInToolsMode() and GetMapName() == "testmode"
        and GameRules:State_Get() == DOTA_GAMERULES_STATE_GAME_IN_PROGRESS
        and AllPlayers and #AllPlayers == 1
end

function GameRules:VerifyWzValues()
    if not ready() or self._wzCheckingValues then
        print("[WZ_VALUES] blocked: use one active solo testmode session in Tools")
        return
    end
    local player = PlayerS[AllPlayers[1]]
    if not player or not IsValidEntity(player.Hero) then
        print("[WZ_VALUES] blocked: commander is not ready")
        return
    end
    local rows, recipes = readDefinitions()
    local pos, hero = player.StartPoint + Vector(0, 310, 0), player.Hero
    local host = CreateUnitByName("npc_unit_Q3_00_BZ", pos, true, hero, hero, hero:GetTeamNumber())
    assert(IsValidEntity(host), "no test unit")
    host:SetIdleAcquire(false)
    self._wzCheckingValues = true
    local index, counts = 0, {fields = 0, costs = 0, errors = 0}
    print("[WZ_VALUES] start", #rows)
    local function finish(result)
        self._wzCheckingValues = nil
        if IsValidEntity(host) then UTIL_Remove(host) end
        print("[WZ_VALUES]", result, index, counts.fields, counts.costs, counts.errors)
    end
    self:GetGameModeEntity():SetContextThink("wz_verify_values", function()
        if not ready() or not IsValidEntity(host) or not host:IsAlive() then return finish("ABORT") end
        if self:IsGamePaused() then return 0.1 end
        for _ = 1, 4 do
            if index == #rows then
                if index == 0 or counts.fields == 0 or counts.costs == 0 then return finish("EMPTY") end
                return finish(counts.errors == 0 and "PASS" or "FAIL")
            end
            index = index + 1
            local ok, reason = pcall(runRow, host, rows[index], recipes, counts)
            if not ok then
                counts.errors = counts.errors + 1
                print("[WZ_VALUES] error", rows[index].name, reason)
            end
        end
        return 0.06
    end, 0.1)
end
