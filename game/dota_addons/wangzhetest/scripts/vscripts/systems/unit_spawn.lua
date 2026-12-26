local applyArmaments = require("systems/spawn_armaments")

local function queueAttack(unit, origin, position, team, distance, limit)
	local point = Vector(team == DOTA_TEAM_GOODGUYS and distance or -distance, 0, 0) + origin
	point.x = math.max(-limit, math.min(point.x, limit))
	local order = {
		UnitIndex = unit:entindex(),
		OrderType = DOTA_UNIT_ORDER_ATTACK_MOVE,
		AbilityIndex = 0,
		Position = point,
		Queue = 0
	}
	unit:SetContextThink(DoUniqueString("order_later"), function()
		ExecuteOrderFromTable(order)
		local units = PlayerS[position].Unit
		if units then table.insert(units, unit) end
	end, 0)
end

function UnitManager:CreateUnitByName(sUnitName, vLocation, bFindClearSpace, iPlayerID, iTeamNumber)
	local hero = PlayerS[PlayerCalc:GetPlayerPositionByID(iPlayerID)].Hero
	local unit = CreateUnitByName(sUnitName, vLocation, bFindClearSpace, hero, hero, iTeamNumber)
	unit:SetOwner(hero)
	return unit
end
--从建筑创建单位
function UnitManager:CreateUnitByBuilding( u_building , s_ability_name)
	local s_unit_name = u_building:GetUnitName()
	local v_unit_point = u_building:GetAbsOrigin()
	local i_playerID = u_building:GetPlayerOwnerID()
	local i_teamnumber = PlayerResource:GetTeam(i_playerID)
	local PlayerPosition = PlayerCalc:GetPlayerPositionByID(i_playerID)

	local u_unit = UnitManager:CreateUnitByName( s_unit_name, v_unit_point, true, i_playerID, i_teamnumber)
	local attack_type_name = UnitManager:GetAttackTypeFromName( s_unit_name )
	local defend_type_name = UnitManager:GetDefendTypeFromName( s_unit_name )
	CreateAandDSystem(u_unit,attack_type_name,defend_type_name)
	u_unit:AddNewModifier(nil, nil, "modifier_phased", {duration=0.3})
	queueAttack(u_unit, v_unit_point, PlayerPosition, i_teamnumber, 8500, 6400)
	applyArmaments(u_unit, PlayerPosition, i_teamnumber)

	AbilityManager:AddAndSet( u_unit, "buff_register" )
	if not s_ability_name then
		if u_unit:HasAbility("jn_G3_00b") then
			UnitManager:CreateUnitByBuilding(u_building,"jn_G3_00b")
		end
		if u_unit:HasAbility("jn_Q7_21") then
			UnitManager:CreateUnitByBuilding(u_building,"jn_Q7_21")
			UnitManager:CreateUnitByBuilding(u_building,"jn_Q7_21")
			UnitManager:CreateUnitByBuilding(u_building,"jn_Q7_21")
		end
	end
	return u_unit
end
--召唤单位
function UnitManager:SummonUnit(u_caster,u_unit)
	local i_playerID = u_caster:GetPlayerOwnerID()
	local s_unit_name = u_unit:GetUnitName()
	local v_unit_point = u_unit:GetAbsOrigin()
	local i_teamnumber = PlayerResource:GetTeam(i_playerID)
	local PlayerPosition = PlayerCalc:GetPlayerPositionByID(i_playerID)

	u_unit:SetOwner(PlayerS[PlayerPosition].Hero)
	u_unit:SetControllableByPlayer(-1,true)
	local attack_type_name = UnitManager:GetAttackTypeFromName( s_unit_name )
	local defend_type_name = UnitManager:GetDefendTypeFromName( s_unit_name )
	CreateAandDSystem(u_unit,attack_type_name,defend_type_name)
	AddLabel(u_unit,"SummonUnit")--标记为召唤单位
	u_unit:AddNewModifier(nil, nil, "modifier_phased", {duration=0.3})
	queueAttack(u_unit, v_unit_point, PlayerPosition, i_teamnumber, 9500, 5120)

	AbilityManager:AddAndSet( u_unit, "buff_register" )
	return u_unit
