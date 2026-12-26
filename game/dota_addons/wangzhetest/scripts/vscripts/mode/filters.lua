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

require("config/armaments")

function HasAnyAvailableInventorySpace(hero)
    for i = 0, 5 do
        local item = hero:GetItemInSlot(i)
        if item == nil then
            return true
        end
    end
    return false
end

function Filters:ExecuteOrderFilter(filterTable)
    --军备购买条件
    if filterTable.order_type == 16 then
        if filterTable.entindex_ability < 23000 or filterTable.entindex_ability > 24000 then
            return false
        end
        local hero = EntIndexToHScript(filterTable.units["0"])
        if not IsCommander(hero) then
            BTFGeneral:ShowError(hero:GetPlayerOwnerID(), "#OnlyCommanderCanTakeArmaments", "General.NoGold") --警告信息
            return false
        end
        local itemname_levelup = levelupitemtable[filterTable.entindex_ability] or ""
        local itemname_s = ItemName[filterTable.entindex_ability] or ""
        if not hero:HasItemInInventory(itemname_levelup) then
            if not HasAnyAvailableInventorySpace(hero) then
                BTFGeneral:ShowError(hero:GetPlayerOwnerID(), "#PurchaseFail", "General.NoGold") --警告信息
                return false
            else
                for i = 0, 5, 1 do
                    local item = hero:GetItemInSlot(i)
                    if item then
                        if LevelItemName[item:GetName()] == itemname_s then
                            BTFGeneral:ShowError(hero:GetPlayerOwnerID(), "#TeamHasArmaments", "General.NoGold") --警告信息
                            return false
                        end
                    end
                end
            end
        end
        local heroPlayerPosition = PlayerCalc:GetPlayerPositionByID(hero:GetPlayerOwnerID())
        local i = 1
        local iMax = 4
        if hero:GetTeamNumber() == DOTA_TEAM_BADGUYS then
            i = 5
            iMax = 8
        end
        for PlayerPosition = i, iMax, 1 do
            if PlayerS[PlayerPosition].Hero and PlayerPosition ~= heroPlayerPosition then
                for i = 0, 5, 1 do
                    local item = PlayerS[PlayerPosition].Hero:GetItemInSlot(i)
                    if item then
                        if LevelItemName[item:GetName()] == itemname_s then
                            BTFGeneral:ShowError(hero:GetPlayerOwnerID(), "#TeamHasArmaments", "General.NoGold") --警告信息
                            return false
                        end
                    end
                end
            end
        end
    end
    --卖出军备判断
    if filterTable.order_type == 17 then
        local hero = EntIndexToHScript(filterTable.units["0"])
        local PlayerPosition = PlayerCalc:GetPlayerPositionByID(hero:GetPlayerOwnerID())
        if not IsCommander(hero) then
            BTFGeneral:ShowError(hero:GetPlayerOwnerID(), "#OnlyCommanderCanTakeArmaments", "General.NoGold") --警告信息
            return false
        end

        if PlayerPosition then
            if PlayerS[PlayerPosition].Lumber < 300 then
                BTFGeneral:ShowError(hero:GetPlayerOwnerID(), "#SellItemLumberEnough", "General.NoGold") --警告信息
                return false
            else
                PlayerS[PlayerPosition].Lumber = PlayerS[PlayerPosition].Lumber - 300
                return true
            end
        end
    end

    return true
end

return Filters
