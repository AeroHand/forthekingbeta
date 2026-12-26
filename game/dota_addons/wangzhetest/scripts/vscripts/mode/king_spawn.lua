local KingSpawn = {}

-- 生成双方阵营王者单位并挂载强化光环。
function KingSpawn:SpawnKings()
	local king_left_ent = Entities:FindByName(nil, "king_left")
	local king_right_ent = Entities:FindByName(nil, "king_right")

	local left_p = king_left_ent:GetAbsOrigin()
	local right_p = king_right_ent:GetAbsOrigin()

	king_left = CreateUnitByName("npc_king_left_LC", left_p, true, nil, nil, 2)
	king_left:SetContextNum("attackdamagelevel", 0, 0)
	king_left:SetContextNum("healthlevel", 0, 0)
	king_left:SetContextNum("healthregenlevel", 0, 0)
	CreateAandDSystem(king_left, "L", "C")
	king_left:AddNewModifier(king_left, nil, "modifier_boss_levelup_aura", {})

	king_right = CreateUnitByName("npc_king_right_LC", right_p, true, nil, nil, 3)
	king_right:SetContextNum("attackdamagelevel", 0, 0)
	king_right:SetContextNum("healthlevel", 0, 0)
	king_right:SetContextNum("healthregenlevel", 0, 0)
	CreateAandDSystem(king_right, "L", "C")
	king_right:AddNewModifier(king_right, nil, "modifier_boss_levelup_aura", {})

	self.king_left = king_left
	self.king_right = king_right
end

return KingSpawn
