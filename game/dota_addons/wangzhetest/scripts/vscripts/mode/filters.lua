local Filters = {}

function Filters:ModifyGoldFilter(filterTable)
    if filterTable.reason_const == 13 and filterTable.gold > 0 then
        local PlayerPosition = PlayerCalc:GetPlayerPositionByID(filterTable.player_id_const)
        if PlayerPosition then
            PlayerS[PlayerPosition].MVP_TotalGold = PlayerS[PlayerPosition].MVP_TotalGold + filterTable.gold
        end
    end
    return true
end

function Filters:DamageFilter(filterTable)
    return CombatSystem:DamageFilter(filterTable)
end

local pairsByPart = require("config/armaments")
local scheduleGameTime = require("core/schedule_game_time")

local SELL_COST = 300
local LAST_ACTIVE, LAST_BACKPACK = 5, 8

local function reject(pid, reason)
    if pid and pid >= 0 and PlayerResource:GetPlayer(pid) then
        BTFGeneral:ShowError(pid, reason, "General.NoGold")
    end
    return false
end

-- 移动和出售命令中的物品索引必须能在本人的指挥官槽位中找到。
local function heldItem(hero, index)
    for slot = 0, LAST_BACKPACK do
        local item = hero:GetItemInSlot(slot)
        if IsValidEntity(item) and item:entindex() == index then return item, slot end
    end
end

local function canBuy(hero, pid, id)
    local family = ItemName[id]
    if not family then return false end
    local room, held = false, nil
    local first = hero:GetTeamNumber() == DOTA_TEAM_BADGUYS and 5 or 1
    -- 队伍唯一性含旧局背包。自己的主栏恰有一件同系物品时，只允许补齐当前配方。
    for pos = first, first + 3 do
        local member = PlayerS[pos] and PlayerS[pos].Hero
        if IsValidEntity(member) then
            for slot = 0, LAST_BACKPACK do
                local item = member:GetItemInSlot(slot)
                local name = item and item:GetName()
                local active = member == hero and slot <= LAST_ACTIVE
                if active and not item then
                    room = true
                elseif LevelItemName[name] == family then
                    if not active or held then return reject(pid, "#TeamHasArmaments") end
                    held = item
                end
            end
        end
    end
    if held then
        -- 出售核验结束前不能用同一件军备合成，否则原实体消失会被误判为成交。
        if held._salePending then return false end
        local name = held:GetName()
        local pair = pairsByPart[name]
        local part = pair and id == pair.part
        local whole = pair and id == pair.whole
        if not part and not whole and (pair or name ~= levelupitemtable[id]) then
            return reject(pid, "#TeamHasArmaments")
        end
        if not held:IsCombineLocked() then return true end
        -- 锁定时不能原位合成。仅可在空主栏单买互补零件，不能另购同系整件。
        if not part or not room then return reject(pid, "#WzArmamentLocked") end
    end
    return room or reject(pid, "#PurchaseFail")
end

-- 原生商店单买卷轴时即使主栏有空位也会先放入背包。购买完成后只归位这张卷轴，
-- 不移动旧物品、锁或已经合成的成品。监听引擎事件，不接受客户端指定槽位。
function Filters:OnArmamentPurchased(event)
    local id, name = event.PlayerID, event.itemname
    if not id or not pairsByPart[name] or not name:match("^item_recipe_") then return end
    local pos = PlayerCalc:GetPlayerPositionByID(id)
    local hero = pos and PlayerS[pos] and PlayerS[pos].Hero
    if not IsValidEntity(hero) or hero:GetPlayerOwnerID() ~= id or not IsCommander(hero) then return end
    for slot = LAST_ACTIVE + 1, LAST_BACKPACK do
        local scroll = hero:GetItemInSlot(slot)
        if IsValidEntity(scroll) and scroll:GetName() == name then
            for to = 0, LAST_ACTIVE do
                if not hero:GetItemInSlot(to) then
                    hero:SwapItems(slot, to)
                    return
                end
            end
            return
        end
    end
end

function Filters:ExecuteOrderFilter(order)
    local kind = order.order_type
    if kind ~= DOTA_UNIT_ORDER_PURCHASE_ITEM and kind ~= DOTA_UNIT_ORDER_SELL_ITEM
        and kind ~= DOTA_UNIT_ORDER_MOVE_ITEM then return true end

    -- 当前客户端右键出售会传空 units。依据下单玩家找指挥官，另核对非空的单位列表。
    local pid = order.issuer_player_id_const
    if type(pid) ~= "number" or pid < 0 then return false end
    local position = PlayerCalc:GetPlayerPositionByID(pid)
    local player = position and PlayerS[position]
    local hero = player and player.Hero
    if not IsValidEntity(hero) or hero:GetPlayerOwnerID() ~= pid or not IsCommander(hero) then
        return reject(pid, "#OnlyCommanderCanTakeArmaments")
    end
    local units = order.units
    if units and next(units) then
        for key, entity in pairs(units) do
            if key ~= "0" or entity ~= hero:entindex() then return reject(pid, "#OnlyCommanderCanTakeArmaments") end
        end
    elseif kind == DOTA_UNIT_ORDER_PURCHASE_ITEM then
        return false
    end

    if kind == DOTA_UNIT_ORDER_PURCHASE_ITEM then return canBuy(hero, pid, order.entindex_ability) end
    local item, slot = heldItem(hero, order.entindex_ability)
    if not item then return false end
    if kind == DOTA_UNIT_ORDER_MOVE_ITEM then
        -- 六个主栏即军备解锁上限。旧局背包只能移回空主栏，不能反向换走锁。
        local to = order.entindex_target
        return type(to) == "number" and to >= 0 and to <= LAST_ACTIVE
            and (slot <= LAST_ACTIVE or not hero:GetItemInSlot(to))
    end

    if not LevelItemName[item:GetName()] or not item:IsSellable() or not hero:CanSellItems() then
        return false
    end
    if item._salePending then return false end
    if (player.Lumber or 0) < SELL_COST then return reject(pid, "#SellItemLumberEnough") end
    -- 原生出售由引擎完成。预扣期间拒绝同一物品的重复订单，成交失败才退回水晶。
    local sale = {item = item}
    item._salePending = sale
    player.Lumber = player.Lumber - SELL_COST
    scheduleGameTime(GameRules:GetGameModeEntity(), "armament_sale", 0, function()
        local held = sale.item
        if not IsValidEntity(held) or held._salePending ~= sale then return end
        held._salePending = nil
        if PlayerS[position] == player and IsValidEntity(hero) and heldItem(hero, held:entindex()) == held then
            player.Lumber = player.Lumber + SELL_COST
        end
    end)
    return true
end

return Filters
