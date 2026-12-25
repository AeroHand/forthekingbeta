--注册游戏的类
if CbtfGameMode == nil then
    CbtfGameMode = class({})
end

--[[BbtfStart=0
--************************************攻防相克表***********************
--********************************************************************
]]
require("require_everything")
require("UNITS/king")
require("core/events")
require("core/nettable_sync")
require("precache")

_G.test_mode = false
_G.Rank_mode = true
_G.MaxPlayerCount = 6
_G.FirstBlood = false
_G.WinnerTeam = DOTA_TEAM_GOODGUYS
_G.Match_id = 0
_G.Vesion = "v1.11"
_G.PlayerCount = 0
local ENABLE_LEGACY_RANK_HTTP = false
wushuang = require("md5")
json = require("dkjson")

-------------------------------------------------------------------------------------------------------------------
function Precache(context)
    PrecacheAddonResources(context)
end

_G.HeroNameTable = {
    "npc_dota_hero_legion_commander",
    "npc_dota_hero_kunkka",
    "npc_dota_hero_furion"
}
_G.IsCommander = function(hUnit)
    if hUnit == nil then
        return false
    end
    for i, v in pairs(HeroNameTable) do
        if v == hUnit:GetUnitName() then
            return true
        end
    end
    return false
end
_G.GetRandomCommanderName = function()
    return HeroNameTable[RandomInt(1, #HeroNameTable)]
end

--游戏载入和事件监听
function Activate()
    GameRules.btf = CbtfGameMode()
    GameRules.btf:InitGameMode()
end

function CbtfGameMode:Reload()
    Events:Cleanup()
    local gameMode = GameRules:GetGameModeEntity()

    Events:ListenGameEvent("game_rules_state_change", Dynamic_Wrap(CbtfGameMode, "OnGameRulesStateChange"), self) --规则改变
    Events:ListenGameEvent("npc_spawned", Dynamic_Wrap(CbtfGameMode, "OnNPCSpawned"), self) --单位重生和创建
    Events:ListenGameEvent("entity_killed", Dynamic_Wrap(CbtfGameMode, "OnEntityKilled"), self) --单位被杀死
    Events:ListenGameEvent("dota_unit_event", Dynamic_Wrap(CbtfGameMode, "OnEvent"), self) --???
    Events:ListenGameEvent("player_disconnect", Dynamic_Wrap(CbtfGameMode, "OnPlayerDisconnect"), self)
    Events:ListenGameEvent("player_reconnected", Dynamic_Wrap(CbtfGameMode, "OnPlayerReconnected"), self) --玩家重连事件

    Events:RegisterCustomEvent("item_purchased", ItemPurchased)
    Events:RegisterCustomEvent("boss_levelup", BossLevelup)
    Events:RegisterCustomEvent("set_boss_controllable", SetBossControllableEvent)
    Events:RegisterCustomEvent("get_rank_state", GetPlayerRankState)
    Events:RegisterCustomEvent("reroll", Reroll)
    Events:RegisterCustomEvent("update_player_settings", UpdatePlayerSettings)

    gameMode:SetExecuteOrderFilter(Dynamic_Wrap(CbtfGameMode, "ExecuteOrderFilter"), self)
    gameMode:SetDamageFilter(Dynamic_Wrap(CbtfGameMode, "DamageFilter"), self)
    gameMode:SetModifyGoldFilter(Dynamic_Wrap(CbtfGameMode, "ModifyGoldFilter"), self)

    Events:SetGameThink(
        "NetTableSync",
        function()
            local state = GameRules:State_Get()
            if state >= DOTA_GAMERULES_STATE_PRE_GAME and state < DOTA_GAMERULES_STATE_POST_GAME then
                NetTableSync:SyncPlayers()
                CrystalShop:SyncAllStocks()
            elseif state >= DOTA_GAMERULES_STATE_POST_GAME then
                return nil
            end
            return 0.5
        end,
        0.5
    )

    if GameRules:State_Get() == DOTA_GAMERULES_STATE_GAME_IN_PROGRESS then
        self:StartGlobalThink(self._roundLastTime or RoundThinker_Last_time1)
    end
end

function CbtfGameMode:StartGlobalThink(startTime)
    local last_time = startTime or GameRules:GetGameTime()
    self._roundLastTime = last_time
    Events:SetGameThink(
        "GlobalThink",
        function()
            if IsServer() then
                if
                    GameRules:State_Get() == DOTA_GAMERULES_STATE_GAME_IN_PROGRESS or
                        GameRules:State_Get() == DOTA_GAMERULES_STATE_PRE_GAME
                 then
                    local now = GameRules:GetGameTime()
                    RoundThinker(now)
                    if now - last_time >= RoundThinker_Period then
                        last_time = now
                        self._roundLastTime = last_time
                        NetTableSync:SyncRound(GetRound(), last_time, RoundThinker_Period)
                        NetTableSync:SyncPlayers()
                        EmitGlobalSound("Tutorial.Quest.complete_01") -- game_sounds_music_tutorial中的音乐
                        local team1_win = true
                        local team2_win = true
                        local is_all_abandoned = true
                        local playercount = 0
                        for _, PlayerPosition in pairs(AllPlayers) do
                            local pid = PlayerCalc:GetPlayerIDByPosition(PlayerPosition)
                            if PlayerResource:GetConnectionState(pid) == DOTA_CONNECTION_STATE_ABANDONED then
                                if GetRound() < 10 then
                                    _G.Rank_mode = false
                                end
                            else
                                playercount = playercount + 1
                                is_all_abandoned = false
                                if PlayerResource:GetTeam(pid) == DOTA_TEAM_GOODGUYS then
                                    team2_win = false
                                end
                                if PlayerResource:GetTeam(pid) == DOTA_TEAM_BADGUYS then
                                    team1_win = false
                                end
                            end
                        end
                        if _G.PlayerCount == playercount then
                            team1_win = false
                            team2_win = false
                            is_all_abandoned = false
                        end
                        GameRules:GetGameModeEntity():SetContextThink(
                            DoUniqueString("abandon_game"),
                            function()
                                if is_all_abandoned then
                                    _G.Rank_mode = false
                                end
                                if team1_win then
                                    king_right:RemoveModifierByName("modifier_never_dead")
                                    king_right:Kill(nil, king_left)
                                --GameRules:SendCustomMessage("#EnemyAbandonedLumiWin", -1, 0)
                                end
                                if team2_win then
                                    king_left:RemoveModifierByName("modifier_never_dead")
                                    king_left:Kill(nil, king_right)
                                --GameRules:SendCustomMessage("#EnemyAbandonedDarkWin", -1, 0)
                                end
                                return nil
                            end,
                            15
                        )
                    end
                elseif GameRules:State_Get() >= DOTA_GAMERULES_STATE_POST_GAME then
                    return nil
                end
            end
            return 0.05
        end,
        0.05
    )
end

function CbtfGameMode:InitGameMode()
    -- print( "Template addon is loaded." )
    CrystalShop:Init()
    if GetMapName() == "3v3" then
        GameRules:SetCustomGameTeamMaxPlayers(DOTA_TEAM_GOODGUYS, 3)
        GameRules:SetCustomGameTeamMaxPlayers(DOTA_TEAM_BADGUYS, 3)
    elseif GetMapName() == "2v2" then
        GameRules:SetCustomGameTeamMaxPlayers(DOTA_TEAM_GOODGUYS, 2)
        GameRules:SetCustomGameTeamMaxPlayers(DOTA_TEAM_BADGUYS, 2)
    elseif GetMapName() == "1v1" then
        GameRules:SetCustomGameTeamMaxPlayers(DOTA_TEAM_GOODGUYS, 1)
        GameRules:SetCustomGameTeamMaxPlayers(DOTA_TEAM_BADGUYS, 1)
    else
        GameRules:SetCustomGameTeamMaxPlayers(DOTA_TEAM_GOODGUYS, 3)
        GameRules:SetCustomGameTeamMaxPlayers(DOTA_TEAM_BADGUYS, 3)
        _G.test_mode = true
    end
    --GameRules:GetGameModeEntity():SetContextThink(DoUniqueString("RoundThinker"), "RoundThinker", 0.1)
    GameRules:SetUseUniversalShopMode(true)
    SendToServerConsole("dota_max_physical_items_purchase_limit 9999")
    --现代 Dota 2 环境与 HUD 适配
    local gameMode = GameRules:GetGameModeEntity()
    GameRules:SetHeroRespawnEnabled(false)
    GameRules:SetHeroSelectPenaltyTime(0)
    GameRules:SetStrategyTime(0)
    GameRules:SetShowcaseTime(0)
    GameRules:SetFirstBloodActive(false)
    GameRules:SetHideKillMessageHeaders(true)
    GameRules:SetUseBaseGoldBountyOnHeroes(false)
    GameRules:SetCustomGameSetupAutoLaunchDelay(_G.test_mode and 1 or (IsInToolsMode() and 3 or 10))
    GameRules:EnableCustomGameSetupAutoLaunch(true)

    if gameMode.SetSelectionGoldPenaltyEnabled then gameMode:SetSelectionGoldPenaltyEnabled(false) end
    if gameMode.SetRecommendedItemsDisabled then gameMode:SetRecommendedItemsDisabled(true) end
    if gameMode.SetStickyItemDisabled then gameMode:SetStickyItemDisabled(true) end
    if gameMode.SetStashPurchasingDisabled then gameMode:SetStashPurchasingDisabled(true) end
    if gameMode.SetLoseGoldOnDeath then gameMode:SetLoseGoldOnDeath(false) end
    if gameMode.SetBuybackEnabled then gameMode:SetBuybackEnabled(false) end
    if gameMode.SetFreeCourierModeEnabled then gameMode:SetFreeCourierModeEnabled(false) end
    if gameMode.SetGiveFreeTPOnDeath then gameMode:SetGiveFreeTPOnDeath(false) end
    if gameMode.SetAllowNeutralItemDrops then gameMode:SetAllowNeutralItemDrops(false) end
    if gameMode.SetNeutralStashEnabled then gameMode:SetNeutralStashEnabled(false) end
    if gameMode.SetNeutralItemHideUndiscoveredEnabled then gameMode:SetNeutralItemHideUndiscoveredEnabled(true) end
    if gameMode.SetTPScrollSlotItemOverride then gameMode:SetTPScrollSlotItemOverride("") end
    Convars:SetInt("dota_render_crop_height", 0)
    Convars:SetInt("dota_render_y_inset", 0)
    -- Convars:GetBool("sv_cheats")

    --设置游戏准备时间
    if _G.test_mode then
        GameRules:SetStartingGold(999999)
        GameRules:SetPreGameTime(5)
    else
        GameRules:SetPreGameTime(30)
        GameRules:SetStartingGold(700)
    end
    GameRules:SetCustomGameEndDelay(1)
    --重复选择英雄
    GameRules:SetSameHeroSelectionEnabled(true)

    --取消自动增加金钱
    GameRules:SetGoldPerTick(0)
    GameRules:SetGoldTickTime(999999)
    --设置选择英雄的时间
    GameRules:SetHeroSelectionTime(30)
    GameRules:GetGameModeEntity():SetCameraZRange(0, 4000)

    --监听游戏、自定义事件、过滤器与定时同步
    self:Reload()
end
function CbtfGameMode:OnPlayerDisconnect(keys)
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
function CbtfGameMode:ModifyGoldFilter(filterTable)
    -- print("ModifyGoldFilter begin")
    -- for k, v in pairs( filterTable ) do
    -- 	print("EO: " .. k .. " " .. tostring(v) )
    -- end
    -- print("ModifyGoldFilter end")
    -- reason_const
    -- reliable
    -- player_id_const
    -- gold
    if filterTable.reason_const == 13 and filterTable.gold > 0 then
        local PlayerPosition = PlayerCalc:GetPlayerPositionByID(filterTable.player_id_const)
        if PlayerPosition then
            PlayerS[PlayerPosition].MVP_TotalGold = PlayerS[PlayerPosition].MVP_TotalGold + filterTable.gold
        end
    end

    -- if filterTable.reason_const == 6 and filterTable.gold > 0 then
    -- 	local PlayerPosition = PlayerCalc:GetPlayerPositionByID(filterTable.player_id_const)
    -- 	if PlayerPosition then
    -- 		if PlayerS[PlayerPosition].Lumber < 100 then
    -- 		BTFGeneral:ShowError(hero:GetPlayerOwnerID(),"#OnlyCommanderCanTakeArmaments","General.NoGold") --警告信息
    -- 		return false
    -- 		end
    -- 	end
    -- end

    return true
end

function UpdatePlayerSettings(index, keys)
    local pid = keys.PlayerID
    local PlayerPosition = PlayerCalc:GetPlayerPositionByID(pid)

    if keys.show_damage_message then
        PlayerS[PlayerPosition].show_damage_message = (keys.show_damage_message == 1)
    end
end

function Reroll(index, keys)
    if GameRules:State_Get() > DOTA_GAMERULES_STATE_PRE_GAME then
        return
    end
    local pid = keys.PlayerID
    local PlayerPosition = PlayerCalc:GetPlayerPositionByID(pid)
    if not PlayerPosition or not PlayerS[PlayerPosition] or not PlayerS[PlayerPosition].buildtype then
        return
    end
    if PlayerS[PlayerPosition].PreGameRerolled then
        return
    end
    local rerollSlots = { "Q", "W", "E", "D", "F", "G", "R", "X" }
    local selectedCount = 0
    for _, slot in ipairs(rerollSlots) do
        if keys[slot] == 1 then
            selectedCount = selectedCount + 1
        end
    end
    if selectedCount > 3 then
        return
    end
    PlayerS[PlayerPosition].PreGameRerolled = true
    --重选全部技能
    local BUILD_Q = PlayerS[PlayerPosition].buildtype["Q"] --获取Q旧编号
    local BUILD_W = PlayerS[PlayerPosition].buildtype["W"] --获取W旧编号
    local BUILD_E = PlayerS[PlayerPosition].buildtype["E"] --获取E旧编号
    local BUILD_D = PlayerS[PlayerPosition].buildtype["D"] --获取D旧编号
    local BUILD_F = PlayerS[PlayerPosition].buildtype["F"] --获取F旧编号
    local BUILD_G = PlayerS[PlayerPosition].buildtype["G"] --获取G旧编号
    local BUILD_R = PlayerS[PlayerPosition].buildtype["R"] --获取R旧编号
    local BUILD_X = PlayerS[PlayerPosition].buildtype["X"] --获取R旧编号

    if keys.Q == 1 then
        PlayerS[PlayerPosition].buildtype["Q"] = GetRandomBuild("Q", BUILD_Q) --设置新编号
    end
    if keys.W == 1 then
        PlayerS[PlayerPosition].buildtype["W"] = GetRandomBuild("W", BUILD_W) --从W列表里随机 (1,x)
    end
    if keys.E == 1 then
        PlayerS[PlayerPosition].buildtype["E"] = GetRandomBuild("E", BUILD_E) --从E列表里随机 (1,x)
    end
    if keys.D == 1 then
        PlayerS[PlayerPosition].buildtype["D"] = GetRandomBuild("D", BUILD_D) --从D列表里随机 (1,x)
    end
    if keys.F == 1 then
        PlayerS[PlayerPosition].buildtype["F"] = GetRandomBuild("F", BUILD_F) --从F列表里随机 (1,x)
    end
    if keys.G == 1 then
        PlayerS[PlayerPosition].buildtype["G"] = GetRandomBuild("G", BUILD_G) --从G列表里随机 (1,x)
    end
    if keys.R == 1 then
        PlayerS[PlayerPosition].buildtype["R"] = GetRandomBuild("R", BUILD_R) --从R列表里随机 (1,x)
    end
    if keys.X == 1 then
        PlayerS[PlayerPosition].buildtype["X"] = GetRandomBuild("X", BUILD_X) --从X列表里随机 (1,x)
    end
    --替换函数
    local build_table = Entities:FindAllByClassnameWithin("npc_dota_creature", PlayerS[PlayerPosition].StartPoint, 3000)
    for _, build in pairs(build_table) do
        if IsValidEntity(build) then
            if build:IsAlive() then
                if build:GetUnitName() == "npc_dummy_build_base" and build:GetPlayerOwnerID() == pid then
                    for i = build:GetAbilityCount() - 1, 0, -1 do
                        local ability = build:GetAbilityByIndex(i)
                        if ability then
                            if ability:GetAbilityName() ~= "kexuanmajia" then
                                build:RemoveAbility(ability:GetAbilityName())
                            end
                        end
                    end
                    playerstarts:RollBuilds(build) --重设技能
                    build:RemoveModifierByName("modifier_rerollbuilds")
                end
            end
        end
    end
end
function GetPlayerLevelAndAppellation(score, rank, per)
    local level = 101 - math.ceil((per or 1) * 100)
    -- print("%%level "..level)
    -- print("%%per "..per)
    -- print("%%rank "..rank)
    if score == 0 then
        level = 1
    end
    if (rank or 99999) <= 50 then
        level = 101
    end
    local appellation = 0
    if level == 1 then
        appellation = 1
    elseif level >= 2 and level < 30 then
        appellation = 2
    elseif level >= 30 and level < 50 then
        appellation = 3
    elseif level >= 50 and level < 70 then
        appellation = 4
    elseif level >= 70 and level < 80 then
        appellation = 5
    elseif level >= 80 and level < 90 then
        appellation = 6
    elseif level >= 90 and level < 96 then
        appellation = 7
    elseif level >= 96 and level < 101 then
        appellation = 8
    elseif level == 100 then
        appellation = 9
    elseif level == 101 then
        appellation = 10
    end
    return level, appellation
end
function GetPlayerRankState(index, keys)
    if not ENABLE_LEGACY_RANK_HTTP then
        return
    end
    local pid = keys.PlayerID
    local PlayerPosition = PlayerCalc:GetPlayerPositionByID(pid)
    if not PlayerPosition or not PlayerS[PlayerPosition] or not keys.steamid then
        return
    end
    PlayerS[PlayerPosition].steamid = keys.steamid
    local url =
        "http://www.dota2rpg.com/game_wz1/wz_get_ladderpoints.php?playerid=" ..
        keys.steamid .. "&hehe=" .. math.random()
    local req = CreateHTTPRequestScriptVM("GET", url)
    if req then
        req:Send(
            function(result)
                if not result or result.StatusCode ~= 200 or not result.Body or result.Body == "" then
                    return
                end
                local data = json.decode(result.Body)
                if type(data) == "table" and data.err ~= 1300 and PlayerS[PlayerPosition] then
                    local playerrank = tonumber(data.rank)
                    PlayerS[PlayerPosition].ranking_score = data.score
                    PlayerS[PlayerPosition].ranking_rank = playerrank
                    PlayerS[PlayerPosition].ranking_total = data.total
                    PlayerS[PlayerPosition].ranking_per = data.per
                    PlayerS[PlayerPosition].ranking_level, PlayerS[PlayerPosition].ranking_appellation =
                        GetPlayerLevelAndAppellation(data.score, playerrank, data.per)
                end
            end
        )
    end
end
--游戏结束传递信息到UI
function ComputeAndSendPlayerStates()
    if GetRound() < 10 then
        _G.Rank_mode = false
    end
    if _G.test_mode then
        _G.Rank_mode = false
    end
    local count = #AllPlayers
    local damagetoking_rank = {}
    local killcount_rank = {}
    local breakgold_rank = {}
    local score_rank = {}
    local income_rank = {}
    local armaments_rank = {}
    local MVP = {}
    local MVP_rank = {}
    local MVP_PlayerPosition = 0
    local damagetoking_team1 = 0
    local damagetoking_team2 = 0
    local team1_level = 0
    local team2_level = 0
    local rank_add_score = {}
    local rank_level_seed = 0.02
    local rank_extra_score_seed = 2
    local rank_basic_score = 20
    local lastmvp = 0
    for _, i in pairs(AllPlayers) do
        damagetoking_rank[i] = 1
        killcount_rank[i] = 1
        breakgold_rank[i] = 1
        score_rank[i] = 1
        income_rank[i] = 1
        armaments_rank[i] = 1
        for __, n in pairs(AllPlayers) do
            if PlayerS[n].MVP_DamageToKing > PlayerS[i].MVP_DamageToKing then
                damagetoking_rank[i] = damagetoking_rank[i] + 1
            end
            if PlayerS[n].MVP_KillCount > PlayerS[i].MVP_KillCount then
                killcount_rank[i] = killcount_rank[i] + 1
            end
            if PlayerS[n].MVP_BreakGold > PlayerS[i].MVP_BreakGold then
                breakgold_rank[i] = breakgold_rank[i] + 1
            end
            if PlayerS[n].Score > PlayerS[i].Score then
                score_rank[i] = score_rank[i] + 1
            end
            if PlayerS[n].Income > PlayerS[i].Income then
                income_rank[i] = income_rank[i] + 1
            end
            if PlayerS[n].Arms > PlayerS[i].Arms then
                armaments_rank[i] = armaments_rank[i] + 1
            end
        end
        MVP[i] =
            (count - damagetoking_rank[i]) * 11 + (count - killcount_rank[i]) * 8 + (count - breakgold_rank[i]) * 5 +
            (count - score_rank[i]) * 7 +
            (count - income_rank[i]) * 4 +
            (count - armaments_rank[i]) * 4
        if i <= 4 then
            damagetoking_team1 = damagetoking_team1 + PlayerS[i].MVP_DamageToKing
            team1_level = team1_level + PlayerS[i].ranking_level
        end
        if i > 4 then
            damagetoking_team2 = damagetoking_team2 + PlayerS[i].MVP_DamageToKing
            team2_level = team2_level + PlayerS[i].ranking_level
        end
    end
    team1_level = team1_level / (count / 2)
    team2_level = team2_level / (count / 2)
    for _, i in pairs(AllPlayers) do
        MVP_rank[i] = 1
        for __, n in pairs(AllPlayers) do
            if MVP[n] > MVP[i] then
                MVP_rank[i] = MVP_rank[i] + 1
            end
        end
        if PlayerResource:GetTeam(PlayerS[i].playerid) == _G.WinnerTeam then
            if lastmvp <= MVP[i] then
                lastmvp = MVP[i]
                MVP_PlayerPosition = i
            end
        end
        if _G.Rank_mode then
            local rank_basic_score_s
            if PlayerResource:GetTeam(PlayerS[i].playerid) == _G.WinnerTeam then
                rank_basic_score_s = rank_basic_score + 6
            else
                rank_basic_score_s = -rank_basic_score
            end
            if PlayerS[i].Abandon and GetRound() - PlayerS[i].AbandonRound > 1 then
                rank_basic_score_s = rank_basic_score_s - 20
            end
            local rank_extra_score = (count / 2 - MVP_rank[i]) * rank_extra_score_seed
            local rank_level_coefficient
            if i <= 4 then
                rank_level_coefficient = (team2_level - PlayerS[i].ranking_level) * rank_level_seed
            else
                rank_level_coefficient = (team1_level - PlayerS[i].ranking_level) * rank_level_seed
            end
            rank_add_score[i] =
                rank_basic_score_s + rank_extra_score + math.abs(rank_extra_score) * rank_level_coefficient
            if ENABLE_LEGACY_RANK_HTTP and PlayerS[i].steamid then
                local match_id = _G.Match_id .. string.sub(tostring(PlayerS[i].steamid), -10, -1)
                -- print("match_id: "..match_id)
                local url = "http://www.dota2rpg.com/game_wz1/wz_set_ladderpoints.php?"
                url = url .. "playerid=" .. PlayerS[i].steamid
                url = url .. "&points=" .. rank_add_score[i]
                url = url .. "&match_id=" .. match_id
                url = url .. "&wu_shuang=" .. wushuang.sumhexa(match_id)
                url = url .. "&hehe=" .. RandomInt(1000, 9999)
                local req = CreateHTTPRequestScriptVM("GET", url)
                if req then
                    req:Send(
                        function(result)
                        end
                    )
                end
            end
        end
    end
    --传递数据
    local playerpositiontable = {}
    local playeridtable = {}
    local damagetokingtable = {}
    local breakgoldtable = {}
    local killcounttable = {}
    local scoretable = {}
    local goldtable = {}
    local lumbertable = {}
    local incometable = {}
    local armamentstable = {}
    local mvptable = {}
    local rankingscoretable = {}
    local rankingleveltable = {}
    local rankingappellationtable = {}
    local rankingaddscoretable = {}
    local steamidtable = {}
    local teamtable = {}
    for _, PlayerPosition in pairs(AllPlayers) do
        table.insert(playerpositiontable, PlayerPosition)
        table.insert(playeridtable, PlayerS[PlayerPosition].playerid)
        table.insert(damagetokingtable, PlayerS[PlayerPosition].MVP_DamageToKing)
        table.insert(breakgoldtable, PlayerS[PlayerPosition].MVP_BreakGold)
        table.insert(killcounttable, PlayerS[PlayerPosition].MVP_KillCount)
        table.insert(scoretable, PlayerS[PlayerPosition].Score)
        table.insert(goldtable, PlayerS[PlayerPosition].MVP_TotalGold)
        table.insert(lumbertable, PlayerS[PlayerPosition].MVP_TotalLumer)
        table.insert(incometable, PlayerS[PlayerPosition].Income)
        table.insert(armamentstable, PlayerS[PlayerPosition].Arms)
        table.insert(mvptable, MVP[PlayerPosition])
        table.insert(rankingscoretable, PlayerS[PlayerPosition].ranking_score)
        table.insert(rankingleveltable, PlayerS[PlayerPosition].ranking_level)
        table.insert(rankingappellationtable, PlayerS[PlayerPosition].ranking_appellation)
        table.insert(rankingaddscoretable, Round(rank_add_score[PlayerPosition], 1))
        table.insert(steamidtable, PlayerS[PlayerPosition].steamid)
        table.insert(teamtable, PlayerResource:GetTeam(PlayerS[PlayerPosition].playerid))
    end
    CustomGameEventManager:Send_ServerToAllClients(
        "end_screen_player_states",
        {
            playercount = _G.PlayerCount,
            playerposition = playerpositiontable,
            playerid = playeridtable,
            damagetoking = damagetokingtable,
            breakgold = breakgoldtable,
            killcount = killcounttable,
            score = scoretable,
            gold = goldtable,
            lumber = lumbertable,
            income = incometable,
            armaments = armamentstable,
            mvp = mvptable,
            rankingscore = rankingscoretable,
            rankinglevel = rankingleveltable,
            rankingappellation = rankingappellationtable,
            rankingaddscore = rankingaddscoretable,
            steamid = steamidtable,
            team = teamtable,
            mvpplayerposition = MVP_PlayerPosition,
            damagetoking1 = damagetoking_team1,
            damagetoking2 = damagetoking_team2,
            rank_mode = _G.Rank_mode
        }
    )
end
--DamageFilter
function CbtfGameMode:DamageFilter(filterTable)
    --print("DamageFilter begin")
    --for k, v in pairs( filterTable ) do
    --print("EO: " .. k .. " " .. tostring(v) )
    --end
    --print("DamageFilter end")
    --damagetype_const
    --damage
    --entindex_attacker_const
    --entindex_victim_const
    if filterTable.entindex_victim_const and filterTable.entindex_attacker_const then
        local damaged_unit = EntIndexToHScript(filterTable.entindex_victim_const)
        local source_unit = EntIndexToHScript(filterTable.entindex_attacker_const)
        if damaged_unit and source_unit then
            local damage = filterTable.damage
            if
                GetAandDSystem(damaged_unit) and GetAandDSystem(source_unit) and
                    filterTable.damagetype_const == DAMAGE_TYPE_PHYSICAL
             then
                local damaged_unit_AandD = GetAandDSystem(damaged_unit)
                local source_unit_AandD = GetAandDSystem(source_unit)
                local resistance = damaged_unit_AandD:GetAttacktypeResistance(source_unit_AandD:GetAttackType())
                if damaged_unit:HasModifier("modifier_jn_X5_00c_buff") and source_unit_AandD:GetAttackType() == "magic" then
                    if damaged_unit:GetContext("jn_X5_00c_absorb") > 0 then
                        local absorb = damaged_unit:GetContext("jn_X5_00c_absorb")
                        absorb = absorb - damage
                        damaged_unit:SetContextNum("jn_X5_00c_absorb", absorb, 0)
                        damage = math.max(0, -absorb)
                        if absorb <= 0 then
                            damaged_unit:RemoveModifierByName("modifier_jn_X5_00c_buff")
                        end
                    end
                end
                if damaged_unit:HasModifier("modifier_jn_X5_10c_buff") and source_unit_AandD:GetAttackType() == "magic" then
                    if damaged_unit:GetContext("jn_X5_10c_absorb") > 0 then
                        local absorb = damaged_unit:GetContext("jn_X5_10c_absorb")
                        absorb = absorb - damage
                        damaged_unit:SetContextNum("jn_X5_10c_absorb", absorb, 0)
                        damage = math.max(0, -absorb)
                        if absorb <= 0 then
                            damaged_unit:RemoveModifierByName("modifier_jn_X5_10c_buff")
                        end
                    end
                end
                filterTable.damage = damage * (1 - resistance)
                local pure_damage = filterTable.damage
                local damaged_hero
                local source_hero
                if damaged_unit:GetPlayerOwnerID() ~= -1 then
                    local PlayerPosition = PlayerCalc:GetPlayerPositionByID(damaged_unit:GetPlayerOwnerID())
                    damaged_hero = PlayerS[PlayerPosition].Hero
                end
                if source_unit:GetPlayerOwnerID() ~= -1 then
                    local PlayerPosition = PlayerCalc:GetPlayerPositionByID(source_unit:GetPlayerOwnerID())
                    source_hero = PlayerS[PlayerPosition].Hero
                end
                --吸血技能
                local lifesteal = 0
                 --总
                if source_unit:HasModifier("modifier_jn_king_50_buff") then
                    lifesteal = 0.15 + lifesteal
                end

                local lifesteal1 = 0
                 --分支1
                if source_unit:HasAbility("jn_Q3_10") then
                    local ab = source_unit:FindAbilityByName("jn_Q3_10")
                    lifesteal1 = math.max(ab:GetSpecialValueFor("lifesteal") * 0.01, lifesteal1)
                end
                if source_unit:HasAbility("jn_Q3_20a") then
                    local ab = source_unit:FindAbilityByName("jn_Q3_20a")
                    lifesteal1 = math.max(ab:GetSpecialValueFor("lifesteal") * 0.01, lifesteal1)
                end
                if source_unit:HasModifier("modifier_jn_E5_10b_buff") then
                    lifesteal1 = math.max(0.32, lifesteal1)
                end
                if source_unit:HasModifier("modifier_jn_hire_10b_buff") then
                    lifesteal1 = math.max(0.20, lifesteal1)
                end

                local lifesteal2 = 0
                 --分支2
                if source_hero then
                    if
                        source_unit:HasModifier("modifier_armament_24_buff") and
                            source_hero:HasItemInInventory("item_armament_24")
                     then
                        lifesteal2 = math.max(0.10, lifesteal2)
                    end
                    if
                        source_unit:HasModifier("modifier_armament_24_buff") and
                            source_hero:HasItemInInventory("item_armament_24_level2")
                     then
                        lifesteal2 = math.max(0.20, lifesteal2)
                    end
                    if
                        source_unit:HasModifier("modifier_armament_24_buff") and
                            source_hero:HasItemInInventory("item_armament_24_level3")
                     then
                        lifesteal2 = math.max(0.30, lifesteal2)
                    end
                end
                if source_unit:HasModifier("modifier_jn_G1_10a_buff") then
                    lifesteal2 = math.max(0.30, lifesteal2)
                end
                if source_unit:HasModifier("modifier_jn_G1_00_buff") then
                    lifesteal2 = math.max(0.15, lifesteal2)
                end
                if source_unit:HasModifier("modifier_jn_general_3_buff") then
                    lifesteal2 = math.max(0.15, lifesteal2)
                end

                lifesteal = lifesteal + lifesteal1 + lifesteal2
                if lifesteal > 0 then
                    lifesteal = pure_damage * lifesteal
                    if source_unit:GetHealthPercent() ~= 100 then
                        local particleId =
                            ParticleManager:CreateParticle(
                            "particles/generic_gameplay/generic_lifesteal.vpcf",
                            PATTACH_CUSTOMORIGIN,
                            source_unit
                        )
                        ParticleManager:SetParticleControlEnt(
                            particleId,
                            0,
                            source_unit,
                            PATTACH_POINT_FOLLOW,
                            nil,
                            source_unit:GetOrigin(),
                            true
                        )
                        ParticleManager:ReleaseParticleIndex(particleId)
                    end
                    source_unit:Heal(lifesteal, source_unit)
                end
                --
                if damaged_unit:HasModifier("modifier_jn_G2_10a_buff") and not source_unit:IsRangedAttacker() then
                    local particleId =
                        ParticleManager:CreateParticle(
                        "particles/units/heroes/hero_nyx_assassin/nyx_assassin_spiked_carapace_hit.vpcf",
                        PATTACH_ABSORIGIN_FOLLOW,
                        damaged_unit
                    )
                    ParticleManager:SetParticleControlEnt(
                        particleId,
                        1,
                        source_unit,
                        PATTACH_ABSORIGIN_FOLLOW,
                        "attach_hitloc",
                        source_unit:GetOrigin(),
                        true
                    )
                    ParticleManager:SetParticleControl(particleId, 2, Vector(0.2, 0, 0))
                    ParticleManager:ReleaseParticleIndex(particleId)
                    DamageManager:SpellDamage(damaged_unit, source_unit, pure_damage * 0.15)
                elseif damaged_unit:HasModifier("modifier_jn_G2_00_buff") and not source_unit:IsRangedAttacker() then
                    local particleId =
                        ParticleManager:CreateParticle(
                        "particles/units/heroes/hero_nyx_assassin/nyx_assassin_spiked_carapace_hit.vpcf",
                        PATTACH_ABSORIGIN_FOLLOW,
                        damaged_unit
                    )
                    ParticleManager:SetParticleControlEnt(
                        particleId,
                        1,
                        source_unit,
                        PATTACH_ABSORIGIN_FOLLOW,
                        "attach_hitloc",
                        source_unit:GetOrigin(),
                        true
                    )
                    ParticleManager:SetParticleControl(particleId, 2, Vector(0.2, 0, 0))
                    ParticleManager:ReleaseParticleIndex(particleId)
                    DamageManager:SpellDamage(damaged_unit, source_unit, pure_damage * 0.10)
                end
            end
            if damaged_unit == king_left or damaged_unit == king_right then
                if source_unit:GetPlayerOwnerID() ~= -1 then
                    local PlayerPosition = PlayerCalc:GetPlayerPositionByID(source_unit:GetPlayerOwnerID())
                    PlayerS[PlayerPosition].MVP_DamageToKing =
                        PlayerS[PlayerPosition].MVP_DamageToKing + filterTable.damage
                end
            end
        end
        if PlayerResource:IsValidPlayer(source_unit:GetPlayerOwnerID()) then
            for _, PlayerPosition in pairs(AllPlayers) do
                local pid = PlayerCalc:GetPlayerIDByPosition(PlayerPosition)
                if PlayerResource:IsValidPlayer(pid) and PlayerS[PlayerPosition].show_damage_message == true then
                    SendOverheadEventMessage(
                        PlayerResource:GetPlayer(pid),
                        OVERHEAD_ALERT_DAMAGE,
                        damaged_unit,
                        filterTable.damage,
                        nil
                    )
                end
            end
        end
    end
    return true
end
--ExecuteOrderFilter
levelupitemtable = {
    [23009] = "item_armament_2",
    [23010] = "item_armament_2",
    [23011] = "item_armament_2_level2",
    [23012] = "item_armament_2_level2",
    [23014] = "item_armament_3",
    [23015] = "item_armament_3",
    [23016] = "item_armament_3_level2",
    [23017] = "item_armament_3_level2",
    [23019] = "item_armament_4",
    [23020] = "item_armament_4",
    [23021] = "item_armament_4_level2",
    [23022] = "item_armament_4_level2",
    [23024] = "item_armament_5",
    [23025] = "item_armament_5",
    [23026] = "item_armament_5_level2",
    [23027] = "item_armament_5_level2",
    [23030] = "item_armament_7",
    [23031] = "item_armament_7",
    [23033] = "item_armament_8",
    [23034] = "item_armament_8",
    [23040] = "item_armament_13",
    [23041] = "item_armament_13",
    [23042] = "item_armament_13_level2",
    [23043] = "item_armament_13_level2",
    [23047] = "item_armament_16",
    [23048] = "item_armament_16",
    [23049] = "item_armament_16_level2",
    [23050] = "item_armament_16_level2",
    [23052] = "item_armament_17",
    [23053] = "item_armament_17",
    [23055] = "item_armament_18",
    [23056] = "item_armament_18",
    [23058] = "item_armament_19",
    [23059] = "item_armament_19",
    [23060] = "item_armament_19_level2",
    [23061] = "item_armament_19_level2",
    [23062] = "item_armament_14",
    [23063] = "item_armament_14",
    [23064] = "item_armament_14_level2",
    [23065] = "item_armament_14_level2",
    [23070] = "item_armament_23",
    [23071] = "item_armament_23",
    [23072] = "item_armament_23_level2",
    [23073] = "item_armament_23_level2",
    [23075] = "item_armament_24",
    [23076] = "item_armament_24",
    [23077] = "item_armament_24_level2",
    [23078] = "item_armament_24_level2",
    [23081] = "item_armament_26",
    [23082] = "item_armament_26",
    [23083] = "item_armament_26_level2",
    [23084] = "item_armament_26_level2",
    [23086] = "item_armament_27",
    [23087] = "item_armament_27",
    [23088] = "item_armament_27_level2",
    [23089] = "item_armament_27_level2",
    [23091] = "item_armament_28",
    [23092] = "item_armament_28",
    [23094] = "item_armament_29",
    [23095] = "item_armament_29",
    [23096] = "item_armament_29_level2",
    [23097] = "item_armament_29_level2",
    [23099] = "item_armament_30",
    [23100] = "item_armament_30",
    [23101] = "item_armament_30_level2",
    [23102] = "item_armament_30_level2",
    [23104] = "item_armament_31",
    [23105] = "item_armament_31",
    [23107] = "item_armament_32",
    [23108] = "item_armament_32",
    [23110] = "item_armament_33",
    [23111] = "item_armament_33",
    [23112] = "item_armament_33_level2",
    [23113] = "item_armament_33_level2"
}
ItemName = {
    [23007] = "item_armament_1",
    [23008] = "item_armament_2",
    [23009] = "item_armament_2",
    [23010] = "item_armament_2",
    [23011] = "item_armament_2",
    [23012] = "item_armament_2",
    [23013] = "item_armament_3",
    [23014] = "item_armament_3",
    [23015] = "item_armament_3",
    [23016] = "item_armament_3",
    [23017] = "item_armament_3",
    [23018] = "item_armament_4",
    [23019] = "item_armament_4",
    [23020] = "item_armament_4",
    [23021] = "item_armament_4",
    [23022] = "item_armament_4",
    [23023] = "item_armament_5",
    [23024] = "item_armament_5",
    [23025] = "item_armament_5",
    [23026] = "item_armament_5",
    [23027] = "item_armament_5",
    [23028] = "item_armament_6",
    [23029] = "item_armament_7",
    [23030] = "item_armament_7",
    [23031] = "item_armament_7",
    [23032] = "item_armament_8",
    [23033] = "item_armament_8",
    [23034] = "item_armament_8",
    [23035] = "item_armament_9",
    [23036] = "item_armament_10",
    [23037] = "item_armament_11",
    [23038] = "item_armament_12",
    [23039] = "item_armament_13",
    [23040] = "item_armament_13",
    [23041] = "item_armament_13",
    [23042] = "item_armament_13",
    [23043] = "item_armament_13",
    [23044] = "item_armament_14",
    [23045] = "item_armament_15",
    [23046] = "item_armament_16",
    [23047] = "item_armament_16",
    [23048] = "item_armament_16",
    [23049] = "item_armament_16",
    [23050] = "item_armament_16",
    [23051] = "item_armament_17",
    [23052] = "item_armament_17",
    [23053] = "item_armament_17",
    [23054] = "item_armament_18",
    [23055] = "item_armament_18",
    [23056] = "item_armament_18",
    [23057] = "item_armament_19",
    [23058] = "item_armament_18",
    [23059] = "item_armament_19",
    [23060] = "item_armament_19",
    [23061] = "item_armament_19",
    [23062] = "item_armament_14",
    [23063] = "item_armament_14",
    [23064] = "item_armament_14",
    [23065] = "item_armament_14",
    [23066] = "item_armament_20",
    [23067] = "item_armament_21",
    [23068] = "item_armament_22",
    [23069] = "item_armament_23",
    [23070] = "item_armament_23",
    [23071] = "item_armament_23",
    [23072] = "item_armament_23",
    [23073] = "item_armament_23",
    [23074] = "item_armament_24",
    [23075] = "item_armament_24",
    [23076] = "item_armament_24",
    [23077] = "item_armament_24",
    [23078] = "item_armament_24",
    [23079] = "item_armament_25",
    [23080] = "item_armament_26",
    [23081] = "item_armament_26",
    [23082] = "item_armament_26",
    [23083] = "item_armament_26",
    [23084] = "item_armament_26",
    [23085] = "item_armament_27",
    [23086] = "item_armament_27",
    [23087] = "item_armament_27",
    [23088] = "item_armament_27",
    [23089] = "item_armament_27",
    [23090] = "item_armament_28",
    [23091] = "item_armament_28",
    [23092] = "item_armament_28",
    [23093] = "item_armament_29",
    [23094] = "item_armament_29",
    [23095] = "item_armament_29",
    [23096] = "item_armament_29",
    [23097] = "item_armament_29",
    [23098] = "item_armament_30",
    [23099] = "item_armament_30",
    [23100] = "item_armament_30",
    [23101] = "item_armament_30",
    [23102] = "item_armament_30",
    [23103] = "item_armament_31",
    [23104] = "item_armament_31",
    [23105] = "item_armament_31",
    [23106] = "item_armament_32",
    [23107] = "item_armament_32",
    [23108] = "item_armament_32",
    [23109] = "item_armament_33",
    [23110] = "item_armament_33",
    [23111] = "item_armament_33",
    [23112] = "item_armament_33",
    [23113] = "item_armament_33",
    [23114] = "item_armament_34",
    [23115] = "item_armament_35",
    [23116] = "item_armament_36",
    [23117] = "item_armament_37",
    [23118] = "item_armament_38"
}
LevelItemName = {
    ["item_armament_1"] = "item_armament_1",
    ["item_armament_2"] = "item_armament_2",
    ["item_recipe_armament_2_level2"] = "item_armament_2",
    ["item_armament_2_level2"] = "item_armament_2",
    ["item_recipe_armament_2_level3"] = "item_armament_2",
    ["item_armament_2_level3"] = "item_armament_2",
    ["item_armament_3"] = "item_armament_3",
    ["item_recipe_armament_3_level2"] = "item_armament_3",
    ["item_armament_3_level2"] = "item_armament_3",
    ["item_recipe_armament_3_level3"] = "item_armament_3",
    ["item_armament_3_level3"] = "item_armament_3",
    ["item_armament_4"] = "item_armament_4",
    ["item_recipe_armament_4_level2"] = "item_armament_4",
    ["item_armament_4_level2"] = "item_armament_4",
    ["item_recipe_armament_4_level3"] = "item_armament_4",
    ["item_armament_4_level3"] = "item_armament_4",
    ["item_armament_5"] = "item_armament_5",
    ["item_recipe_armament_5_level2"] = "item_armament_5",
    ["item_armament_5_level2"] = "item_armament_5",
    ["item_recipe_armament_5_level3"] = "item_armament_5",
    ["item_armament_5_level3"] = "item_armament_5",
    ["item_armament_6"] = "item_armament_6",
    ["item_armament_7"] = "item_armament_7",
    ["item_recipe_armament_7_level2"] = "item_armament_7",
    ["item_armament_7_level2"] = "item_armament_7",
    ["item_armament_8"] = "item_armament_8",
    ["item_recipe_armament_8_level2"] = "item_armament_8",
    ["item_armament_8_level2"] = "item_armament_8",
    ["item_armament_9"] = "item_armament_9",
    ["item_armament_10"] = "item_armament_10",
    ["item_armament_11"] = "item_armament_11",
    ["item_armament_12"] = "item_armament_12",
    ["item_armament_13"] = "item_armament_13",
    ["item_recipe_armament_13_level2"] = "item_armament_13",
    ["item_armament_13_level2"] = "item_armament_13",
    ["item_recipe_armament_13_level3"] = "item_armament_13",
    ["item_armament_13_level3"] = "item_armament_13",
    ["item_armament_14"] = "item_armament_14",
    ["item_recipe_armament_14_level2"] = "item_armament_14",
    ["item_armament_14_level2"] = "item_armament_14",
    ["item_recipe_armament_14_level3"] = "item_armament_14",
    ["item_armament_14_level3"] = "item_armament_14",
    ["item_armament_15"] = "item_armament_15",
    ["item_armament_16"] = "item_armament_16",
    ["item_recipe_armament_16_level2"] = "item_armament_16",
    ["item_armament_16_level2"] = "item_armament_16",
    ["item_recipe_armament_16_level3"] = "item_armament_16",
    ["item_armament_16_level3"] = "item_armament_16",
    ["item_armament_17"] = "item_armament_17",
    ["item_recipe_armament_17_level2"] = "item_armament_17",
    ["item_armament_17_level2"] = "item_armament_17",
    ["item_armament_18"] = "item_armament_18",
    ["item_recipe_armament_18_level2"] = "item_armament_18",
    ["item_armament_18_level2"] = "item_armament_18",
    ["item_armament_19"] = "item_armament_19",
    ["item_recipe_armament_19_level2"] = "item_armament_19",
    ["item_armament_19_level2"] = "item_armament_19",
    ["item_recipe_armament_19_level3"] = "item_armament_19",
    ["item_armament_19_level3"] = "item_armament_19",
    ["item_armament_20"] = "item_armament_20",
    ["item_armament_21"] = "item_armament_21",
    ["item_armament_22"] = "item_armament_22",
    ["item_armament_23"] = "item_armament_23",
    ["item_recipe_armament_23_level2"] = "item_armament_23",
    ["item_armament_23_level2"] = "item_armament_23",
    ["item_recipe_armament_23_level3"] = "item_armament_23",
    ["item_armament_23_level3"] = "item_armament_23",
    ["item_armament_24"] = "item_armament_24",
    ["item_recipe_armament_24_level2"] = "item_armament_24",
    ["item_armament_24_level2"] = "item_armament_24",
    ["item_recipe_armament_24_level3"] = "item_armament_24",
    ["item_armament_24_level3"] = "item_armament_24",
    ["item_armament_25"] = "item_armament_25",
    ["item_armament_26"] = "item_armament_26",
    ["item_recipe_armament_26_level2"] = "item_armament_26",
    ["item_armament_26_level2"] = "item_armament_26",
    ["item_recipe_armament_26_level3"] = "item_armament_26",
    ["item_armament_26_level3"] = "item_armament_26",
    ["item_armament_27"] = "item_armament_27",
    ["item_recipe_armament_27_level2"] = "item_armament_27",
    ["item_armament_27_level2"] = "item_armament_27",
    ["item_recipe_armament_27_level3"] = "item_armament_27",
    ["item_armament_27_level3"] = "item_armament_27",
    ["item_armament_28"] = "item_armament_28",
    ["item_recipe_armament_28_level2"] = "item_armament_28",
    ["item_armament_28_level2"] = "item_armament_28",
    ["item_armament_29"] = "item_armament_29",
    ["item_recipe_armament_29_level2"] = "item_armament_29",
    ["item_armament_29_level2"] = "item_armament_29",
    ["item_recipe_armament_29_level3"] = "item_armament_29",
    ["item_armament_29_level3"] = "item_armament_29",
    ["item_armament_30"] = "item_armament_30",
    ["item_recipe_armament_30_level2"] = "item_armament_30",
    ["item_armament_30_level2"] = "item_armament_30",
    ["item_recipe_armament_30_level3"] = "item_armament_30",
    ["item_armament_30_level3"] = "item_armament_30",
    ["item_armament_31"] = "item_armament_31",
    ["item_recipe_armament_31_level2"] = "item_armament_31",
    ["item_armament_31_level2"] = "item_armament_31",
    ["item_armament_32"] = "item_armament_32",
    ["item_recipe_armament_32_level2"] = "item_armament_32",
    ["item_armament_32_level2"] = "item_armament_32",
    ["item_armament_33"] = "item_armament_33",
    ["item_recipe_armament_33_level2"] = "item_armament_33",
    ["item_armament_33_level2"] = "item_armament_33",
    ["item_recipe_armament_33_level3"] = "item_armament_33",
    ["item_armament_33_level3"] = "item_armament_33",
    ["item_armament_34"] = "item_armament_34",
    ["item_armament_35"] = "item_armament_35",
    ["item_armament_36"] = "item_armament_36",
    ["item_armament_37"] = "item_armament_37",
    ["item_armament_38"] = "item_armament_38"
}

function HasAnyAvailableInventorySpace(hero)
    for i = 0, 5 do
        local item = hero:GetItemInSlot(i)
        if item == nil then
            return true
        end
    end
    return false
end

function CbtfGameMode:ExecuteOrderFilter(filterTable)
    --print("ExecuteOrderFilter begin")
    --for k, v in pairs( filterTable ) do
    --print("EO: " .. k .. " " .. tostring(v) )
    --end
    --print("ExecuteOrderFilter end")
    --entindex_ability
    --sequence_number_const
    --queue
    --units
    --entindex_target
    --position_z
    --position_x
    --order_type
    --position_y
    --issuer_player_id_const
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
                -- print(itemname_s)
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
local function EnsureCommanderHeroAsync(pid, playerPos)
    if not playerPos or not PlayerS[playerPos] then
        return
    end
    local player = PlayerResource:GetPlayer(pid)
    local assigned = PlayerResource:GetSelectedHeroEntity(pid) or (player and player:GetAssignedHero())
    if IsValidEntity(assigned) then
        PlayerS[playerPos].Hero = assigned
        assigned:SetControllableByPlayer(pid, true)
        return
    end
    if PlayerResource:HasSelectedHero(pid) or PlayerS[playerPos]._creatingHero then
        return
    end
    if GameRules:State_Get() < DOTA_GAMERULES_STATE_GAME_IN_PROGRESS then
        if player then
            player:MakeRandomHeroSelection()
        end
        return
    end
    PlayerS[playerPos]._creatingHero = true
    local heroName = GetRandomCommanderName()
    PrecacheUnitByNameAsync(
        heroName,
        function()
            if PlayerS[playerPos] then
                PlayerS[playerPos]._creatingHero = false
            end
            local p = PlayerResource:GetPlayer(pid)
            local existing = PlayerResource:GetSelectedHeroEntity(pid) or (p and p:GetAssignedHero())
            if IsValidEntity(existing) then
                if PlayerS[playerPos] then
                    PlayerS[playerPos].Hero = existing
                    existing:SetControllableByPlayer(pid, true)
                end
                return
            end
            if PlayerResource:HasSelectedHero(pid) then
                return
            end
            if p and PlayerS[playerPos] and not IsValidEntity(PlayerS[playerPos].Hero) then
                PlayerS[playerPos].Hero = CreateHeroForPlayer(heroName, p)
                if IsValidEntity(PlayerS[playerPos].Hero) then
                    PlayerS[playerPos].Hero:SetControllableByPlayer(pid, true)
                end
            end
        end,
        pid
    )
end

--触发事件 游戏规则改变
function CbtfGameMode:OnGameRulesStateChange(keys)
    -- print("OnGameRulesStateChange")
    -- DeepPrintTable(keys)    --详细打印传递进来的表
    --获取游戏进度
    local newState = GameRules:State_Get()
    if newState == DOTA_GAMERULES_STATE_INIT then
        --初始化
        runTable()
    elseif newState == DOTA_GAMERULES_STATE_HERO_SELECTION then
        --开始选择英雄
        _G.PlayerCount =
            PlayerResource:GetPlayerCountForTeam(DOTA_TEAM_GOODGUYS) +
            PlayerResource:GetPlayerCountForTeam(DOTA_TEAM_BADGUYS)
        if _G.PlayerCount < 4 then
            _G.Rank_mode = false
        end
        local PlayerPosition1 = 0
        local PlayerPosition2 = 4
        for i = 0, _G.PlayerCount - 1 do
            if PlayerResource:GetTeam(i) == DOTA_TEAM_GOODGUYS then
                PlayerPosition1 = PlayerPosition1 + 1
                 --位置1-4
                CbtfGameMode:InitPlayer(i, PlayerPosition1)
            end
            if PlayerResource:GetTeam(i) == DOTA_TEAM_BADGUYS then
                PlayerPosition2 = PlayerPosition2 + 1
                 --位置5-8
                CbtfGameMode:InitPlayer(i, PlayerPosition2)
            end
        end
        GameRules.LeftPlayerCount = PlayerResource:GetPlayerCountForTeam(DOTA_TEAM_GOODGUYS)
        GameRules.RightPlayerCount = PlayerResource:GetPlayerCountForTeam(DOTA_TEAM_BADGUYS)
        GameRules.LeftLife = math.ceil(_G.PlayerCount / 2)
        GameRules.RightLife = GameRules.LeftLife
        chushihua:SpawnBuildBase() --刷王和地基等物体
        -- print(GameRules.LeftLife)
        --总兵力默认
        GameRules.LeftScore = 0
        GameRules.RightScore = 0
        NetTableSync:SyncPlayers()
    elseif newState == DOTA_GAMERULES_STATE_STRATEGY_TIME then
        for _, i in pairs(AllPlayers) do
            local pid = PlayerS[i].playerid
            if not PlayerResource:HasSelectedHero(pid) then
                local player = PlayerResource:GetPlayer(pid)
                if player then
                    player:MakeRandomHeroSelection()
                end
            end
        end
    elseif newState == DOTA_GAMERULES_STATE_PRE_GAME then
        --游戏准备
        for _, i in pairs(AllPlayers) do
            local pid = PlayerS[i].playerid
            if not PlayerResource:HasSelectedHero(pid) then
                local player = PlayerResource:GetPlayer(pid)
                if player then
                    player:MakeRandomHeroSelection()
                end
            end
        end
        --GameRules:SendCustomMessage("#ConfirmList", -1, 0)
        playerstarts:playertable()
    elseif newState == DOTA_GAMERULES_STATE_GAME_IN_PROGRESS then
        --游戏开始
        _G.Match_id = RandomInt(100000000, 999999999)
        -- print(_G.Match_id)
        for _, i in pairs(AllPlayers) do
            local pid = PlayerS[i].playerid
            --local Player = PlayerResource:GetPlayer(pid)
            --test
            EnsureCommanderHeroAsync(pid, i)
            local lib_ent = Entities:FindByName(nil, "player_" .. tostring(i) .. "_farmer_4") --player_i_lib
            PlayerS[i].Lib =
                UnitManager:CreateUnitByName(
                "npc_dummy_lib",
                lib_ent:GetAbsOrigin(),
                false,
                pid,
                PlayerResource:GetTeam(pid)
            )
            PlayerS[i].Lib:SetControllableByPlayer(pid, true)
            PlayerS[i].Lib:SetContextThink(
                DoUniqueString("lib"),
                function()
                    if IsValidEntity(PlayerS[i].Hero) then
                        PlayerS[i].Lib:SetOwner(PlayerS[i].Hero)
                    end
                    PlayerS[i].Lib:SetControllableByPlayer(pid, true)
                    return 2
                end,
                2
            )

            local pig_ent = Entities:FindByName(nil, "player_" .. tostring(i) .. "_farmer_3") --player_i_lib
            PlayerS[i].Pig =
                UnitManager:CreateUnitByName(
                "npc_dummy_pig",
                pig_ent:GetAbsOrigin(),
                false,
                pid,
                PlayerResource:GetTeam(pid)
            )
            PlayerS[i].Pig:SetControllableByPlayer(pid, true)
            PlayerS[i].Pig:SetContextThink(
                DoUniqueString("pig"),
                function()
                    if IsValidEntity(PlayerS[i].Hero) then
                        PlayerS[i].Pig:SetOwner(PlayerS[i].Hero)
                    end
                    PlayerS[i].Pig:SetControllableByPlayer(pid, true)
                    return 2
                end,
                2
            )

            local banner_ent = Entities:FindByName(nil, "player_" .. tostring(i) .. "_farmer_2") --player_i_lib
            PlayerS[i].Banner =
                UnitManager:CreateUnitByName(
                "npc_dummy_banner",
                banner_ent:GetAbsOrigin(),
                false,
                pid,
                PlayerResource:GetTeam(pid)
            )
            PlayerS[i].Banner:SetControllableByPlayer(pid, true)
            if PlayerResource:GetTeam(pid) == DOTA_TEAM_BADGUYS then
                PlayerS[i].Banner:SetOriginalModel("models/props_teams/banner_dire_small.vmdl")
            end
            PlayerS[i].Banner:SetContextThink(
                DoUniqueString("banner"),
                function()
                    if IsValidEntity(PlayerS[i].Hero) then
                        PlayerS[i].Banner:SetOwner(PlayerS[i].Hero)
                    end
                    PlayerS[i].Banner:SetControllableByPlayer(pid, true)
                    return 2
                end,
                2
            )

            for x, v in pairs(PlayerS[i].Build) do
                if IsValidEntity(v) then
                    v:SetBaseManaRegen(20)
                end
            end
        end
        -- print("Player game begin")  --玩家开始游戏
        -- 计时器
        local last_time = GameRules:GetGameTime()
        SetLastTime(last_time, 1)
        SetLastTime(last_time, 2)
        NetTableSync:SyncRound(GetRound(), last_time, RoundThinker_Period)
        NetTableSync:SyncPlayers()
        self:StartGlobalThink(last_time)
    end
end
CustomMessage = false
--触发事件 单位重生和创建
function CbtfGameMode:OnNPCSpawned(keys)
    local trigger_unit = EntIndexToHScript(keys.entindex)
    if not trigger_unit or not IsValidEntity(trigger_unit) then
        return
    end
    local trigger_unit_team_number = trigger_unit:GetTeamNumber()
    --设置新生单位的朝向
    if trigger_unit_team_number == DOTA_TEAM_GOODGUYS then
        trigger_unit:SetForwardVector((Vector(2000, 0, 0) - Vector(-2000, 0, 0)):Normalized())
     --朝右
    end
    if trigger_unit_team_number == DOTA_TEAM_BADGUYS then
        trigger_unit:SetForwardVector((Vector(-2000, 0, 0) - Vector(2000, 0, 0)):Normalized())
     --朝左
    end

    --是英雄的话 传送到开始点
    if trigger_unit:IsRealHero() == true then
        --trigger_unit.Player=player
        local pid = trigger_unit:GetPlayerOwnerID()
        print("testpid" .. pid)
        local PlayerPosition = PlayerCalc:GetPlayerPositionByID(pid)
        if not PlayerPosition or not PlayerS[PlayerPosition] then
            return
        end
        if IsValidEntity(PlayerS[PlayerPosition].Hero) and PlayerS[PlayerPosition].Hero ~= trigger_unit then
            UTIL_Remove(trigger_unit)
            return
        end
        if trigger_unit._commanderInited then
            return
        end
        trigger_unit._commanderInited = true
        -- print("The player ID of that hero is " .. tostring(pid))
        PlayerS[PlayerPosition].Hero = trigger_unit

        local tp = trigger_unit:GetItemInSlot(15)
        if tp then
            UTIL_Remove(tp)
        end

        if not CustomMessage then
            CustomMessage = true
            ShowCustomHeaderMessage("#SelectTime", pid, PlayerS[PlayerPosition].Hero:entindex(), 5)
        end
        -- CustomUI:DynamicHud_Create(pid,"crystalshop","file://{resources}/layout/custom_game/crystalshop.xml",nil)
        -- CustomUI:DynamicHud_Create(pid,"playerstates","file://{resources}/layout/custom_game/playerstates.xml",nil)
        -- CustomUI:DynamicHud_Create(pid,"showmessage","file://{resources}/layout/custom_game/showmessage.xml",nil)

        playerstarts:init(trigger_unit)
        GameRules:GetGameModeEntity():SetContextThink(
            DoUniqueString("telepor_later"),
            function()
                if IsValidEntity(trigger_unit) then
                    local lateTp = trigger_unit:GetItemInSlot(15)
                    if lateTp then
                        UTIL_Remove(lateTp)
                    end
                    FindClearSpaceForUnit(trigger_unit, PlayerS[PlayerPosition].StartPoint, true)
                end
            end,
            0.1
        )
         --传送到开始点
        PlayerS[PlayerPosition].Hero = trigger_unit --传递参数给玩家表
        PlayerResource:SetCameraTarget(pid, trigger_unit) --锁定并移动镜头
        GameRules:GetGameModeEntity():SetContextThink(
            DoUniqueString("camera_later"),
            function()
                PlayerResource:SetCameraTarget(pid, nil)
            end,
            2
        )
         --2秒后解锁

        trigger_unit:SetAbilityPoints(0) --取消技能点
        --local j=0
        -- for j = 0,15,1 do
        -- 	local temp=trigger_unit:GetAbilityByIndex(j) --获取技能实体

        -- 	if temp then
        -- 		temp:SetLevel(1)                     --设置技能等级
        -- 	end

        -- end
        for i = trigger_unit:GetAbilityCount() - 1, 0, -1 do
            local ability = trigger_unit:GetAbilityByIndex(i)
            if ability ~= nil then
                local abName = ability:GetAbilityName()
                if
                    string.find(abName, "special_bonus_") or
                        (abName ~= "fakabing" and not string.find(abName, "^tunbing_") and
                            not string.find(abName, "^legion_"))
                 then
                    trigger_unit:RemoveAbility(abName)
                else
                    ability:SetLevel(1)
                end
            end
        end
    end
end

function GameWinner(winner_team)
    local king
    _G.WinnerTeam = winner_team
    if winner_team == DOTA_TEAM_GOODGUYS then
        king = king_right
    end
    if winner_team == DOTA_TEAM_BADGUYS then
        king = king_left
    end
    GameRules:SetGameWinner(winner_team)
    for _, i in pairs(AllPlayers) do
        local pid = PlayerCalc:GetPlayerIDByPosition(i)
        PlayerResource:SetCameraTarget(pid, king)
    end
    CustomUI:DynamicHud_Create(-1, "end_screen", "file://{resources}/layout/custom_game/end_screen.xml", nil)
    ComputeAndSendPlayerStates()
end
--单位被杀死
NoDeathAnimationUnitNameTable = {
    "npc_unit_G4_00_BZ",
    "npc_unit_G4_10_BZ",
    "npc_unit_G4_11_BZ",
    "npc_unit_R7_00_BZ",
    "npc_unit_R7_10_BZ"
}
function IsNoDeathAnimation(unit)
    if unit then
        for i, v in pairs(NoDeathAnimationUnitNameTable) do
            if unit:GetUnitName() == v then
                return true
            end
        end
    end
    return false
end
function CbtfGameMode:OnEntityKilled(keys)
    local killed_unit = EntIndexToHScript(keys.entindex_killed)
    local killing_unit = EntIndexToHScript(keys.entindex_attacker)

    if killing_unit and killed_unit then
        local killed_player = killed_unit:GetPlayerOwnerID()
        local killing_player = killing_unit:GetPlayerOwnerID()
        if killing_player ~= -1 and killed_player ~= -1 then
            if not HasLabel(killed_unit, "SummonUnit") then
                local PlayerPosition = PlayerCalc:GetPlayerPositionByID(killing_player)
                PlayerS[PlayerPosition].MVP_KillCount = PlayerS[PlayerPosition].MVP_KillCount + 1
            end
        end
    end
    if killed_unit == king_left then
        GameWinner(DOTA_TEAM_BADGUYS)
    end
    if killed_unit == king_right then
        GameWinner(DOTA_TEAM_GOODGUYS)
    end
    if killed_unit then
        if IsNoDeathAnimation(killed_unit) then
            killed_unit:SetAbsOrigin(killed_unit:GetAbsOrigin() + Vector(0, 0, -1000))
        end
    end
end

function CbtfGameMode:OnEvent(keys)
    -- print("---------- UnKnow Dota Event ----------")
    -- DeepPrintTable(keys)
end

--记分牌
function CbtfGameMode:UpdateScoreboard()
    NetTableSync:SyncPlayers()
end
--初始化玩家
function CbtfGameMode:InitPlayer(PlayerID, PlayerPosition)
    PlayerCalc:SetPlayerIDPosition(PlayerID, PlayerPosition)
    if PlayerS[PlayerPosition] == nil then --用位置来代替玩家ID
        PlayerS[PlayerPosition] = {}
        PlayerS[PlayerPosition].playerid = PlayerID
        table.insert(AllPlayers, PlayerPosition) --加入全部玩家队伍

        local start_ent = Entities:FindByName(nil, "portal" .. tostring(PlayerPosition))
        local start_point = start_ent:GetAbsOrigin()

        PlayerS[PlayerPosition].StartPoint = start_point

        PlayerS[PlayerPosition].Lumber = 0 --定义初始木材  0
        PlayerS[PlayerPosition].CurFood = 1 --初始当前人口1
        PlayerS[PlayerPosition].FullFood = 16 --初始最大人口16            每次提升8
        PlayerS[PlayerPosition].FarmerNum = 1 --初始采集者数量 1         最多为8
        PlayerS[PlayerPosition].Tech = 0 --初始采集科技等级        最多为8
        PlayerS[PlayerPosition].Score = 0 --初始兵力
        PlayerS[PlayerPosition].BaseIncome = 100 --初始基础收入
        PlayerS[PlayerPosition].Income = 0 --初始额外收入
        PlayerS[PlayerPosition].Arms = 0 --初始军备
        --print(PlayerS[PlayerPosition].Gold)
        --print("player"..tostring(i).." gold is  "..PlayerS[PlayerPosition].Gold)
        PlayerS[PlayerPosition].HireRoad = PlayerPosition --玩家默认的雇佣兵进攻路线
        PlayerS[PlayerPosition].Unit = {} --玩家单位
        PlayerS[PlayerPosition].Farmer = {} --玩家采集者单位
        PlayerS[PlayerPosition].Build = {} --玩家的建筑
        PlayerS[PlayerPosition].NewBuild = {} --未出兵的建筑
        PlayerS[PlayerPosition].Hire = {} --玩家的佣兵
        PlayerS[PlayerPosition].NewHire = {}
        PlayerS[PlayerPosition].ItemNum = 0 --可拥有道具数量
        PlayerS[PlayerPosition].Abhere = false --固守状态
        PlayerS[PlayerPosition].BuildTable = {"Q", "W", "E", "D", "F", "G", "R", "X"}
        PlayerS[PlayerPosition].TechLevel = 0 --科技等级

        PlayerS[PlayerPosition].ADLevel = 0 --王攻击强化等级
        PlayerS[PlayerPosition].HLevel = 0 --王生命强化等级
        PlayerS[PlayerPosition].HRLevel = 0 --王回复强化等级

        PlayerS[PlayerPosition].ranking_score = 0
        PlayerS[PlayerPosition].ranking_rank = 0
        PlayerS[PlayerPosition].ranking_total = 0
        PlayerS[PlayerPosition].ranking_per = 100
        PlayerS[PlayerPosition].ranking_level = 1
        PlayerS[PlayerPosition].ranking_appellation = 1
        --MVP系统
        PlayerS[PlayerPosition].MVP_DamageToKing = 0 --对王的伤害量
        PlayerS[PlayerPosition].MVP_BreakGold = 0 --突破总奖励
        PlayerS[PlayerPosition].MVP_KillCount = 0 --击杀
        PlayerS[PlayerPosition].MVP_TotalLumer = 0 --总水晶
        PlayerS[PlayerPosition].MVP_TotalGold = 0 --总金钱

        PlayerS[PlayerPosition].Abandon = false
        PlayerS[PlayerPosition].AbandonRound = 0
        --HEX系统
        PlayerS[PlayerPosition].hex_Q3 = false

        --玩家设置
        PlayerS[PlayerPosition].show_damage_message = false --显示真实伤害
        --测试模式
        if _G.test_mode then
            PlayerS[PlayerPosition].Gold = 99999
            PlayerS[PlayerPosition].Lumber = 10000
            PlayerS[PlayerPosition].Score = 20000
        end
        CrystalShop:SyncPlayerStock(PlayerPosition)
    end
end

--玩家重连
function CbtfGameMode:OnPlayerReconnected(keys)
    --DeepPrintTable(keys)    --详细打印传递进来的表
    local nReconnectedPlayerID = keys.PlayerID
    if GameRules:State_Get() >= DOTA_GAMERULES_STATE_HERO_SELECTION then --判断是否进入了游戏
        -- print("Reconnected Player is "..keys.PlayerID)
        local PlayerPosition = PlayerCalc:GetPlayerPositionByID(nReconnectedPlayerID)
        if not PlayerPosition or not PlayerS[PlayerPosition] then
            return
        end
        if not IsValidEntity(PlayerS[PlayerPosition].Hero) then
            EnsureCommanderHeroAsync(nReconnectedPlayerID, PlayerPosition)
        else
            -- CustomUI:DynamicHud_Create(nReconnectedPlayerID,"crystalshop","file://{resources}/layout/custom_game/crystalshop.xml",nil)
            -- CustomUI:DynamicHud_Create(nReconnectedPlayerID,"playerstates","file://{resources}/layout/custom_game/playerstates.xml",nil)
            -- CustomUI:DynamicHud_Create(nReconnectedPlayerID,"showmessage","file://{resources}/layout/custom_game/showmessage.xml",nil)
        end

        PlayerS[PlayerPosition].show_damage_message = false --显示真实伤害

        GameRules:GetGameModeEntity():SetContextThink(
            DoUniqueString("OnPlayerReconnected"),
            function()
                local build_table = Entities:FindAllByClassname("npc_dota_creature")
                for i, build in pairs(build_table) do
                    if build:HasAbility("ability_farmer") then
                        local ab = build:FindAbilityByName("ability_farmer")
                        build:RemoveModifierByName("modifier_farmer_partic")
                        ab:ApplyDataDrivenModifier(build, build, "modifier_farmer_partic", {})
                    end
                    if build:HasAbility("effect_build_left") then
                        local ab = build:FindAbilityByName("effect_build_left")
                        build:RemoveModifierByName("modifier_farmer_partic")
                        ab:ApplyDataDrivenModifier(build, build, "modifier_farmer_partic", {})
                    end
                    if build:HasAbility("effect_build_right") then
                        local ab = build:FindAbilityByName("effect_build_right")
                        build:RemoveModifierByName("modifier_farmer_partic")
                        ab:ApplyDataDrivenModifier(build, build, "modifier_farmer_partic", {})
                    end
                    if build:HasAbility("portal") then
                        local ab = build:FindAbilityByName("portal")
                        build:RemoveModifierByName("modifier_portal_partic")
                        ab:ApplyDataDrivenModifier(build, build, "modifier_portal_partic", {})
                    end
                end
            end,
            2
        )

        PlayerResource:SetCameraTarget(nReconnectedPlayerID, nil) --解锁镜头
    end
end

--建立带有默认值的表
function table_new(n)
    local mt = {}
    function mt.__index()
        return n
    end
    function mt.__call(t, nt)
        mt.__call = nil
        --print(nt)
        return setmetatable(nt, mt)
    end
    return setmetatable({}, mt)
end

-- --伤害事件
-- function CbtfGameMode:OnEntityHurt(keys)
-- 	DeepPrintTable(keys)    --详细打印传递进来的表
-- end

-- --添加伤害事件
-- function CbtfGameMode:ExecuteOrderFilter( filterTable )
-- 	print("ExecuteOrderFilter begin")
-- 	for k, v in pairs( filterTable ) do
-- 		print("EO: " .. k .. " " .. tostring(v) )
-- 	end
-- 	print("ExecuteOrderFilter end")
-- 	return true
-- end

--[[
攻防相克表
攻击类型   混乱 L 普通攻击 B 魔法攻击 M 穿刺攻击 P  攻城攻击 S 英雄 H
护甲类型   重甲 Z  中甲 S   轻甲 W  坚甲城甲 C   无甲 B   英雄 H

技能名字AL 混乱  AB普通  AM魔法 AP穿刺 AS攻城 AH英雄
		DZ 重甲  DS中甲  DW轻甲 DC城甲 DB无甲 DH英雄

]]
function runTable()
    AandD_table =
        table_new(1) {
        BZ = 0.9,
        BS = 1.3,
        BW = 0.8,
        BC = 0.9,
        BB = 1,
        BH = 0.85,
        PZ = 0.8,
        PS = 1,
        PW = 1.3,
        PC = 0.8,
        PB = 1,
        PH = 0.85,
        MZ = 1.3,
        MS = 0.8,
        MW = 1.1,
        MC = 0.7,
        MB = 1,
        MH = 0.85,
        SZ = 0.9,
        SS = 0.9,
        SW = 0.8,
        SC = 1.3,
        SB = 1,
        SH = 0.85,
        LZ = 1.1,
        LS = 1.1,
        LW = 1.1,
        LC = 1.1,
        LB = 1.1,
        LH = 1.1,
        HZ = 1,
        HS = 1,
        HW = 1,
        HC = 1,
        HB = 1,
        HH = 1
    }

    rawset(_G, "AandD_table", AandD_table) --声明全局变量

    -- print(AandD_table)

    --if AllTypes == nil then
    --AllTypes = { Q={},W={},E={},"D"={},"F"={},"R"={} }
    --	AllTypes = {}
    --end
    --	AllTypes = {
    --				Q={},
    --				W={},
    --				}
    --AllTypes["Q"] = {}
    --AllTypes["W"] = {}

    --AllTypes["Q"][1] = "Q1_00"

    --AllTypes["W"][1] = "W1_00"
    --rawset(_G, 'AllTypes', AllTypes) --声明全局变量
    --print(getmetatable(_G).__index)
    --print(getmetatable(_ENV).__newindex)
end
