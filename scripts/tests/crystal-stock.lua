-- Lua 5.3+ from the repository root: lua scripts/tests/crystal-stock.lua
local root = "game/dota_addons/wangzhetest/scripts/vscripts/"

-- Exercise both normal NetTableSync and the direct CustomNetTables fallback.
local function run(cached)
    local now, paused, state, log, stocks = 10, false, 10, {}, {}
    local function record(event) log[#log + 1] = event end
    local function expect(events)
        local actual = table.concat(log, " ")
        assert(actual == events, ("at %.1f expected [%s], got [%s]"):format(now, events, actual))
        log = {}
    end
    local players = {}
    local positions = {[7] = 5, [3] = 6, [9] = 1}
    for pid, pos in pairs(positions) do
        players[pos] = {playerid = pid, Gold = 100, Lumber = 100, Score = 5000, Income = 0, NewHire = {}}
    end
    local kingCtx = {}
    local kingRight = {
        GetContext = function(_, k) return kingCtx[k] end,
        SetContextNum = function(_, k, v) kingCtx[k] = v end,
    }
    local env = setmetatable({
        PlayerS = players, AllPlayers = {1, 5, 6}, DOTA_TEAM_GOODGUYS = 2, DOTA_TEAM_BADGUYS = 3,
        DOTA_GAMERULES_STATE_GAME_IN_PROGRESS = 10, DOTA_GAMERULES_STATE_POST_GAME = 11,
        IsValidEntity = function(e) return e ~= nil end,
        king_right = kingRight,
        KingLevelupAura = { Sync = function() record("aura") end },
        PlayerResource = {}, GameRules = {}, PlayerCalc = {}, CustomNetTables = {}, UnitManager = {}, HudFeedback = {}
    }, {__index = _G})
    function env.LoadKeyValues()
        -- Non-zero gold costs expose accidental use of client-provided values.
        return {
            generals = { general_6 = {gold_cost = 5, lumber_cost = 30, need_score = 5000, stock_time = 10} },
            hires = {
                item_hire_1 = {gold_cost = 3, lumber_cost = 20, need_score = 5, income = 2, max_stock = 3, stock_time = 6},
                item_hire_12 = {gold_cost = 4, lumber_cost = 40, income = 5, stock_time = 6}
            },
            boss_levelup = { lumber_cost = 20, income = 1, max_level = 10 }
        }
    end
    function env.GameRules:GetGameTime() return now end
    function env.GameRules:IsGamePaused() return paused end
    function env.GameRules:State_Get() return state end
    function env.GameRules:SendCustomMessage(message) record(message) end
    function env.PlayerCalc:GetPlayerPositionByID(pid) return positions[pid] end
    function env.PlayerResource:GetTeam(pid) return positions[pid] > 4 and 3 or 2 end
    function env.PlayerResource:GetGold(pid) return players[positions[pid]].Gold end
    env.PlayerResource.GetUnreliableGold = env.PlayerResource.GetGold
    function env.require(name) return assert(loadfile(root .. name .. ".lua", "t", env))() end
    function env.PlayerResource:SetGold(pid, value, reliable)
        assert(reliable == false)
        players[positions[pid]].Gold = value
        record("gold")
    end
    local spawn = false
    function env.UnitManager:HireUnit(pid, name, lane) record(name .. "@" .. lane) return spawn end
    function env.UnitManager:CreateGeneral(pid, name) record(name) return spawn end
    function env.EmitGlobalSound(name) record(name) end
    function env.HudFeedback:ShowMessage(pid, message, sound)
        assert(sound == (message == "" and "General.Buy" or "General.NoGold"))
        record(message == "" and "buy" or message)
    end
    function env.CustomNetTables:SetTableValue(name, key, value)
        assert(name == "crystal_shop")
        if key ~= "catalog" then
            record(key)
            stocks[key] = value
        end
    end
    local afterBuy = ""
    if cached then
        assert(loadfile(root .. "core/nettable_sync.lua", "t", env))()
        function env.NetTableSync:SyncPlayers() record("players") end
        afterBuy = " players"
    end
    assert(loadfile(root .. "systems/crystal_shop.lua", "t", env))()
    local shop, owner = env.CrystalShop, players[5]
    shop:Init()
    for _, pos in ipairs(env.AllPlayers) do shop:SyncPlayerStock(pos) end
    expect("stock_9 stock_7 stock_3")

    local function buy(name, lane, pid)
        env.ItemPurchased(0, {
            PlayerID = pid or 7, ItemName = name, Way = lane,
            GoldCost = 0, LumberCost = 0, NeedScore = 0, Income = 999, Stock = 999,
            gold_cost = 0, lumber_cost = 0, need_score = 0, income = 999, stock_time = 0
        })
    end
    local function ticks(count)
        for _ = 1, count do
            now = now + 0.5
            shop:SyncAllStocks()
        end
    end

    buy("item_hire_12", 2)
    buy("general_6", 0)
    expect("item_hire_12@6 general_6")
    assert(owner.Gold == 100 and owner.Lumber == 100 and owner.Income == 0)
    for _, name in ipairs({"item_hire_12", "general_6"}) do
        local stock = owner.ShopStock[name]
        assert(stock.stock == 1 and stock.next_restock == 0)
    end
    spawn = true

    -- Consume the last copy. A rejected retry exactly at restock must publish it:
    -- future polls see a full item and will never detect another change.
    buy("item_hire_12", 2)
    expect("item_hire_12@6 gold buy stock_7" .. afterBuy)
    assert(owner.Gold == 96 and owner.Lumber == 60 and owner.Income == 5)
    local previous = stocks.stock_7.item_hire_12
    assert(previous.stock == 0 and previous.next_restock == 16)
    ticks(11)
    buy("item_hire_12", 0)
    expect("#NoStock")
    owner.Lumber = 0
    now = 16
    buy("item_hire_12", 0)
    expect("#NoEnoughLumber stock_7")
    assert(previous.stock == 0 and stocks.stock_7.item_hire_12.stock == 1)
    assert(stocks.stock_7.item_hire_12.next_restock == 0)
    buy("item_hire_12", 0)
    ticks(12)
    expect("#NoEnoughLumber")
    assert(owner.Gold == 96 and owner.Lumber == 0 and owner.Income == 5)

    -- A failed purchase can finish restocking a different product.
    local function due(pos, name, at)
        players[pos].ShopStock[name] = {stock = 0, next_restock = at}
        shop:SyncPlayerStock(pos)
        expect("stock_" .. players[pos].playerid)
    end
    local function reject(name, lane, errorTag)
        due(5, "item_hire_12", now)
        buy(name, lane)
        expect(errorTag and errorTag .. " stock_7" or "stock_7")
        assert(stocks.stock_7.item_hire_12.stock == 1)
        buy(name, lane)
        expect(errorTag or "")
    end
    reject("general_6", 0, "#NoEnoughLumber")
    owner.Lumber, owner.Score = 100, 4999
    reject("general_6", 0, "#NoEnoughScore5000")
    owner.Score, owner.Gold = 5000, 2
    reject("item_hire_1", 0, "#NoEnoughMoney")
    owner.Gold = 100
    reject("item_hire_1", 5, "#InvalidWay")
    reject("item_hire_1", 4, "#InvalidWay")
    paused = true
    reject("item_hire_1", 0)
    paused = false
    due(5, "general_6", now + 30)
    reject("general_6", 0, "#NoStock")

    -- Success consumes the newly available copy without publishing an intermediate full stock.
    due(5, "item_hire_12", now)
    due(5, "general_6", now)
    due(1, "general_6", now)
    buy("general_6", 4)
    expect("general_6 gold Hero_LegionCommander.Duel buy #Team2GeneralMessage stock_7" .. afterBuy)
    assert(owner.Gold == 95 and owner.Lumber == 70 and owner.Income == 5)
    assert(stocks.stock_7.general_6.stock == 0 and stocks.stock_7.general_6.next_restock == now + 10)
    assert(stocks.stock_7.item_hire_12.stock == 1)
    assert(players[1].ShopStock.general_6.stock == 0 and stocks.stock_9.general_6.stock == 0)
    ticks(3)
    expect("stock_9")
    assert(stocks.stock_9.general_6.stock == 1 and stocks.stock_7.general_6.stock == 0)
    assert(stocks.stock_3.item_hire_12.stock == 1 and players[6].Lumber == 100)

    -- Missed intervals advance the old deadline. The purchase must not restart it.
    due(5, "item_hire_1", now - 7)
    buy("item_hire_1", 0)
    expect("item_hire_1@5 gold buy stock_7" .. afterBuy)
    local hire = stocks.stock_7.item_hire_1
    assert(hire.stock == 1 and hire.next_restock == now + 5)
    buy("item_hire_12", 1, 9)
    expect("item_hire_12@1 gold buy stock_9" .. afterBuy)
    buy("unknown", 0)
    buy("general_6", 0, 99)
    expect("")

    -- Overlapping failures must report one reason, in the same order as the original shop.
    local ally = players[6]
    ally.Gold, ally.Lumber, ally.Score = 0, 0, 0
    due(6, "item_hire_1", now + 2)
    paused = true
    buy("item_hire_1", 5, 3)
    expect("")
    paused = false
    buy("item_hire_1", 5, 3)
    buy("item_hire_1", 4, 3)
    buy("item_hire_1", 0, 3)
    expect("#InvalidWay #InvalidWay #NoStock")
    now = now + 2
    buy("item_hire_1", 0, 3)
    expect("#NoEnoughMoney stock_3")
    ally.Gold = 3
    buy("item_hire_1", 0, 3)
    expect("#NoEnoughLumber")
    ally.Lumber = 20
    buy("item_hire_1", 0, 3)
    expect("#NoEnoughScore")
    assert(ally.Gold == 3 and ally.Lumber == 20 and ally.Income == 0)
    ally.Score = 5
    buy("item_hire_1", 0, 3)
    expect("item_hire_1@6 gold buy stock_3" .. afterBuy)
    assert(ally.Gold == 0 and ally.Lumber == 0 and ally.Income == 2)

    -- Post-game requests must be rejected on the server without mutating gold, stock, lumber or king upgrades.
    owner.Gold, owner.Lumber, owner.Score = 1000, 1000, 5000
    owner.ShopStock.item_hire_1 = {stock = 3, next_restock = 0}
    owner.ShopStock.general_6 = {stock = 1, next_restock = 0}
    local savedIncome, savedAdLevel = owner.Income, owner.ADLevel
    local savedKingAd = kingCtx.attackdamagelevel
    state = env.DOTA_GAMERULES_STATE_POST_GAME
    buy("item_hire_1", 0)
    buy("general_6", 0)
    env.BossLevelup(0, { PlayerID = 7, LevelUpType = "attackdamage" })
    expect("")
    assert(owner.Gold == 1000 and owner.Lumber == 1000 and owner.Income == savedIncome)
    assert(owner.ShopStock.item_hire_1.stock == 3 and owner.ShopStock.general_6.stock == 1)
    assert(owner.ADLevel == savedAdLevel and kingCtx.attackdamagelevel == savedKingAd)
end

run(true)
run(false)
print("Crystal stock failure, final snapshot, retry and player isolation checks passed.")
