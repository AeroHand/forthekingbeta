local Deployment = {}
local scheduleGameTime = require("core/schedule_game_time")
local attackMove = require("systems/attack_move")
local excluded = require("config/round").excludedBuildings

local BUILDINGS_PER_SIDE_PER_TICK = 4
local GUARDS_PER_SIDE_PER_TICK = 3
local GUARDS_PER_SIDE = 9
local MAX_GUARD_WAVE = 100
local STAGGER_INTERVAL = 0.03

local function deployHires(player, position, portal)
	local distance = position <= 4 and 8500 or -8500
	for _, unit in pairs(player.NewHire) do
		if IsValidEntity(unit) and unit:IsAlive() then
			FindClearSpaceForUnit(unit, portal, true)
			unit:RemoveAbility("kexuanmajia")
			unit:RemoveModifierByName("modifier_kexuanmajia")
			if unit.HasModifier and unit:HasModifier("modifier_facility_invulnerable") then
				unit:RemoveModifierByName("modifier_facility_invulnerable")
			end
			if OwnerArmaments and OwnerArmaments.ApplyToUnit then
				OwnerArmaments:ApplyToUnit(unit)
			end
			if GlobalUnitAuras and GlobalUnitAuras.ApplyToUnit then
				GlobalUnitAuras:ApplyToUnit(unit)
			end
			ExecuteOrderFromTable(attackMove.alongLane(unit, portal, distance, 5120))
		end
	end
	player.NewHire = {}
end

local function scheduleHires(position, portal)
	-- 回合开始时固定传送点，满一秒才读取队列。即使当前为空，期间也可能有新雇佣兵入队。
	local player = PlayerS[position]
	if not player or not player.NewHire then return end
	scheduleGameTime(GameRules:GetGameModeEntity(), "HireUnit", 1, function()
		if PlayerS[position] ~= player or GameRules:State_Get() >= DOTA_GAMERULES_STATE_POST_GAME then return end
		deployHires(player, position, portal)
	end)
end

local function isEligibleBuilding(building, pid)
	return IsValidEntity(building) and building:IsAlive() == true
		and not building._selling and not building._swapping
		and not excluded[building:GetUnitName()]
		and building:HasAbility("build_base") and building:GetPlayerOwnerID() == pid
end

local function collectPlayerBuildings(position, pid, portal)
	scheduleHires(position, portal)
	-- 每位玩家各触发一组冲锋音效。
	EmitGlobalSound("legion_commander_legcom_attack_15")
	EmitGlobalSound("Loot_Drop_Stinger_Ancient")

	local units = Entities:FindAllByClassnameWithin("npc_dota_creature", portal, 3000)
	local list = {}
	for _, building in pairs(units) do
		if isEligibleBuilding(building, pid) then
			list[#list + 1] = { building = building, pid = pid }
		end
	end
	return list
end

local function interleaveLanes(lanes)
	local queue = {}
	if not lanes or #lanes == 0 then return queue end
	local maxLen = 0
	for i = 1, #lanes do
		local n = #lanes[i]
		if n > maxLen then maxLen = n end
	end
	for idx = 1, maxLen do
		for i = 1, #lanes do
			local entry = lanes[i][idx]
			if entry then queue[#queue + 1] = entry end
		end
	end
	return queue
end

local function spawnFromQueue(queue, startIdx, limit, validate)
	local spawned = 0
	local idx = startIdx
	local count = #queue
	while idx <= count and spawned < limit do
		local entry = queue[idx]
		idx = idx + 1
		if not validate or isEligibleBuilding(entry.building, entry.pid) then
			UnitManager:CreateUnitByBuilding(entry.building)
			spawned = spawned + 1
		end
	end
	return idx
end

function Deployment.forPlayer(position, pid, portal)
	local list = collectPlayerBuildings(position, pid, portal)
	for i = 1, #list do
		UnitManager:CreateUnitByBuilding(list[i].building)
	end
end

function Deployment.collectLane(position, pid, portal)
	return collectPlayerBuildings(position, pid, portal)
end

local function spawnGuardBatch(wave, count, name, team, spawnX, targetX)
	local damage = wave + 5
	local health = 100 + 10 * wave
	for _ = 1, count do
		local guard = CreateUnitByName(name, Vector(spawnX, 20, 265), false, nil, nil, team)
		if IsValidEntity(guard) then
			guard:SetBaseDamageMin(damage)
			guard:SetBaseDamageMax(damage)
			guard:SetBaseMaxHealth(health)
			if guard.SetMaxHealth then
				if guard:GetMaxHealth() ~= health then
					guard:SetMaxHealth(health)
				end
				if guard.SetHealth and guard:GetHealth() ~= health then
					guard:SetHealth(health)
				end
			end
			CreateAandDSystem(guard, "B", "Z", name)
			local order = attackMove.order(guard:entindex(), Vector(targetX, 22.8232, 265))
			guard:SetContextThink(DoUniqueString("order_later"), function()
				ExecuteOrderFromTable(order)
			end, 0)
			guard:AddNewModifier(nil, nil, "modifier_phased", {duration = 0.1})
		end
	end
end

local function spawnGuardPair(wave, count)
	spawnGuardBatch(wave, count, "npc_unit_huweidui_left_BZ", DOTA_TEAM_GOODGUYS, -4160, 4160)
	spawnGuardBatch(wave, count, "npc_unit_huweidui_right_BZ", DOTA_TEAM_BADGUYS, 4160, -4172.98)
end

function Deployment.guards(wave)
	if wave <= MAX_GUARD_WAVE then
		spawnGuardPair(wave, GUARDS_PER_SIDE)
	end
end

function Deployment.startWave(leftLanes, rightLanes, wave)
	local leftQueue = interleaveLanes(leftLanes)
	local rightQueue = interleaveLanes(rightLanes)
	local leftIdx, rightIdx = 1, 1
	local guardsLeft = (wave <= MAX_GUARD_WAVE) and GUARDS_PER_SIDE or 0
	local firstTick = true

	local function step()
		if GameRules:State_Get() >= DOTA_GAMERULES_STATE_POST_GAME then
			return nil
		end
		local validate = not firstTick
		firstTick = false

		if leftIdx <= #leftQueue or rightIdx <= #rightQueue then
			if leftIdx <= #leftQueue then
				leftIdx = spawnFromQueue(leftQueue, leftIdx, BUILDINGS_PER_SIDE_PER_TICK, validate)
			end
			if rightIdx <= #rightQueue then
				rightIdx = spawnFromQueue(rightQueue, rightIdx, BUILDINGS_PER_SIDE_PER_TICK, validate)
			end
		elseif guardsLeft > 0 then
			local batch = math.min(GUARDS_PER_SIDE_PER_TICK, guardsLeft)
			spawnGuardPair(wave, batch)
			guardsLeft = guardsLeft - batch
		end

		if leftIdx <= #leftQueue or rightIdx <= #rightQueue or guardsLeft > 0 then
			return STAGGER_INTERVAL
		end
		return nil
	end

	local nextDelay = step()
	if nextDelay then
		scheduleGameTime(GameRules:GetGameModeEntity(), "WaveDeploy", nextDelay, step)
	end
end

return Deployment
