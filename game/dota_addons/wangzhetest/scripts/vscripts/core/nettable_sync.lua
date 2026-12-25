if NetTableSync == nil then
	NetTableSync = {
		_cache = {},
	}
end

local function valuesEqual(a, b)
	if a == b then
		return true
	end
	if type(a) ~= "table" or type(b) ~= "table" then
		return false
	end
	for k, v in pairs(a) do
		if not valuesEqual(v, b[k]) then
			return false
		end
	end
	for k in pairs(b) do
		if a[k] == nil then
			return false
		end
	end
	return true
end

local function shallowCopy(t)
	if type(t) ~= "table" then
		return t
	end
	local copy = {}
	for k, v in pairs(t) do
		copy[k] = type(v) == "table" and shallowCopy(v) or v
	end
	return copy
end

function NetTableSync:ResetCache()
	self._cache = {}
end

function NetTableSync:Set(tableName, key, data)
	local bucket = self._cache[tableName]
	if not bucket then
		bucket = {}
		self._cache[tableName] = bucket
	end
	if bucket[key] ~= nil and valuesEqual(bucket[key], data) then
		return false
	end
	bucket[key] = shallowCopy(data)
	CustomNetTables:SetTableValue(tableName, key, data)
	return true
end

function NetTableSync:SyncRound(round, startTime, period)
	self:Set("round_state", "current", {
		round = round or 0,
		start_time = startTime or GameRules:GetGameTime(),
		period = period or 30,
	})
end

function NetTableSync:SyncPlayers()
	if not IsServer() or not AllPlayers then
		return
	end
	local leftValid = IsValidEntity(king_left)
	local rightValid = IsValidEntity(king_right)
	local bossOk = leftValid and rightValid
	local leftAD = leftValid and (king_left:GetContext("attackdamagelevel") or 0) or 0
	local leftH = leftValid and (king_left:GetContext("healthlevel") or 0) or 0
	local leftHR = leftValid and (king_left:GetContext("healthregenlevel") or 0) or 0
	local rightAD = rightValid and (king_right:GetContext("attackdamagelevel") or 0) or 0
	local rightH = rightValid and (king_right:GetContext("healthlevel") or 0) or 0
	local rightHR = rightValid and (king_right:GetContext("healthregenlevel") or 0) or 0

	self:Set("scoreboard", "meta", {
		showtoother = (GetRound() >= 8) and 1 or 0,
		bossbool = bossOk and 1 or 0,
		boss1 = leftValid and king_left:GetEntityIndex() or -1,
		bosslife1 = GameRules.LeftLife or 0,
		boss2 = rightValid and king_right:GetEntityIndex() or -1,
		bosslife2 = GameRules.RightLife or 0,
	})

	for _, PlayerPosition in pairs(AllPlayers) do
		local ps = PlayerS[PlayerPosition]
		if ps then
			local pid = PlayerCalc:GetPlayerIDByPosition(PlayerPosition)
			ps.Gold = PlayerResource:GetGold(pid)

			local hero = ps.Hero
			if IsValidEntity(hero) then
				local arms = 0
				for i = 0, 5, 1 do
					local item = hero:GetItemInSlot(i)
					if item then
						arms = arms + item:GetCost()
					end
				end
				ps.Arms = arms
			end

			local team = PlayerResource:GetTeam(pid)
			local bossAD, bossH, bossHR = rightAD, rightH, rightHR
			if team == DOTA_TEAM_GOODGUYS then
				bossAD, bossH, bossHR = leftAD, leftH, leftHR
			end

			self:Set("player_state", "p_" .. tostring(pid), {
				gold = ps.Gold or 0,
				crystal = ps.Lumber or 0,
				baseincome = ps.BaseIncome or 0,
				income = ps.Income or 0,
				score = ps.Score or 0,
				woker = ps.FarmerNum or 0,
				tech = ps.Tech or 0,
				food_count = ps.CurFood or 0,
				food_max = ps.FullFood or 0,
				ranking_level = ps.ranking_level or 1,
				ranking_appellation = ps.ranking_appellation or 1,
				ranking_score = ps.ranking_score or 0,
				ranking_rank = ps.ranking_rank or 0,
				bossadlevel = bossAD,
				bosshlevel = bossH,
				bosshrlevel = bossHR,
			})

			self:Set("scoreboard", "pos_" .. tostring(PlayerPosition), {
				position = PlayerPosition,
				playerid = pid,
				income = (ps.Income or 0) + (ps.BaseIncome or 0),
				score = ps.Score or 0,
				woker = ps.FarmerNum or 0,
				tech = ps.Tech or 0,
				armaments = ps.Arms or 0,
				ranking_level = ps.ranking_level or 1,
				ranking_appellation = ps.ranking_appellation or 1,
				playerteam = team,
				adlevel = ps.ADLevel or 0,
				hlevel = ps.HLevel or 0,
				hrlevel = ps.HRLevel or 0,
			})
		end
	end
end
