local RoundClock = {}

local function defeatKing(king, attacker)
    if not IsValidEntity(king) or not king:IsAlive() then return end
    king:RemoveModifierByName("modifier_never_dead")
    king:Kill(nil, IsValidEntity(attacker) and attacker or nil)
end

-- 按回合边界的连接状态判定，延迟执行期间不重新取样。
local function checkAbandonment()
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
            local team = PlayerResource:GetTeam(pid)
            if team == DOTA_TEAM_GOODGUYS then
                team2_win = false
            end
            if team == DOTA_TEAM_BADGUYS then
                team1_win = false
            end
        end
    end
    if _G.PlayerCount == playercount or not (team1_win or team2_win) then return end
    GameRules:GetGameModeEntity():SetContextThink(
        DoUniqueString("abandon_game"),
        function()
            if GameRules:State_Get() >= DOTA_GAMERULES_STATE_POST_GAME then return end
            if is_all_abandoned then
                _G.Rank_mode = false
            end
            if team1_win then
                defeatKing(king_right, king_left)
            end
            if team2_win then
                defeatKing(king_left, king_right)
            end
            return nil
        end,
        15
    )
end

function RoundClock:StartGlobalThink(startTime)
    local last_time = startTime or GameRules:GetGameTime()
    self._roundLastTime = last_time
    EventRegistry:SetGameThink(
        "GlobalThink",
        function()
            if IsServer() then
                local state = GameRules:State_Get()
                if state == DOTA_GAMERULES_STATE_GAME_IN_PROGRESS or state == DOTA_GAMERULES_STATE_PRE_GAME then
                    local now = GameRules:GetGameTime()
                    RoundThinker(now)
                    if now - last_time >= RoundThinker_Period then
                        last_time = now
                        self._roundLastTime = last_time
                        NetTableSync:SyncRound(GetRound(), last_time, RoundThinker_Period)
                        NetTableSync:SyncPlayers()
                        EmitGlobalSound("Tutorial.Quest.complete_01") -- game_sounds_music_tutorial中的音乐
                        checkAbandonment()
                    end
                elseif state >= DOTA_GAMERULES_STATE_POST_GAME then
                    return nil
                end
            end
            return 0.05
        end,
        0.05
    )
end

return RoundClock
