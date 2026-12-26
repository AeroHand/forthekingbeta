local BossControl = {}

boss_left_controllable = boss_left_controllable or -1
boss_right_controllable = boss_right_controllable or -1

-- 重连只补发己方已确认的控制者，不重新授权，也不拉动视角。
function BossControl.syncPlayer(pid)
    local team = PlayerResource:GetTeam(pid)
    local owner
    if team == DOTA_TEAM_GOODGUYS then
        owner = boss_left_controllable
    elseif team == DOTA_TEAM_BADGUYS then
        owner = boss_right_controllable
    end
    if not owner or owner < 0 then return end
    local player = PlayerResource:GetPlayer(pid)
    if IsValidEntity(player) then
        CustomGameEventManager:Send_ServerToPlayer(player, "updatebosscontrollable", {player = owner, team = team})
    end
end

function SetBossControllable(position)
    local state = position and PlayerS[position]
    if not state then return end
    local pid = state.playerid
    local boss
    if position <= 4 then boss = king_left else boss = king_right end
    if not IsValidEntity(boss) then return end
    local team = PlayerResource:GetTeam(pid)
    if boss:GetTeamNumber() ~= team then return end

    boss:SetControllableByPlayer(pid, true)
    if position <= 4 then boss_left_controllable = pid else boss_right_controllable = pid end
    CustomGameEventManager:Send_ServerToAllClients("updatebosscontrollable", {player = pid, team = team})
    return boss
end

function SetBossControllableEvent(_, keys)
    local pid = keys.PlayerID
    if not pid or GameRules:State_Get() >= DOTA_GAMERULES_STATE_POST_GAME then return end
    local boss = SetBossControllable(PlayerCalc:GetPlayerPositionByID(pid))
    if not boss then return end
    PlayerResource:SetCameraTarget(pid, boss)
    -- 连点只保留本人的最后一次解锁，结算镜头由 GameWinner 接管。
    GameRules:GetGameModeEntity():SetContextThink("boss_camera_" .. pid, function()
        if GameRules:State_Get() < DOTA_GAMERULES_STATE_POST_GAME then
            PlayerResource:SetCameraTarget(pid, nil)
        end
    end, 0.2)
end

return BossControl
