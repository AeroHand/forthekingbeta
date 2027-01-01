--注册游戏的类
if CbtfGameMode == nil then
    CbtfGameMode = class({})
end

require("core/helpers")
require("core/player_positions")
require("core/popup_numbers")
require("core/events")
require("core/nettable_sync")
require("systems/unit_abilities")
require("systems/unit_spawn")
require("systems/damage")
require("mode/player_setup")
require("systems/round_thinker")
require("building")
require("abilities")
require("systems/crystal_shop")
require("mode/king_control")
require("abilities/combat_callbacks")
require("systems/armor_resistance")
require("systems/king_revival")
local MissAlert = require("systems/miss_alert")
require("precache")
require("systems/combat_system")
require("modifiers/modifier_boss_levelup_aura")
require("systems/owner_armaments")
require("systems/global_unit_auras")
local facilityUnits = require("config/round").facilityUnits

LinkLuaModifier("modifier_boss_levelup_aura", "modifiers/modifier_boss_levelup_aura", LUA_MODIFIER_MOTION_NONE)
LinkLuaModifier("modifier_boss_levelup_aura_buff", "modifiers/modifier_boss_levelup_aura", LUA_MODIFIER_MOTION_NONE)
LinkLuaModifier("modifier_jn_Q3_00_buff", "modifiers/modifier_jn_q3_00", LUA_MODIFIER_MOTION_NONE)
LinkLuaModifier("modifier_portal_aura", "modifiers/modifier_portal_aura", LUA_MODIFIER_MOTION_NONE)
LinkLuaModifier("modifier_jidiguanghuang_buff", "modifiers/modifier_portal_aura", LUA_MODIFIER_MOTION_NONE)
LinkLuaModifier("modifier_global_miss_alert", "modifiers/modifier_global_miss_alert", LUA_MODIFIER_MOTION_NONE)
LinkLuaModifier("modifier_facility_invulnerable", "modifiers/modifier_facility_invulnerable", LUA_MODIFIER_MOTION_NONE)

-- 重新执行入口时沿用当前局状态。false 的 Rank_mode 不能被默认值覆盖。
if _G.test_mode == nil then _G.test_mode = false end
if _G.Rank_mode == nil then _G.Rank_mode = true end
_G.FirstBlood = _G.FirstBlood or false
_G.WinnerTeam = _G.WinnerTeam or DOTA_TEAM_GOODGUYS
_G.Match_id = _G.Match_id or 0
_G.PlayerCount = _G.PlayerCount or 0
local goldLedger = require("core/gold")

function Precache(context)
    PrecacheAddonResources(context)
end

-- 入口类属于地图脚本作用域，require 的模块只返回方法，避免依赖隐式全局类。
local Players = require("mode/players")
CbtfGameMode.OnPlayerDisconnect = Players.OnPlayerDisconnect
CbtfGameMode.InitPlayer = Players.InitPlayer

require("mode/settlement")
local Filters = require("mode/filters")
CbtfGameMode.ModifyGoldFilter = Filters.ModifyGoldFilter
CbtfGameMode.DamageFilter = Filters.DamageFilter
CbtfGameMode.ExecuteOrderFilter = Filters.ExecuteOrderFilter
CbtfGameMode.OnArmamentPurchased = Filters.OnArmamentPurchased

local Lifecycle = require("mode/lifecycle")
CbtfGameMode.OnGameRulesStateChange = Lifecycle.OnGameRulesStateChange
CbtfGameMode.OnPlayerReconnected = Lifecycle.OnPlayerReconnected

local EntitiesMode = require("mode/entities")
CbtfGameMode.OnNPCSpawned = EntitiesMode.OnNPCSpawned
CbtfGameMode.OnEntityKilled = EntitiesMode.OnEntityKilled
CbtfGameMode.OnKingKilled = EntitiesMode.OnKingKilled
CbtfGameMode.OnEvent = EntitiesMode.OnEvent
CbtfGameMode.UpdateScoreboard = EntitiesMode.UpdateScoreboard

local RoundClock = require("mode/round_clock")
CbtfGameMode.StartGlobalThink = RoundClock.StartGlobalThink

require("systems/armor_matrix")

--游戏载入和事件监听
function Activate()
    GameRules.btf = CbtfGameMode()
    GameRules.btf:InitGameMode()
end

