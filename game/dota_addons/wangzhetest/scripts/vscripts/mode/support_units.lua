local Support = {}
local buildings = {
    {field = "Lib", name = "npc_dummy_lib", marker = 4},
    {field = "Pig", name = "npc_dummy_pig", marker = 3},
    {field = "Banner", name = "npc_dummy_banner", marker = 2},
}

function Support.spawn(position, player)
    local pid = player.playerid
    local team = PlayerResource:GetTeam(pid)
    local prefix = "player_" .. position .. "_farmer_"
    -- 选将信息可能先于实体到达，不能把已回收的所有者传给 CreateUnitByName。
    if player.Hero and not IsValidEntity(player.Hero) then player.Hero = nil end
    for _, spec in ipairs(buildings) do
        local marker = Entities:FindByName(nil, prefix .. spec.marker)
        -- UnitManager 在创建时设置现有指挥官为所有者。
        local unit = UnitManager:CreateUnitByName(spec.name, marker:GetAbsOrigin(), false, pid, team)
        if IsValidEntity(unit) then
            player[spec.field] = unit
            unit:SetControllableByPlayer(pid, true)
            if spec.field == "Banner" and team == DOTA_TEAM_BADGUYS then
                unit:SetOriginalModel("models/props_teams/banner_dire_small.vmdl")
            end
        end
    end
end

-- 异步选将时建筑可能先到。仅在指挥官就绪或玩家重连时恢复归属和控制。
function Support.restore(player)
    if not IsValidEntity(player.Hero) then return end
    for _, spec in ipairs(buildings) do
        local unit = player[spec.field]
        if IsValidEntity(unit) then
            if unit:GetOwner() ~= player.Hero then unit:SetOwner(player.Hero) end
            unit:SetControllableByPlayer(player.playerid, true)
        end
    end
end

return Support
