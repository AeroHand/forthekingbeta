local applyArmaments = require("systems/spawn_armaments")
local attackMove = require("systems/attack_move")
local facilityUnits = require("config/round").facilityUnits

local function queueAttack(unit, origin, team, distance, limit)
	local offset = team == DOTA_TEAM_GOODGUYS and distance or -distance
	local order = attackMove.alongLane(unit, origin, offset, limit)
	unit:SetContextThink(DoUniqueString("order_later"), function()
		ExecuteOrderFromTable(order)
	end, 0)
end

local function createOwnedUnit(name, point, clear, hero, team)
	if hero and not IsValidEntity(hero) then return nil end
	local unit = CreateUnitByName(name, point, clear, hero, hero, team)
	if not IsValidEntity(unit) then return nil end
	unit:SetOwner(hero)
	return unit
end

function UnitManager:CreateUnitByName(name, point, clear, pid, team)
	local position = PlayerCalc:GetPlayerPositionByID(pid)
	local player = position and PlayerS[position]
	if not player then return nil end
	-- 附属建筑允许先于指挥官创建，指挥官就绪时由 support.restore 恢复归属。
	local unit = createOwnedUnit(name, point, clear, player.Hero, team)
	if unit and facilityUnits and facilityUnits[name] and unit.AddNewModifier then
		unit:AddNewModifier(unit, nil, "modifier_facility_invulnerable", {})
	end
	return unit
end

local function spawnCombatUnit(name, point, pid, team, onBeforeAandD)
	local position = PlayerCalc:GetPlayerPositionByID(pid)
	local player = position and PlayerS[position]
	if not player or not player.Hero then return nil end
	local unit = createOwnedUnit(name, point, true, player.Hero, team)
	if not unit then return nil end
	if onBeforeAandD then onBeforeAandD(unit) end
	CreateAandDSystem(unit, UnitManager:GetAttackTypeFromName(name), UnitManager:GetDefendTypeFromName(name), name)
	return unit, position
end

-- 返回主单位。可选回调覆盖每个成功出兵的单位，包括 G3 和 Q7 的额外单位。
function UnitManager:CreateUnitByBuilding(u_building, s_ability_name, onCreated)
	local s_unit_name = u_building:GetUnitName()
	local v_unit_point = u_building:GetAbsOrigin()
	local i_playerID = u_building:GetPlayerOwnerID()
	local i_teamnumber = PlayerResource:GetTeam(i_playerID)

	local u_unit, position = spawnCombatUnit(s_unit_name, v_unit_point, i_playerID, i_teamnumber)
	if not u_unit then return nil end
	u_unit:AddNewModifier(nil, nil, "modifier_phased", {duration=0.3})
	queueAttack(u_unit, v_unit_point, i_teamnumber, 8500, 6400)
	applyArmaments(u_unit, position, i_teamnumber)

	if not s_ability_name then
		if s_unit_name == "npc_unit_G3_00_MB" and u_unit:HasAbility("jn_G3_00b") then
			UnitManager:CreateUnitByBuilding(u_building, "jn_G3_00b", onCreated)
		elseif s_unit_name == "npc_unit_Q7_21_BS" and u_unit:HasAbility("jn_Q7_21") then
			for _ = 1, 3 do
				UnitManager:CreateUnitByBuilding(u_building, "jn_Q7_21", onCreated)
			end
		end
	end
	if onCreated then onCreated(u_unit) end
	return u_unit
end
--召唤单位
function UnitManager:SummonUnit(u_caster,u_unit)
	if not IsValidEntity(u_caster) or not IsValidEntity(u_unit) then return nil end
	local i_playerID = u_caster:GetPlayerOwnerID()
	if not i_playerID or i_playerID < 0 then return nil end
	local position = PlayerCalc:GetPlayerPositionByID(i_playerID)
	local player = position and PlayerS[position]
	if not player or not IsValidEntity(player.Hero) then return nil end
	local s_unit_name = u_unit:GetUnitName()
	local v_unit_point = u_unit:GetAbsOrigin()
	local i_teamnumber = PlayerResource:GetTeam(i_playerID)

	u_unit:SetOwner(player.Hero)
	u_unit:SetControllableByPlayer(-1,true)
	local attack_type_name = UnitManager:GetAttackTypeFromName( s_unit_name )
	local defend_type_name = UnitManager:GetDefendTypeFromName( s_unit_name )
	CreateAandDSystem(u_unit,attack_type_name,defend_type_name,s_unit_name)
	AddLabel(u_unit,"SummonUnit")--标记为召唤单位
	u_unit:AddNewModifier(nil, nil, "modifier_phased", {duration=0.3})
	queueAttack(u_unit, v_unit_point, i_teamnumber, 9500, 5120)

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
	local route = PlayerS[position]
	if not s_unit_name or not route or not route.NewHire then return nil end
	local i_teamnumber = PlayerResource:GetTeam(i_playerID)
	local marker = Entities:FindByName(nil, "hire_" .. position)
	if not IsValidEntity(marker) then return nil end
	local v_unit_point = marker:GetAbsOrigin() + RandomVector(150)

	local u_unit = spawnCombatUnit(s_unit_name, v_unit_point, i_playerID, i_teamnumber, function(u)
		AbilityManager:AddAndSet( u, "kexuanmajia" )
		if u.AddNewModifier then
			u:AddNewModifier(u, nil, "modifier_facility_invulnerable", {})
		end
	end)
	if not u_unit then return nil end
	u_unit:AddNewModifier(nil, nil, "modifier_phased", {duration=0.3})

	-- 只在出兵路线保留待传送队列。购买者可能在另一条线。
	u_unit:SetContextThink(DoUniqueString("order_later"), function()
		if PlayerS[position] == route and route.NewHire then table.insert(route.NewHire, u_unit) end
	end, 0)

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
	if not s_unit_name then return nil end
	local i_teamnumber = PlayerResource:GetTeam(i_playerID)
	if i_teamnumber ~= DOTA_TEAM_GOODGUYS and i_teamnumber ~= DOTA_TEAM_BADGUYS then return nil end
	local prefix = i_teamnumber == DOTA_TEAM_GOODGUYS and "l_portal" or "r_portal"
	local marker = Entities:FindByName(nil, prefix .. RandomInt(1, 7))
	if not IsValidEntity(marker) then return nil end
	local v_unit_point = marker:GetAbsOrigin()

	local u_unit = spawnCombatUnit(s_unit_name, v_unit_point, i_playerID, i_teamnumber)
	if not u_unit then return nil end
	if s_item == "general_1" then
		if i_teamnumber == DOTA_TEAM_GOODGUYS then
			AbilityManager:AddAndSet( u_unit, "jn_king_20_left" )
		end
		if i_teamnumber == DOTA_TEAM_BADGUYS then
			AbilityManager:AddAndSet( u_unit, "jn_king_20_right" )
		end
	end
	u_unit:AddNewModifier(nil, nil, "modifier_phased", {duration=0.3})
	queueAttack(u_unit, v_unit_point, i_teamnumber, 8500, 5120)

	return u_unit
end