function CbtfGameMode:Reload()
    EventRegistry:Cleanup()
    local gameMode = GameRules:GetGameModeEntity()

    EventRegistry:ListenGameEvent("game_rules_state_change", Dynamic_Wrap(CbtfGameMode, "OnGameRulesStateChange"), self) --规则改变
    EventRegistry:ListenGameEvent("npc_spawned", Dynamic_Wrap(CbtfGameMode, "OnNPCSpawned"), self) --单位重生和创建
    EventRegistry:ListenGameEvent("entity_killed", Dynamic_Wrap(CbtfGameMode, "OnEntityKilled"), self) --单位被杀死
    EventRegistry:ListenGameEvent("dota_unit_event", Dynamic_Wrap(CbtfGameMode, "OnEvent"), self) --???
    EventRegistry:ListenGameEvent("dota_item_purchased", Dynamic_Wrap(CbtfGameMode, "OnArmamentPurchased"), self)
    EventRegistry:ListenGameEvent("player_disconnect", Dynamic_Wrap(CbtfGameMode, "OnPlayerDisconnect"), self)
    EventRegistry:ListenGameEvent("player_reconnected", Dynamic_Wrap(CbtfGameMode, "OnPlayerReconnected"), self) --玩家重连事件

    EventRegistry:RegisterCustomEvent("item_purchased", ItemPurchased)
    EventRegistry:RegisterCustomEvent("boss_levelup", BossLevelup)
    EventRegistry:RegisterCustomEvent("set_boss_controllable", SetBossControllableEvent)
    EventRegistry:RegisterCustomEvent("reroll", Reroll)
    EventRegistry:RegisterCustomEvent("update_player_settings", UpdatePlayerSettings)

    gameMode:SetExecuteOrderFilter(Dynamic_Wrap(CbtfGameMode, "ExecuteOrderFilter"), self)
    gameMode:SetDamageFilter(Dynamic_Wrap(CbtfGameMode, "DamageFilter"), self)
    gameMode:SetModifyGoldFilter(Dynamic_Wrap(CbtfGameMode, "ModifyGoldFilter"), self)

    EventRegistry:SetGameThink(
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

    if PlayerS then
        for pos = 1, 8 do
            local ps = PlayerS[pos]
            local portal = ps and ps.Portal
            if IsValidEntity(portal) and portal.HasModifier and portal.AddNewModifier
                and not portal:HasModifier("modifier_portal_aura") then
                local ab = portal.FindAbilityByName and portal:FindAbilityByName("portal")
                portal:AddNewModifier(portal, ab, "modifier_portal_aura", {})
            end
            if ps then
                local function ensureFacility(u, checkHire)
                    if IsValidEntity(u) and u.HasModifier and u.AddNewModifier and not u:HasModifier("modifier_facility_invulnerable") then
                        local name = u.GetUnitName and u:GetUnitName()
                        if (facilityUnits and name and facilityUnits[name])
                            or (checkHire and u:HasModifier("modifier_kexuanmajia")) then
                            u:AddNewModifier(u, nil, "modifier_facility_invulnerable", {})
                        end
                    end
                end
                ensureFacility(ps.Lib)
                ensureFacility(ps.Pig)
                ensureFacility(ps.Banner)
                for _, list in ipairs({ ps.Build, ps.NewBuild }) do
                    if type(list) == "table" then
                        for _, u in pairs(list) do ensureFacility(u) end
                    end
                end
                if type(ps.NewHire) == "table" then
                    for _, u in pairs(ps.NewHire) do ensureFacility(u, true) end
                end
            end
        end
    end

    if MissAlert and MissAlert.ensure then MissAlert.ensure() end
    if CombatSystem and CombatSystem.ArmMatchTracking then CombatSystem:ArmMatchTracking() end
    if KingLevelupAura and KingLevelupAura.EnsureAll then KingLevelupAura:EnsureAll() end
    if OwnerArmaments and OwnerArmaments.RebuildFromHeroes then OwnerArmaments:RebuildFromHeroes() end
    if GlobalUnitAuras and GlobalUnitAuras.RebuildFromField then GlobalUnitAuras:RebuildFromField() end
end

function CbtfGameMode:InitGameMode()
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
    GameRules:SetUseUniversalShopMode(true)
    SendToServerConsole("dota_max_physical_items_purchase_limit 9999")
    --现代 Dota 2 环境与 HUD 适配
    local gameMode = GameRules:GetGameModeEntity()
    -- 地图级覆盖，由引擎把皮肤同步给当前局的所有客户端。
    if gameMode.SetForcedHUDSkin then
        gameMode:SetForcedHUDSkin("default")
    else
        print("[wangzhetest] SetForcedHUDSkin unavailable. Verify HUD compatibility with this Dota build.")
    end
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

    -- 各图原本开战均为 700 金。英雄迟到时不抹掉已发的收入。
    GameRules:SetStartingGold(goldLedger.STARTING_GOLD)
    GameRules:SetPreGameTime(_G.test_mode and 5 or 30)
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

if GameRules and GameRules.btf then
    GameRules.btf:Reload()
end
