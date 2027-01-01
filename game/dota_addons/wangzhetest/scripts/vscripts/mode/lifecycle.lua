local Lifecycle = {}
local kingControl = require("mode/king_control")
local KingSpawn = require("mode/king_spawn")
local MissAlert = require("systems/miss_alert")
local support = require("mode/support_units")
local reroll = require("building/reroll")

-- 只有确实缺英雄时才返回可补选的玩家。第二个返回值是引擎已分配、可直接授权的英雄。
local function resolveCommander(pid, state)
    local player = PlayerResource:GetPlayer(pid)
    local selected = PlayerResource:GetSelectedHeroEntity(pid)
    if IsValidEntity(selected) then return nil, selected end
    if not IsValidEntity(player) then return end
    local assigned = player:GetAssignedHero()
    if IsValidEntity(assigned) then return nil, assigned end
    -- npc_spawned 可能先于引擎查询结果登记英雄，无需重复授权。
    if not IsValidEntity(state.Hero) then return player end
end

local function bindCommander(state, hero)
    state.Hero = hero
    hero:SetControllableByPlayer(state.playerid, true)
    support.restore(state)
end

local function EnsureCommanderHeroAsync(pid, playerPos)
    local state = PlayerS[playerPos]
    if not state or state.playerid ~= pid then return end
    local player, existing = resolveCommander(pid, state)
    if existing then bindCommander(state, existing) end
    if not player or PlayerResource:HasSelectedHero(pid) or state._creatingHero then return end
    if GameRules:State_Get() < DOTA_GAMERULES_STATE_GAME_IN_PROGRESS then
        player:MakeRandomHeroSelection()
        return
    end
    state._creatingHero = true
    local heroName = GetRandomCommanderName()
    PrecacheUnitByNameAsync(
        heroName,
        function()
            if PlayerS[playerPos] ~= state or state.playerid ~= pid then return end
            state._creatingHero = false
            if GameRules:State_Get() >= DOTA_GAMERULES_STATE_POST_GAME then return end
            local current, hero = resolveCommander(pid, state)
            if current and not PlayerResource:HasSelectedHero(pid) then
                hero = CreateHeroForPlayer(heroName, current)
            end
            if IsValidEntity(hero) then bindCommander(state, hero) end
        end,
        pid
    )
end

local function selectMissingHeroes()
    for _, position in pairs(AllPlayers) do
        local state = PlayerS[position]
        local pid = state and state.playerid
        if pid and not PlayerResource:HasSelectedHero(pid) and not state._creatingHero then
            local player = resolveCommander(pid, state)
            if player then player:MakeRandomHeroSelection() end
        end
    end
end

-- 观战席也占用 PlayerID。保留原本按 ID 递增分配路线的顺序，只给对战双方分配位置。
local function initRoster(mode)
    local left = PlayerResource:GetPlayerCountForTeam(DOTA_TEAM_GOODGUYS)
    local right = PlayerResource:GetPlayerCountForTeam(DOTA_TEAM_BADGUYS)
    _G.PlayerCount = left + right
    if _G.PlayerCount < 4 then _G.Rank_mode = false end
    local assignedLeft, assignedRight = 0, 0
    for pid = 0, DOTA_MAX_PLAYERS - 1 do
        if assignedLeft == left and assignedRight == right then break end
        local team = PlayerResource:IsValidPlayerID(pid) and PlayerResource:GetTeam(pid)
        if team == DOTA_TEAM_GOODGUYS and assignedLeft < left then
            assignedLeft = assignedLeft + 1
            mode:InitPlayer(pid, assignedLeft)
        elseif team == DOTA_TEAM_BADGUYS and assignedRight < right then
            assignedRight = assignedRight + 1
            mode:InitPlayer(pid, 4 + assignedRight)
        end
    end
    GameRules.LeftPlayerCount = left
    GameRules.RightPlayerCount = right
    GameRules.LeftLife = math.ceil(_G.PlayerCount / 2)
    GameRules.RightLife = GameRules.LeftLife
