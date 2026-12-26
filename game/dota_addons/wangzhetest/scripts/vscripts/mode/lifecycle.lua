local Lifecycle = {}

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

local function spawnSupport(position, pid, field, kind, marker)
    local origin = Entities:FindByName(nil, "player_" .. position .. "_farmer_" .. marker):GetAbsOrigin()
    local team = PlayerResource:GetTeam(pid)
    local unit = UnitManager:CreateUnitByName("npc_dummy_" .. kind, origin, false, pid, team)
    PlayerS[position][field] = unit
    unit:SetControllableByPlayer(pid, true)
    if field == "Banner" and team == DOTA_TEAM_BADGUYS then
        unit:SetOriginalModel("models/props_teams/banner_dire_small.vmdl")
    end
    unit:SetContextThink(DoUniqueString(kind), function()
        local player = PlayerS[position]
        if IsValidEntity(player.Hero) then player[field]:SetOwner(player.Hero) end
        player[field]:SetControllableByPlayer(pid, true)
        return 2
    end, 2)
end

function Lifecycle:OnGameRulesStateChange(keys)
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
                self:InitPlayer(i, PlayerPosition1)
            end
            if PlayerResource:GetTeam(i) == DOTA_TEAM_BADGUYS then
                PlayerPosition2 = PlayerPosition2 + 1
                 --位置5-8
                self:InitPlayer(i, PlayerPosition2)
            end
        end
        GameRules.LeftPlayerCount = PlayerResource:GetPlayerCountForTeam(DOTA_TEAM_GOODGUYS)
        GameRules.RightPlayerCount = PlayerResource:GetPlayerCountForTeam(DOTA_TEAM_BADGUYS)
        GameRules.LeftLife = math.ceil(_G.PlayerCount / 2)
        GameRules.RightLife = GameRules.LeftLife
        chushihua:SpawnBuildBase() --刷王和地基等物体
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
            spawnSupport(i, pid, "Lib", "lib", 4)
            spawnSupport(i, pid, "Pig", "pig", 3)
            spawnSupport(i, pid, "Banner", "banner", 2)

            for x, v in pairs(PlayerS[i].Build) do
                if IsValidEntity(v) then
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

--玩家重连
function Lifecycle:OnPlayerReconnected(keys)
    local nReconnectedPlayerID = keys.PlayerID
    if GameRules:State_Get() >= DOTA_GAMERULES_STATE_HERO_SELECTION then --判断是否进入了游戏
        local PlayerPosition = PlayerCalc:GetPlayerPositionByID(nReconnectedPlayerID)
        if not PlayerPosition or not PlayerS[PlayerPosition] then
            return
        end
        if not IsValidEntity(PlayerS[PlayerPosition].Hero) then
            EnsureCommanderHeroAsync(nReconnectedPlayerID, PlayerPosition)
        end

        PlayerS[PlayerPosition].show_damage_message = false --显示真实伤害

        GameRules:GetGameModeEntity():SetContextThink(
            DoUniqueString("OnPlayerReconnected"),
            function()
                local build_table = Entities:FindAllByClassname("npc_dota_creature")
                for i, build in pairs(build_table) do
                    for _, effect in ipairs(reconnectEffects) do
                        local ability = build:FindAbilityByName(effect[1])
                        if ability then
                            build:RemoveModifierByName(effect[2])
                            ability:ApplyDataDrivenModifier(build, build, effect[2], {})
                        end
                    end
                end
            end,
            2
        )

        PlayerResource:SetCameraTarget(nReconnectedPlayerID, nil) --解锁镜头
    end
end

return Lifecycle
