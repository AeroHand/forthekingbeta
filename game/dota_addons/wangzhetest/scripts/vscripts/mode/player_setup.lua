local gold = require("core/gold")
local reroll = require("building/reroll")
local construction = require("building/construction")

if playerstarts == nil then
    playerstarts = class({})
end

if AllPlayers == nil then
    AllPlayers = {}
end

if PlayerS == nil then
    PlayerS = {}
end

require("config/tech_tree")


function playerstarts:playertable()
    -- 空路线仍有传送门和突破特效，不能按活跃玩家数截断。
    for position = 1, 8 do
        local state = PlayerS[position] or {}
        PlayerS[position] = state
        local marker = Entities:FindByName(nil, "portal" .. position)
        if IsValidEntity(marker) and not IsValidEntity(state.Portal) then
            local team = position <= 4 and DOTA_TEAM_GOODGUYS or DOTA_TEAM_BADGUYS
            state.Portal = CreateUnitByName("npc_dummy_portal", marker:GetAbsOrigin(), true, nil, nil, team)
        end
    end
end

local function placeBase(state, hero, marker, opening, active)
    local pid = state.playerid
    local point = marker:GetAbsOrigin()
    local unit = UnitManager:CreateUnitByName("npc_dummy_build_base", point, false, pid, hero:GetTeamNumber())
    if not IsValidEntity(unit) then return end
    table.insert(state.Build, unit)
    unit:SetControllableByPlayer(pid, true)
    unit:SetContextNum("Score", 0, 0)
    unit:SetContextNum("Sale", 0, 0)
    unit:SetContextNum("Food", 0, 0)
    local ground = GetGroundPosition(point, unit)
    unit:SetOrigin(Vector(ground.x, ground.y, ground.z + 25.15))
    playerstarts:RollBuilds(unit)
    if active then
        unit:SetBaseManaRegen(20)
    else
        reroll.lockOpening(unit, hero, opening)
    end
end

function playerstarts:init(hero)
    local playerID = hero:GetPlayerOwnerID()
    local PlayerPosition = PlayerCalc:GetPlayerPositionByID(playerID)
    local state = PlayerS[PlayerPosition]
    if not state.Initialize then
        state.Initialize = true
        state.Gold = PlayerResource:GetGold(playerID)
        state.MVP_TotalGold = state.MVP_TotalGold + gold.STARTING_GOLD
        if hero:HasInventory() then
            for index = 1, 6 do
                local seal = CreateItem("item_score_" .. index, hero, hero)
                if seal then hero:AddItem(seal) end
            end
            construction.unlockScoreSlots(hero, state)
        end
        state.buildtype = {}
        for _, kind in pairs(state.BuildTable) do
            state.buildtype[kind] = RandomInt(1, #AllTypes[kind])
        end
        if _G.test_mode then
            state.buildtype.W, state.buildtype.F = 5, 2
        end
        local active = GameRules:State_Get() >= DOTA_GAMERULES_STATE_GAME_IN_PROGRESS
        local opening = hero:FindAbilityByName("legion_rerollbuilds")
        for _, marker in pairs(Entities:FindAllByName("player" .. PlayerPosition)) do
            placeBase(state, hero, marker, opening, active)
        end

        local farmer_ent = Entities:FindByName(nil, "player_"..tostring(PlayerPosition) .. "_farmer_1") 
        local farmer = UnitManager:CreateUnitByName("npc_dummy_farmer", farmer_ent:GetAbsOrigin(), false, playerID, PlayerResource:GetTeam(playerID)) 
        table.insert(PlayerS[PlayerPosition].Farmer, farmer)
    end
end

function playerstarts:RollBuilds(unit) --(单位，字符串，True/False)
    local player = unit:GetPlayerOwnerID()
    local PlayerPosition = PlayerCalc:GetPlayerPositionByID(player)

    for k, supertype in pairs(PlayerS[PlayerPosition].BuildTable) do
        local type_string = AllTypes[supertype][PlayerS[PlayerPosition].buildtype[supertype]]
        AbilityManager:AddAndSet(unit, type_string)
    end

end