end

function Lifecycle:OnGameRulesStateChange(keys)
    --获取游戏进度
    local newState = GameRules:State_Get()
    if newState == DOTA_GAMERULES_STATE_INIT then
        --初始化
        runTable()
    elseif newState == DOTA_GAMERULES_STATE_HERO_SELECTION then
        initRoster(self)
        KingSpawn:SpawnKings() --生成双王
        if MissAlert and MissAlert.ensure then MissAlert.ensure() end
        --总兵力默认
        GameRules.LeftScore = 0
        GameRules.RightScore = 0
        NetTableSync:SyncPlayers()
    elseif newState == DOTA_GAMERULES_STATE_STRATEGY_TIME then
        selectMissingHeroes()
    elseif newState == DOTA_GAMERULES_STATE_PRE_GAME then
        selectMissingHeroes()
        playerstarts:playertable()
    elseif newState == DOTA_GAMERULES_STATE_GAME_IN_PROGRESS then
        --游戏开始
        _G.Match_id = RandomInt(100000000, 999999999)
        for _, i in pairs(AllPlayers) do
            local pid = PlayerS[i].playerid
            EnsureCommanderHeroAsync(pid, i)
            support.spawn(i, PlayerS[i])

            for _, v in pairs(PlayerS[i].Build) do
                if IsValidEntity(v) then
                    reroll.releaseOpeningLock(v)
                    v:SetBaseManaRegen(20)
                end
            end
        end
        -- 计时器
        local last_time = GameRules:GetGameTime()
        SetLastTime(last_time, 1)
        SetLastTime(last_time, 2)
        NetTableSync:SyncRound(GetRound(), last_time, RoundThinker_Period)
        NetTableSync:SyncPlayers()
        self:StartGlobalThink(last_time)
    end
end

local reconnectEffects = {
    {"ability_farmer", "modifier_farmer_partic"},
    {"effect_build_left", "modifier_farmer_partic"},
    {"effect_build_right", "modifier_farmer_partic"},
    {"portal", "modifier_portal_partic"},
}

-- 同帧重连可共享全图特效刷新。按玩家覆盖延时任务，给客户端留足加载时间。
local lastEffectRefresh
local function restoreHud(pid, position)
    local player = PlayerS[position]
    if not player or player.playerid ~= pid or GameRules:State_Get() >= DOTA_GAMERULES_STATE_POST_GAME then return end
    kingControl.syncPlayer(pid)
    support.restore(player)
    local now = GameRules:GetGameTime()
    if now == lastEffectRefresh then return end
    lastEffectRefresh = now
    for _, build in pairs(Entities:FindAllByClassname("npc_dota_creature")) do
        for _, effect in ipairs(reconnectEffects) do
            local ability = build:FindAbilityByName(effect[1])
            if ability then
                build:RemoveModifierByName(effect[2])
                ability:ApplyDataDrivenModifier(build, build, effect[2], {})
            end
        end
    end
end

function Lifecycle:OnPlayerReconnected(keys)
    local phase = GameRules:State_Get()
    if phase < DOTA_GAMERULES_STATE_HERO_SELECTION or phase >= DOTA_GAMERULES_STATE_POST_GAME then return end
    local pid = keys.PlayerID
    local position = pid and PlayerCalc:GetPlayerPositionByID(pid)
    local player = position and PlayerS[position]
    if not player then return end
    if not IsValidEntity(player.Hero) then
        EnsureCommanderHeroAsync(pid, position)
    end
    player.show_damage_message = false
    if CombatSystem and CombatSystem.RefreshDamageMessageViewers then
        CombatSystem:RefreshDamageMessageViewers()
    end
    GameRules:GetGameModeEntity():SetContextThink("reconnect_hud_" .. pid, function() restoreHud(pid, position) end, 2)
    PlayerResource:SetCameraTarget(pid, nil)
end

return Lifecycle
