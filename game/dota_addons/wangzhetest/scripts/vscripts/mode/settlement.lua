local wushuang = require("md5")
local json = require("dkjson")
local ENABLE_LEGACY_RANK_HTTP = false

function GetPlayerLevelAndAppellation(score, rank, per)
    local level = 101 - math.ceil((per or 1) * 100)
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
local function calculateResults()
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
    return MVP, MVP_PlayerPosition, rank_add_score, damagetoking_team1, damagetoking_team2
end

local function sendResults(MVP, MVP_PlayerPosition, rank_add_score, damagetoking_team1, damagetoking_team2)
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

function ComputeAndSendPlayerStates()
    if GetRound() < 10 then
        _G.Rank_mode = false
    end
    if _G.test_mode then
        _G.Rank_mode = false
    end
    sendResults(calculateResults())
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
    if IsValidEntity(king) then
        for _, i in pairs(AllPlayers) do
            local pid = PlayerCalc:GetPlayerIDByPosition(i)
            PlayerResource:SetCameraTarget(pid, king)
        end
    end
    CustomUI:DynamicHud_Create(-1, "end_screen", "file://{resources}/layout/custom_game/end_screen.xml", nil)
    ComputeAndSendPlayerStates()
end
