if AbilityManager == nil then
	AbilityManager = {}
end

function AbilityManager:AddAndSet( u_unit, s_ability_name )
	local a_ability = u_unit:AddAbility(s_ability_name) or u_unit:FindAbilityByName(s_ability_name)
	a_ability:SetLevel(1)
	if CombatSystem and CombatSystem.NoteAbility then
		CombatSystem:NoteAbility(u_unit, s_ability_name)
	end
	return a_ability
end

if UnitManager == nil then
	UnitManager = {}
end
UnitManager.AbilityTable = require("config/unit_abilities")
local guardAbilities = require("config/round").guardAbilities

function UnitManager:GetTypeFromName( s_unit_name )
	return string.sub( s_unit_name , -8, -4)
end

function UnitManager:GetAttackTypeFromName( s_unit_name )
	return string.sub( s_unit_name , -2, -2)
end
function UnitManager:IsHire(u_unit)
	if u_unit then
		if string.sub(u_unit:GetUnitName(),5,8) == "hire" then
			return true
		end
	end
	return false
end
function UnitManager:GetDefendTypeFromName( s_unit_name )
	return string.sub( s_unit_name , -1, -1)
end
function UnitManager:AddDefaultAbility( u_unit, s_unit_name )
	s_unit_name = s_unit_name or u_unit:GetUnitName()
	local abilities = UnitManager.AbilityTable[s_unit_name] or (guardAbilities and guardAbilities[s_unit_name])
	if abilities then
		for i = 1, #abilities do
			AbilityManager:AddAndSet(u_unit, abilities[i])
		end
	end
	if s_unit_name == "npc_unit_Q3_20_BZ" then
		local PlayerPosition = PlayerCalc:GetPlayerPositionByID(u_unit:GetPlayerOwnerID())
		if PlayerS[PlayerPosition] and PlayerS[PlayerPosition].hex_Q3 == true then
			local ab = AbilityManager:AddAndSet(u_unit, "jn_Q3_20z")
			if ab then ab:ApplyDataDrivenModifier(u_unit, u_unit, "modifier_jn_Q3_20z", {}) end
		end
	end
	-- ability_dummy is added lazily by common.labelAbility only for DataDriven summon paths (e.g. F4).
	return s_unit_name
end
