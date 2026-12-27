local deployment = require("systems/round_deployment")
local goldLedger = require("core/gold")
local kingSkills = require("config/round").kingSkills

-- script_reload 会重新执行模块。时钟属于当前对局，不从脚本加载时刻重新计算。
RoundThinker_i = RoundThinker_i or 0
RoundThinker_wave = RoundThinker_wave or 0
RoundThinker_next = RoundThinker_next or 0
RoundThinker_lumber_i = RoundThinker_lumber_i or 0
RoundThinker_Period = 38
RoundThinker_Last_time1 = RoundThinker_Last_time1 or 0
RoundThinker_Last_time2 = RoundThinker_Last_time2 or 0

function GetRound()
	return RoundThinker_wave
end

function SetLastTime(time, mode)
	if mode == 1 then
		RoundThinker_Last_time1 = time
	elseif mode == 2 then
		RoundThinker_Last_time2 = time
	end
end

local function harvest()
	for _, position in pairs(AllPlayers) do
		local player = PlayerS[position]
		if player.Lumber and player.Tech and player.FarmerNum then
			local perWorker = 2 + player.Tech
			local amount = player.FarmerNum * perWorker
			player.Lumber = player.Lumber + amount
			player.MVP_TotalLumer = player.MVP_TotalLumer + amount
			for _, worker in pairs(player.Farmer) do
				PopupHealing(worker, perWorker)
			end
		end
	end
	if NetTableSync then NetTableSync:SyncPlayers() end
end

local function unlockKingSkills(wave)
	local skills = kingSkills[wave]
	if not skills then return end
	if IsValidEntity(king_left) then AbilityManager:AddAndSet(king_left, skills[1]) end
	if IsValidEntity(king_right) then AbilityManager:AddAndSet(king_right, skills[2] or skills[1]) end
end

local function discountNewBuildings(player)
	for _, building in pairs(player.NewBuild) do
		if IsValidEntity(building) and not building._selling and building:IsAlive() then
			building:SetContextNum("Sale", building:GetContext("Score") / 2, 0)
			for slot = 0, 5 do
				local item = building:GetItemInSlot(slot)
				if item and item:GetName() == "item_Sale_Build" then
					item:SetLevel(2)
				end
			end
		end
	end
	player.NewBuild = {}
end

local function shareAbandonedResources(pid, player)
	local recipients = {}
	local team
	for _, position in pairs(AllPlayers) do
		local otherID = PlayerCalc:GetPlayerIDByPosition(position)
		if otherID ~= pid and not PlayerS[position].Abandon then
			local otherTeam = PlayerResource:GetTeam(otherID)
			if team == nil then team = PlayerResource:GetTeam(pid) end
			if otherTeam == team then table.insert(recipients, position) end
		end
	end
	local count = #recipients
	if count == 0 then return end

	-- 按发放收入后引擎实际入账的余额分摊，除不尽的部分保留给原玩家。
	local gold = PlayerResource:GetGold(pid)
	local lumber = player.Lumber
	local giveGold = gold - gold % count
	local giveLumber = lumber - lumber % count
	if not goldLedger.spend(pid, giveGold) then return end
	player.Lumber = player.Lumber - giveLumber
	local goldShare, lumberShare = giveGold / count, giveLumber / count
	for _, position in pairs(recipients) do
		local otherID = PlayerCalc:GetPlayerIDByPosition(position)
		goldLedger.credit(otherID, goldShare)
		local other = PlayerS[position]
		other.Lumber = other.Lumber + lumberShare
	end
end

local function settlePlayer(position)
	local pid = PlayerCalc:GetPlayerIDByPosition(position)
	local player = PlayerS[position]
	local base, income, portal = player.BaseIncome, player.Income, player.StartPoint
	discountNewBuildings(player)

	goldLedger.credit(pid, base + income)
	player.MVP_TotalGold = player.MVP_TotalGold + base + income
	if IsValidEntity(player.Hero) then
		PopupGoldGain(player.Hero, base)
		if income ~= 0 then PopupGoldGain(player.Hero, income) end
	end
	player.BaseIncome = base + 3
	if player.Abandon then shareAbandonedResources(pid, player) end
	return deployment.collectLane(position, pid, portal)
end

function RoundThinker(now)
	-- 两个周期同帧到期时先采集。跳帧时各结算一次，并以当前时刻作为下次起点。
	if now - RoundThinker_Last_time2 >= 7 then
		RoundThinker_Last_time2 = now
		harvest()
	end
	if now - RoundThinker_Last_time1 >= RoundThinker_Period then
		RoundThinker_Last_time1 = now
		RoundThinker_wave = RoundThinker_wave + 1
		if NetTableSync then NetTableSync:SyncRound(RoundThinker_wave, now, RoundThinker_Period) end
		unlockKingSkills(RoundThinker_wave)
		local leftLanes, rightLanes = {}, {}
		for _, position in pairs(AllPlayers) do
			local lane = settlePlayer(position)
			if lane and #lane > 0 then
				if position <= 4 then
					leftLanes[#leftLanes + 1] = lane
				else
					rightLanes[#rightLanes + 1] = lane
				end
			end
		end
		deployment.startWave(leftLanes, rightLanes, RoundThinker_wave)
	end
end
