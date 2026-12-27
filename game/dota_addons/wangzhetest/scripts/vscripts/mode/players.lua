local Players = {}

_G.HeroNameTable = {
    "npc_dota_hero_legion_commander",
    "npc_dota_hero_kunkka",
    "npc_dota_hero_furion"
}
_G.IsCommander = function(hUnit)
    if hUnit == nil then
        return false
    end
    local name = hUnit:GetUnitName()
    for _, v in pairs(HeroNameTable) do
        if v == name then
            return true
        end
    end
    return false
end
_G.GetRandomCommanderName = function()
    return HeroNameTable[RandomInt(1, #HeroNameTable)]
end

function Players:OnPlayerDisconnect(keys)
    -- 引擎会先报告掉线，再判定放弃。所有人重连或判离后停止，不为观众常驻轮询。
    GameRules:GetGameModeEntity():SetContextThink("abandon", function()
        local phase = GameRules:State_Get()
        if phase >= DOTA_GAMERULES_STATE_POST_GAME then return end
        -- 房间阶段已有掉线事件，选人时才会把参赛者分配到路线。
        if phase < DOTA_GAMERULES_STATE_HERO_SELECTION then return 1 end
        local disconnected = false
        for _, position in ipairs(AllPlayers) do
            local player = PlayerS[position]
            if player and not player.Abandon then
                local state = PlayerResource:GetConnectionState(player.playerid)
                if state == DOTA_CONNECTION_STATE_ABANDONED then
                    player.Abandon = true
                    player.AbandonRound = GetRound()
                elseif state == DOTA_CONNECTION_STATE_DISCONNECTED or state == DOTA_CONNECTION_STATE_FAILED
                    or state == DOTA_CONNECTION_STATE_LOADING then
                    disconnected = true
                end
            end
        end
        if disconnected then return 1 end
    end, 1)
end

function UpdatePlayerSettings(_, keys)
    local pid = keys.PlayerID
    local position = pid and PlayerCalc:GetPlayerPositionByID(pid)
    local player = position and PlayerS[position]
    if player and keys.show_damage_message then
        player.show_damage_message = (keys.show_damage_message == 1)
        if CombatSystem and CombatSystem.RefreshDamageMessageViewers then
            CombatSystem:RefreshDamageMessageViewers()
        end
    end
end

local builds = require("building/reroll")

function Reroll(index, keys)
    if GameRules:State_Get() ~= DOTA_GAMERULES_STATE_PRE_GAME then
        return
    end
    local pid = keys.PlayerID
    local position = PlayerCalc:GetPlayerPositionByID(pid)
    local player = position and PlayerS[position]
    if not player or not player.buildtype or player.PreGameRerolled then
        return
    end
    if builds.countSelected(keys) > 3 then return end
    player.PreGameRerolled = true
    builds.rollSlots(player.buildtype, keys)
    builds.refreshBases(pid, player)
end

--初始化玩家
function Players:InitPlayer(PlayerID, PlayerPosition)
    PlayerCalc:SetPlayerIDPosition(PlayerID, PlayerPosition)
    if PlayerS[PlayerPosition] == nil then --用位置来代替玩家ID
        local player = {}
        PlayerS[PlayerPosition] = player
        player.playerid = PlayerID
        table.insert(AllPlayers, PlayerPosition) --加入全部玩家队伍

        local start_ent = Entities:FindByName(nil, "portal" .. tostring(PlayerPosition))
        local start_point = start_ent:GetAbsOrigin()

        player.StartPoint = start_point

        player.Lumber = 0 --定义初始木材  0
        player.CurFood = 1 --初始当前人口1
        player.FullFood = 16
        player.FarmerNum = 1
        player.Tech = 0
        player.Score = 0 --初始兵力
        player.BaseIncome = 100 --初始基础收入
        player.Income = 0 --初始额外收入
        player.Arms = 0 --初始军备
        player.HireRoad = PlayerPosition --玩家默认的雇佣兵进攻路线
        player.Farmer = {} --玩家采集者单位
        player.Build = {} --玩家的建筑
        player.NewBuild = {} --未出兵的建筑
        player.NewHire = {}
        player.ItemNum = 0 --可拥有道具数量
        player.Abhere = false --固守状态
        player.BuildTable = {"Q", "W", "E", "D", "F", "G", "R", "X"}
        player.TechLevel = 0 --科技等级

        player.ADLevel = 0 --王攻击强化等级
        player.HLevel = 0 --王生命强化等级
        player.HRLevel = 0 --王回复强化等级

        player.ranking_score = 0
        player.ranking_rank = 0
        player.ranking_total = 0
        player.ranking_per = 100
        player.ranking_level = 1
        player.ranking_appellation = 1
        --MVP系统
        player.MVP_DamageToKing = 0 --对王的伤害量
        player.MVP_BreakGold = 0 --突破总奖励
        player.MVP_KillCount = 0 --击杀
        player.MVP_TotalLumer = 0 --总水晶
        player.MVP_TotalGold = 0 --总金钱

        player.Abandon = false
        player.AbandonRound = 0
        --HEX系统
        player.hex_Q3 = false

        --玩家设置
        player.show_damage_message = false --显示真实伤害
        if CombatSystem and CombatSystem.RefreshDamageMessageViewers then
            CombatSystem:RefreshDamageMessageViewers()
        end
        --测试模式
        if _G.test_mode then
            player.Lumber = 10000
            player.Score = 20000
        end
        CrystalShop:SyncPlayerStock(PlayerPosition)
    end
end

return Players