end
--购买雇佣兵
UnitManager.HireNameTable={
	item_hire_1="npc_hire_1_BS",
	item_hire_2="npc_hire_2_PW",
	item_hire_3="npc_hire_3_BZ",
	item_hire_4="npc_hire_4_MZ",
	item_hire_5="npc_hire_5_SC",
	item_hire_6="npc_hire_6_PW",
	item_hire_7="npc_hire_7_LZ",
	item_hire_8="npc_hire_8_PW",
	item_hire_9="npc_hire_9_BB",
	item_hire_10="npc_hire_10_HZ",
	item_hire_11="npc_hire_11_LS",
	item_hire_12="npc_hire_12_HH",
}
function UnitManager:GetHireNameByItemName(s_item)
	if s_item then
		local s_hirename = UnitManager.HireNameTable[s_item]
		if s_hirename then
			return s_hirename
		end
	end
	return nil
end
function UnitManager:HireUnit(i_playerID,s_item,position)
	local s_unit_name = UnitManager:GetHireNameByItemName(s_item)
	local i_teamnumber = PlayerResource:GetTeam(i_playerID)
	local PlayerPosition = PlayerCalc:GetPlayerPositionByID(i_playerID)
	local v_unit_point = Entities:FindByName(nil, "hire_"..tostring(position)):GetAbsOrigin()+RandomVector(150)

	local u_unit = UnitManager:CreateUnitByName( s_unit_name,v_unit_point, true, i_playerID, i_teamnumber)
	local attack_type_name = UnitManager:GetAttackTypeFromName( s_unit_name )
	local defend_type_name = UnitManager:GetDefendTypeFromName( s_unit_name )
	CreateAandDSystem(u_unit,attack_type_name,defend_type_name)
	u_unit:AddNewModifier(nil, nil, "modifier_phased", {duration=0.3})

	u_unit:SetContextThink(DoUniqueString("order_later"),
		function()
			if PlayerS[position].NewHire then
				table.insert(PlayerS[position].NewHire,u_unit)
			end
			if PlayerS[PlayerPosition].Hire then
				table.insert(PlayerS[PlayerPosition].Hire,u_unit)
			end
		end
	,0)

	AbilityManager:AddAndSet( u_unit, "buff_register" )
	AbilityManager:AddAndSet( u_unit, "kexuanmajia" )
	return u_unit
end
--征召勤王大将
UnitManager.GeneralNameTable={
	general_1="npc_general_1_LH",
	general_2="npc_general_2_LH",
	general_3="npc_general_3_LH",
	general_4="npc_general_4_LH",
	general_5="npc_general_5_LH",
	general_6="npc_general_6_LH",
}
function UnitManager:GetGeneralNameByItemName(s_item)
	if s_item then
		local s_generalname = UnitManager.GeneralNameTable[s_item]
		if s_generalname then
			return s_generalname
		end
	end
	return nil
end
function UnitManager:CreateGeneral(i_playerID,s_item)
	local s_unit_name = UnitManager:GetGeneralNameByItemName(s_item)
	local i_teamnumber = PlayerResource:GetTeam(i_playerID)
	local PlayerPosition = PlayerCalc:GetPlayerPositionByID(i_playerID)
	local x = RandomInt(1,7)
	local v_unit_point
	if i_teamnumber == DOTA_TEAM_GOODGUYS then
		v_unit_point = Entities:FindByName(nil,    "l_portal"..tostring(x)):GetAbsOrigin()
	end
	if i_teamnumber == DOTA_TEAM_BADGUYS then
		v_unit_point = Entities:FindByName(nil,    "r_portal"..tostring(x)):GetAbsOrigin()
	end

	local u_unit = UnitManager:CreateUnitByName( s_unit_name,v_unit_point, true, i_playerID, i_teamnumber)
	local attack_type_name = UnitManager:GetAttackTypeFromName( s_unit_name )
	local defend_type_name = UnitManager:GetDefendTypeFromName( s_unit_name )
	CreateAandDSystem(u_unit,attack_type_name,defend_type_name)
	if s_item == "general_1" then
		if i_teamnumber == DOTA_TEAM_GOODGUYS then
			AbilityManager:AddAndSet( u_unit, "jn_king_20_left" )
		end
		if i_teamnumber == DOTA_TEAM_BADGUYS then
			AbilityManager:AddAndSet( u_unit, "jn_king_20_right" )
		end
	end
	u_unit:AddNewModifier(nil, nil, "modifier_phased", {duration=0.3})
	queueAttack(u_unit, v_unit_point, PlayerPosition, i_teamnumber, 8500, 5120)

	AbilityManager:AddAndSet( u_unit, "buff_register" )
	return u_unit
end
