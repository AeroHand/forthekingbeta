local Deployment = {}
local attackMove = require("systems/attack_move")
local excluded = require("config/round").excludedBuildings

local function deployHires(player, position, portal)
	local distance = position <= 4 and 8500 or -8500
	for _, unit in pairs(player.NewHire) do
		if IsValidEntity(unit) and unit:IsAlive() then
			FindClearSpaceForUnit(unit, portal, true)
			unit:RemoveAbility("kexuanmajia")
			unit:RemoveModifierByName("modifier_kexuanmajia")
			ExecuteOrderFromTable(attackMove.alongLane(unit, portal, distance, 5120))
		end
	end
	player.NewHire = {}
end

local function scheduleHires(position, portal)
	-- 回合开始时固定传送点，满一秒才读取队列。即使当前为空，期间也可能有新雇佣兵入队。
	local player = PlayerS[position]
	if not player or not player.NewHire then return end
	local start = GameRules:GetGameTime()
	GameRules:GetGameModeEntity():SetContextThink(DoUniqueString("HireUnit"), function()
		if PlayerS[position] ~= player or GameRules:State_Get() >= DOTA_GAMERULES_STATE_POST_GAME then return end
		if GameRules:GetGameTime() - start >= 1 then
			deployHires(player, position, portal)
			return nil
		end
		return 0
	end, 0)
end

function Deployment.forPlayer(position, pid, portal)
	scheduleHires(position, portal)
	-- 每位玩家各触发一组冲锋音效。
	EmitGlobalSound("legion_commander_legcom_attack_15")
	EmitGlobalSound("Loot_Drop_Stinger_Ancient")

	local units = Entities:FindAllByClassnameWithin("npc_dota_creature", portal, 3000)
	for _, building in pairs(units) do
		if IsValidEntity(building) and building:IsAlive() == true
			and not excluded[building:GetUnitName()]
			and building:HasAbility("build_base") and building:GetPlayerOwnerID() == pid then
			UnitManager:CreateUnitByBuilding(building)
		end
	end
end

local function spawnGuards(wave, name, team, spawnX, targetX)
	local damage = wave + 5
	local health = 100 + 10 * wave
	for _ = 1, 9 do
		local guard = CreateUnitByName(name, Vector(spawnX, 20, 265), false, nil, nil, team)
		if IsValidEntity(guard) then
			CreateAandDSystem(guard, "B", "Z")
			guard:SetBaseDamageMin(damage)
			guard:SetBaseDamageMax(damage)
			guard:SetBaseMaxHealth(health)
			local order = attackMove.order(guard:entindex(), Vector(targetX, 22.8232, 265))
			guard:SetContextThink(DoUniqueString("order_later"), function()
				ExecuteOrderFromTable(order)
			end, 0)
			guard:AddNewModifier(nil, nil, "modifier_phased", {duration = 0.1})
		end
	end
end

function Deployment.guards(wave)
	if wave <= 100 then
		spawnGuards(wave, "npc_unit_huweidui_left_BZ", DOTA_TEAM_GOODGUYS, -4160, 4160)
		spawnGuards(wave, "npc_unit_huweidui_right_BZ", DOTA_TEAM_BADGUYS, 4160, -4172.98)
	end
end

return Deployment
