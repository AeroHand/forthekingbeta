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
    GameRules:GetGameModeEntity():SetContextThink(
        "abandon",
        function()
            for _, PlayerPosition in pairs(AllPlayers) do
                if
                    not PlayerS[PlayerPosition].Abandon and
                        PlayerResource:GetConnectionState(PlayerCalc:GetPlayerIDByPosition(PlayerPosition)) ==
                            DOTA_CONNECTION_STATE_ABANDONED
                 then
                    PlayerS[PlayerPosition].Abandon = true
                    PlayerS[PlayerPosition].AbandonRound = GetRound()
                end
            end
            return 1
        end,
        1
    )
end

function UpdatePlayerSettings(index, keys)
    local pid = keys.PlayerID
    local PlayerPosition = PlayerCalc:GetPlayerPositionByID(pid)

    if keys.show_damage_message then
        PlayerS[PlayerPosition].show_damage_message = (keys.show_damage_message == 1)
    end
end

-- 顺序决定随机数消耗，不能改为遍历请求字段。
local rerollSlots = { "Q", "W", "E", "D", "F", "G", "R", "X" }

function Reroll(index, keys)
    if GameRules:State_Get() > DOTA_GAMERULES_STATE_PRE_GAME then
        return
    end
    local pid = keys.PlayerID
    local position = PlayerCalc:GetPlayerPositionByID(pid)
    local player = position and PlayerS[position]
    if not player or not player.buildtype or player.PreGameRerolled then
        return
    end
    local selected = 0
    for _, slot in ipairs(rerollSlots) do
        if keys[slot] == 1 then
            selected = selected + 1
        end
    end
    if selected > 3 then return end
    player.PreGameRerolled = true
    for _, slot in ipairs(rerollSlots) do
        if keys[slot] == 1 then
            player.buildtype[slot] = GetRandomBuild(slot, player.buildtype[slot])
        end
    end

    local bases = Entities:FindAllByClassnameWithin("npc_dota_creature", player.StartPoint, 3000)
    for _, base in pairs(bases) do
        if IsValidEntity(base) and base:IsAlive() and base:GetUnitName() == "npc_dummy_build_base"
            and base:GetPlayerOwnerID() == pid then
            for i = base:GetAbilityCount() - 1, 0, -1 do
                local ability = base:GetAbilityByIndex(i)
                local name = ability and ability:GetAbilityName()
                if name and name ~= "kexuanmajia" then base:RemoveAbility(name) end
            end
            playerstarts:RollBuilds(base)
            base:RemoveModifierByName("modifier_rerollbuilds")
        end
    end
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
        player.FullFood = 16 --初始最大人口16            每次提升8
        player.FarmerNum = 1 --初始采集者数量 1         最多为8
        player.Tech = 0 --初始采集科技等级        最多为8
        player.Score = 0 --初始兵力
        player.BaseIncome = 100 --初始基础收入
        player.Income = 0 --初始额外收入
        player.Arms = 0 --初始军备
        player.HireRoad = PlayerPosition --玩家默认的雇佣兵进攻路线
        player.Unit = {} --玩家单位
        player.Farmer = {} --玩家采集者单位
        player.Build = {} --玩家的建筑
        player.NewBuild = {} --未出兵的建筑
        player.Hire = {} --玩家的佣兵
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
        --测试模式
        if _G.test_mode then
            player.Gold = 99999
            player.Lumber = 10000
            player.Score = 20000
        end
        CrystalShop:SyncPlayerStock(PlayerPosition)
    end
end

return Players
