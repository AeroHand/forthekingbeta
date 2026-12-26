if NetTableSync == nil then
	NetTableSync = {
		_cache = {},
	}
end

local pairs, type = pairs, type

local function valuesEqual(a, b)
	if a == b then
		return true
	end
	if type(a) ~= "table" or type(b) ~= "table" then
		return false
	end
	for k, v in pairs(a) do
		local other = b[k]
		if v ~= other and (type(v) ~= "table" or not valuesEqual(v, other)) then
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

local function deepCopy(t)
	if type(t) ~= "table" then
		return t
	end
	local copy = {}
	for k, v in pairs(t) do
		copy[k] = type(v) == "table" and deepCopy(v) or v
	end
	return copy
end

local function flatCopy(data)
	local row = {}
	for k, v in pairs(data) do
		row[k] = v
	end
	return row
end

local function publish(self, tableName, key, data, copy)
	local bucket = self._cache[tableName]
	if not bucket then
		bucket = {}
		self._cache[tableName] = bucket
	end
	if bucket[key] ~= nil and valuesEqual(bucket[key], data) then
		return false
	end
	bucket[key] = copy(data)
	CustomNetTables:SetTableValue(tableName, key, data)
	return true
end

function NetTableSync:ResetCache()
	self._cache = {}
end

function NetTableSync:Set(tableName, key, data)
	return publish(self, tableName, key, data, deepCopy)
end

function NetTableSync:SyncRound(round, startTime, period)
	self:Set("round_state", "current", {
		round = round or 0,
		start_time = startTime or GameRules:GetGameTime(),
		period = period or 30,
	})
end

-- 三种玩家同步记录每次完整写入标量字段。商店等嵌套数据走 Set 的深拷贝。
local function publishPlayerRow(self, tableName, key, row)
	if publish(self, tableName, key, row, flatCopy) then
		-- 引擎可能持有已发送的数据，只复用未发送的表。
		return {}
	end
	return row
end

local spareMeta, spareState, spareEntry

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

	-- 同步期间借出的表不可再借，避免回调重入时改写外层数据。
	local meta, state, entry = spareMeta or {}, spareState or {}, spareEntry or {}
	spareMeta, spareState, spareEntry = nil, nil, nil
	meta.showtoother = (GetRound() >= 8) and 1 or 0
	meta.bossbool = bossOk and 1 or 0
	meta.boss1 = leftValid and king_left:GetEntityIndex() or -1
	meta.bosslife1 = GameRules.LeftLife or 0
	meta.boss2 = rightValid and king_right:GetEntityIndex() or -1
	meta.bosslife2 = GameRules.RightLife or 0
	meta = publishPlayerRow(self, "scoreboard", "meta", meta)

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

			-- woker 是已有的网络字段名，客户端按此拼写读取。
			state.gold = ps.Gold or 0
			state.crystal = ps.Lumber or 0
			state.baseincome = ps.BaseIncome or 0
			state.income = ps.Income or 0
			state.score = ps.Score or 0
			state.woker = ps.FarmerNum or 0
			state.tech = ps.Tech or 0
			state.food_count = ps.CurFood or 0
			state.food_max = ps.FullFood or 0
			state.ranking_level = ps.ranking_level or 1
			state.ranking_appellation = ps.ranking_appellation or 1
			state.ranking_score = ps.ranking_score or 0
			state.ranking_rank = ps.ranking_rank or 0
			state.bossadlevel = bossAD
			state.bosshlevel = bossH
			state.bosshrlevel = bossHR
			state = publishPlayerRow(self, "player_state", "p_" .. tostring(pid), state)

			entry.position = PlayerPosition
			entry.playerid = pid
			entry.income = (ps.Income or 0) + (ps.BaseIncome or 0)
			entry.score = ps.Score or 0
			entry.woker = ps.FarmerNum or 0
			entry.tech = ps.Tech or 0
			entry.armaments = ps.Arms or 0
			entry.ranking_level = ps.ranking_level or 1
			entry.ranking_appellation = ps.ranking_appellation or 1
			entry.playerteam = team
			entry.adlevel = ps.ADLevel or 0
			entry.hlevel = ps.HLevel or 0
			entry.hrlevel = ps.HRLevel or 0
			entry = publishPlayerRow(self, "scoreboard", "pos_" .. tostring(PlayerPosition), entry)
		end
	end
	spareMeta, spareState, spareEntry = meta, state, entry
end
