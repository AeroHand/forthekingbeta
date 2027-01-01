local EntitiesMode = {}
local support = require("mode/support_units")

local commanderAbilities = require("config/commander_abilities")

local tpSlot = DOTA_ITEM_TP_SCROLL or 15
local FORWARD_RIGHT, FORWARD_LEFT
local function removeFreeScroll(hero)
    local scroll = hero:GetItemInSlot(tpSlot)
    if scroll and scroll:GetName() == "item_tpscroll" then UTIL_Remove(scroll) end
end

--触发事件 单位重生和创建
function EntitiesMode:OnNPCSpawned(keys)
    local trigger_unit = EntIndexToHScript(keys.entindex)
    if not trigger_unit or not IsValidEntity(trigger_unit) then
        return
    end
    local trigger_unit_team_number = trigger_unit:GetTeamNumber()
    --设置新生单位的朝向
    if trigger_unit_team_number == DOTA_TEAM_GOODGUYS then
        local fwd = trigger_unit.GetForwardVector and trigger_unit:GetForwardVector()
        if not fwd or fwd.x < 0.99 then
            if trigger_unit.SetAngles then
                trigger_unit:SetAngles(0, 0, 0)
            else
                FORWARD_RIGHT = FORWARD_RIGHT or Vector(1, 0, 0)
                trigger_unit:SetForwardVector(FORWARD_RIGHT)
            end
        end
     --朝右
    elseif trigger_unit_team_number == DOTA_TEAM_BADGUYS then
        local fwd = trigger_unit.GetForwardVector and trigger_unit:GetForwardVector()
        if not fwd or fwd.x > -0.99 then
            if trigger_unit.SetAngles then
                trigger_unit:SetAngles(0, 180, 0)
            else
                FORWARD_LEFT = FORWARD_LEFT or Vector(-1, 0, 0)
                trigger_unit:SetForwardVector(FORWARD_LEFT)
            end
        end
     --朝左
    end

    --是英雄的话 传送到开始点
    if trigger_unit:IsRealHero() == true then
        local pid = trigger_unit:GetPlayerOwnerID()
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
        PlayerS[PlayerPosition].Hero = trigger_unit
        support.restore(PlayerS[PlayerPosition])

        removeFreeScroll(trigger_unit)
        if not self._showedHeader then
            self._showedHeader = true
            ShowCustomHeaderMessage("#SelectTime", pid, PlayerS[PlayerPosition].Hero:entindex(), 5)
        end

        playerstarts:init(trigger_unit)
        GameRules:GetGameModeEntity():SetContextThink(
            DoUniqueString("telepor_later"),
            function()
                if IsValidEntity(trigger_unit) and PlayerS[PlayerPosition].Hero == trigger_unit
                    and GameRules:State_Get() < DOTA_GAMERULES_STATE_POST_GAME then
                    removeFreeScroll(trigger_unit)
                    FindClearSpaceForUnit(trigger_unit, PlayerS[PlayerPosition].StartPoint, true)
                end
            end,
            0.1
        )
         --传送到开始点
        PlayerResource:SetCameraTarget(pid, trigger_unit) --锁定并移动镜头
        GameRules:GetGameModeEntity():SetContextThink(
            DoUniqueString("camera_later"),
            function()
                if PlayerS[PlayerPosition].Hero == trigger_unit then PlayerResource:SetCameraTarget(pid, nil) end
            end,
            2
        )
         --2秒后解锁

        trigger_unit:SetAbilityPoints(0) --取消技能点
        for i = trigger_unit:GetAbilityCount() - 1, 0, -1 do
            local ability = trigger_unit:GetAbilityByIndex(i)
            if ability ~= nil then
                local abName = ability:GetAbilityName()
                if not commanderAbilities[abName] then
                    trigger_unit:RemoveAbility(abName)
                else
                    ability:SetLevel(1)
                end
            end
        end
    end
end

--单位被杀死
NoDeathAnimationUnitNameTable = {
    "npc_unit_G4_00_BZ",
    "npc_unit_G4_10_BZ",
    "npc_unit_G4_11_BZ",
    "npc_unit_R7_00_BZ",
    "npc_unit_R7_10_BZ"
}
local NO_DEATH_ANIMATION_SET = {}
for i = 1, #NoDeathAnimationUnitNameTable do
    NO_DEATH_ANIMATION_SET[NoDeathAnimationUnitNameTable[i]] = true
end
function IsNoDeathAnimation(unit)
    if not unit then return false end
    return NO_DEATH_ANIMATION_SET[unit:GetUnitName()] == true
end
-- 正常死亡事件和最后一击的延迟确认可以同时到达，结算只能发一次。
function EntitiesMode:OnKingKilled(king)
    if self._kingDefeated or not king then return end
    local winner
    if king == king_left then winner = DOTA_TEAM_BADGUYS
    elseif king == king_right then winner = DOTA_TEAM_GOODGUYS
    else return end
    self._kingDefeated = true
    GameWinner(winner)
end

function EntitiesMode:OnEntityKilled(keys)
    local killed_unit = EntIndexToHScript(keys.entindex_killed)
    if not IsValidEntity(killed_unit) then return end
    local killing_unit = keys.entindex_attacker and EntIndexToHScript(keys.entindex_attacker)

    if IsValidEntity(killing_unit) and not HasLabel(killed_unit, "SummonUnit") then
        local killed_player = killed_unit:GetPlayerOwnerID()
        local killing_player = killing_unit:GetPlayerOwnerID()
        if killing_player ~= -1 and killed_player ~= -1 then
            local PlayerPosition = PlayerCalc:GetPlayerPositionByID(killing_player)
            local player = PlayerPosition and PlayerS[PlayerPosition]
            if player then player.MVP_KillCount = player.MVP_KillCount + 1 end
        end
    end
    if killed_unit == king_left or killed_unit == king_right then
        self:OnKingKilled(killed_unit)
    elseif IsNoDeathAnimation(killed_unit) then
        killed_unit:SetAbsOrigin(killed_unit:GetAbsOrigin() + Vector(0, 0, -1000))
    end
end

function EntitiesMode:OnEvent(keys)
end

--记分牌
function EntitiesMode:UpdateScoreboard()
    NetTableSync:SyncPlayers()
end

return EntitiesMode
