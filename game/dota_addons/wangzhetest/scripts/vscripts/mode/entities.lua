local EntitiesMode = {}
local support = require("mode/support_units")

local CustomMessage = false
--触发事件 单位重生和创建
function EntitiesMode:OnNPCSpawned(keys)
    local trigger_unit = EntIndexToHScript(keys.entindex)
    if not trigger_unit or not IsValidEntity(trigger_unit) then
        return
    end
    local trigger_unit_team_number = trigger_unit:GetTeamNumber()
    --设置新生单位的朝向
    if trigger_unit_team_number == DOTA_TEAM_GOODGUYS then
        trigger_unit:SetForwardVector(Vector(1, 0, 0))
     --朝右
    end
    if trigger_unit_team_number == DOTA_TEAM_BADGUYS then
        trigger_unit:SetForwardVector(Vector(-1, 0, 0))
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

        local tp = trigger_unit:GetItemInSlot(15)
        if tp then
            UTIL_Remove(tp)
        end

        if not CustomMessage then
            CustomMessage = true
            ShowCustomHeaderMessage("#SelectTime", pid, PlayerS[PlayerPosition].Hero:entindex(), 5)
        end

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
        local name = unit:GetUnitName()
        for _, v in pairs(NoDeathAnimationUnitNameTable) do
            if name == v then
                return true
            end
        end
    end
    return false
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

    if IsValidEntity(killing_unit) then
        local killed_player = killed_unit:GetPlayerOwnerID()
        local killing_player = killing_unit:GetPlayerOwnerID()
        if killing_player ~= -1 and killed_player ~= -1 then
            if not HasLabel(killed_unit, "SummonUnit") then
                local PlayerPosition = PlayerCalc:GetPlayerPositionByID(killing_player)
                local player = PlayerPosition and PlayerS[PlayerPosition]
                if player then player.MVP_KillCount = player.MVP_KillCount + 1 end
            end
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
