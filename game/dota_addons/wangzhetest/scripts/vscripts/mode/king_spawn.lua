local KingSpawn = {}

local function spawnKing(markerName, unitName, team)
	local marker = Entities:FindByName(nil, markerName)
	local king = CreateUnitByName(unitName, marker:GetAbsOrigin(), true, nil, nil, team)
	king:SetContextNum("attackdamagelevel", 0, 0)
	king:SetContextNum("healthlevel", 0, 0)
	king:SetContextNum("healthregenlevel", 0, 0)
	CreateAandDSystem(king, "L", "C")
	king:AddNewModifier(king, nil, "modifier_boss_levelup_aura", {})
	return king
end

-- 生成双方阵营王者单位并挂载强化光环。
function KingSpawn:SpawnKings()
	require("systems/miss_alert").ensure()
	king_left = spawnKing("king_left", "npc_king_left_LC", DOTA_TEAM_GOODGUYS)
	king_right = spawnKing("king_right", "npc_king_right_LC", DOTA_TEAM_BADGUYS)
end

return KingSpawn
