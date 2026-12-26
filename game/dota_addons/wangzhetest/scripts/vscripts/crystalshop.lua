local goldLedger = require("core/gold")

if CrystalShop == nil then
	CrystalShop = {
		_catalog = nil,
		_itemsByName = {},
		_bossConfig = {
			lumber_cost = 58,
			income = 2,
			max_level = 20,
		},
	}
end

local function toNumber(v, default)
	local n = tonumber(v)
	if n == nil then
		return default or 0
	end
	return n
end

local function normalizeSection(section, kind, itemsByName)
	local out = {}
	if type(section) ~= "table" then
		return out
	end
	for itemName, entry in pairs(section) do
		if type(entry) == "table" then
			local normalized = {
				name = itemName,
				kind = kind,
				order = toNumber(entry.order, 99),
				col = toNumber(entry.col, 1),
				gold_cost = toNumber(entry.gold_cost, 0),
				lumber_cost = toNumber(entry.lumber_cost, 0),
				need_score = toNumber(entry.need_score, 0),
				income = toNumber(entry.income, 0),
				max_stock = toNumber(entry.max_stock, 1),
				stock_time = toNumber(entry.stock_time, 60),
			}
			out[itemName] = normalized
			itemsByName[itemName] = normalized
		end
	end
	return out
end

function CrystalShop:Init()
	local kv = LoadKeyValues("scripts/npc/kv/config/crystal_shop.kv") or {}
	local boss = kv.boss_levelup or {}
	self._bossConfig = {
		lumber_cost = toNumber(boss.lumber_cost, 58),
		income = toNumber(boss.income, 2),
		max_level = toNumber(boss.max_level, 20),
	}
	self._itemsByName = {}
	local generals = normalizeSection(kv.generals, "general", self._itemsByName)
	local hires = normalizeSection(kv.hires, "hire", self._itemsByName)
	self._catalog = {
		boss_levelup = self._bossConfig,
		generals = generals,
		hires = hires,
	}
	if NetTableSync then
		NetTableSync:Set("crystal_shop", "catalog", self._catalog)
	else
		CustomNetTables:SetTableValue("crystal_shop", "catalog", self._catalog)
	end
end

function CrystalShop:GetCatalog()
	if not self._catalog then
		self:Init()
	end
	return self._catalog
end

function CrystalShop:EnsurePlayerStock(playerPos)
	local ps = PlayerS[playerPos]
	if not ps then
		return nil
	end
	self:GetCatalog()
	if not ps.ShopStock then
		ps.ShopStock = {}
		for itemName, cfg in pairs(self._itemsByName) do
			ps.ShopStock[itemName] = {
				stock = cfg.max_stock,
				next_restock = 0,
			}
		end
	end
	return ps.ShopStock
end

function CrystalShop:RefreshPlayerStock(playerPos, now)
	local stockMap = self:EnsurePlayerStock(playerPos)
	if not stockMap then
		return false
	end
	now = now or GameRules:GetGameTime()
	local changed = false
	for itemName, st in pairs(stockMap) do
		local cfg = self._itemsByName[itemName]
		if cfg and st.stock < cfg.max_stock then
			if st.next_restock <= 0 then
				st.next_restock = now + cfg.stock_time
				changed = true
			elseif now >= st.next_restock then
				while st.stock < cfg.max_stock and now >= st.next_restock do
					st.stock = st.stock + 1
					if st.stock < cfg.max_stock then
						st.next_restock = st.next_restock + cfg.stock_time
					else
						st.next_restock = 0
					end
					changed = true
				end
			end
		end
	end
	return changed
end

function CrystalShop:SyncPlayerStock(playerPos)
	local ps = PlayerS[playerPos]
	if not ps then
		return
	end
	local stockMap = self:EnsurePlayerStock(playerPos)
	if not stockMap then
		return
	end
	local pid = ps.playerid
	local payload = {}
	for itemName, st in pairs(stockMap) do
		payload[itemName] = {
			stock = st.stock,
			next_restock = st.next_restock,
		}
	end
	if NetTableSync then
		NetTableSync:Set("crystal_shop", "stock_" .. tostring(pid), payload)
	else
		CustomNetTables:SetTableValue("crystal_shop", "stock_" .. tostring(pid), payload)
	end
end

function CrystalShop:SyncAllStocks()
	if not AllPlayers then
		return
	end
	local now = GameRules:GetGameTime()
	for _, playerPos in pairs(AllPlayers) do
		if self:RefreshPlayerStock(playerPos, now) then
			self:SyncPlayerStock(playerPos)
		end
	end
end

local function resolveHireLane(pid, position, requested)
	local way = tonumber(requested) or 0
	if way == 0 then
		way = position
	elseif way >= 1 and way <= 4 then
		if PlayerResource:GetTeam(pid) == DOTA_TEAM_BADGUYS then
			way = way + 4
		end
	else
		return nil
	end
	local target = PlayerS[way]
	if target and target.NewHire then return way end
end

local function tryPurchase(pid, position, itemname, cfg, now, keys)
	local itemStock = CrystalShop:EnsurePlayerStock(position)[itemname]
	if not itemStock then return false end

	local player = PlayerS[position]
	local gold = PlayerResource:GetGold(pid)
	local lumber = player.Lumber or 0
	local score = player.Score or 0
	if GameRules:IsGamePaused() then return false end

	-- 佣兵线路错误优先于库存和费用提示。将领不使用客户端线路。
	local general = cfg.kind == "general"
	local way
	if not general then
		way = resolveHireLane(pid, position, keys.Way)
		if not way then
			BTFGeneral:ShowError(pid, "#InvalidWay", "General.NoGold")
			return false
		end
	end

	if not (lumber >= cfg.lumber_cost and gold >= cfg.gold_cost and score >= cfg.need_score and itemStock.stock > 0) then
		local reason
		if itemStock.stock <= 0 then
			reason = "#NoStock"
		elseif gold < cfg.gold_cost then
			reason = "#NoEnoughMoney"
		elseif lumber < cfg.lumber_cost then
			reason = "#NoEnoughLumber"
		elseif score < cfg.need_score then
			reason = general and "#NoEnoughScore5000" or "#NoEnoughScore"
		end
		if reason then BTFGeneral:ShowError(pid, reason, "General.NoGold") end
		return false
	end

	-- 路线、库存和费用均已通过服务器验证。创建失败时不消耗库存或结算收入。
	local unit
	if general then
		unit = UnitManager:CreateGeneral(pid, itemname)
	else
		unit = UnitManager:HireUnit(pid, itemname, way)
	end
	if not unit then return false end
	if not goldLedger.spend(pid, cfg.gold_cost) then
		UTIL_Remove(unit)
		return false
	end
	player.Lumber = lumber - cfg.lumber_cost
	player.Income = (player.Income or 0) + cfg.income
	itemStock.stock = itemStock.stock - 1
	if itemStock.next_restock <= 0 then
		itemStock.next_restock = now + cfg.stock_time
	end

	if general then
		EmitGlobalSound("Hero_LegionCommander.Duel")
	end
	BTFGeneral:ShowError(pid, "", "General.Buy")
	if general then
		local message = PlayerResource:GetTeam(pid) == DOTA_TEAM_BADGUYS and "#Team2GeneralMessage" or "#Team1GeneralMessage"
		GameRules:SendCustomMessage(message, -1, 0)
	end
	return true
end

function ItemPurchased(index, keys)
	if GameRules:State_Get() >= DOTA_GAMERULES_STATE_POST_GAME then
		return
	end
	local pid = keys.PlayerID
	local PlayerPosition = PlayerCalc:GetPlayerPositionByID(pid)
	if not PlayerPosition or not PlayerS[PlayerPosition] then
		return
	end
	local itemname = keys.ItemName
	if type(itemname) ~= "string" then
		return
	end

	CrystalShop:GetCatalog()
	local cfg = CrystalShop._itemsByName[itemname]
	if not cfg then
		return
	end

	local now = GameRules:GetGameTime()
	local refreshed = CrystalShop:RefreshPlayerStock(PlayerPosition, now)
	local purchased = tryPurchase(pid, PlayerPosition, itemname, cfg, now, keys)
	-- Refresh can replenish other items even if this order fails. Publish only the final stock.
	if refreshed or purchased then
		CrystalShop:SyncPlayerStock(PlayerPosition)
	end
	if purchased and NetTableSync then
		NetTableSync:SyncPlayers()
	end
end

local BOSS_LEVELUP_FIELDS = {
	attackdamage = { contextKey = "attackdamagelevel", playerKey = "ADLevel", maxErr = "#BossADLevelIsMax" },
	health = { contextKey = "healthlevel", playerKey = "HLevel", maxErr = "#BossHLevelIsMax" },
	healthregen = { contextKey = "healthregenlevel", playerKey = "HRLevel", maxErr = "#BossHRLevelIsMax" },
}

function BossLevelup(index, keys)
	if GameRules:State_Get() >= DOTA_GAMERULES_STATE_POST_GAME then
		return
	end
	local pid = keys.PlayerID
	local PlayerPosition = PlayerCalc:GetPlayerPositionByID(pid)
	if not PlayerPosition or not PlayerS[PlayerPosition] then
		return
	end
	local field = BOSS_LEVELUP_FIELDS[keys.LevelUpType]
	if not field then
		return
	end

	CrystalShop:GetCatalog()
	local LumberCost = CrystalShop._bossConfig.lumber_cost
	local Income = CrystalShop._bossConfig.income
	local MaxLevel = CrystalShop._bossConfig.max_level

	if GameRules:IsGamePaused() then
		BTFGeneral:ShowError(pid, "", "General.NoGold")
		return
	end

	local Lumber = PlayerS[PlayerPosition].Lumber or 0
	if Lumber < LumberCost then
		BTFGeneral:ShowError(pid, "#NoEnoughLumber", "General.NoGold")
		return
	end

	local team = PlayerResource:GetTeam(pid)
	local king = (team == DOTA_TEAM_GOODGUYS) and king_left or king_right
	if not IsValidEntity(king) then
		return
	end

	local curLevel = king:GetContext(field.contextKey) or 0
	if curLevel >= MaxLevel then
		BTFGeneral:ShowError(pid, field.maxErr, "General.NoGold")
		return
	end

	PlayerS[PlayerPosition][field.playerKey] = (PlayerS[PlayerPosition][field.playerKey] or 0) + 1
	king:SetContextNum(field.contextKey, curLevel + 1, 0)
	if BossLevelupAura then
		BossLevelupAura:Sync(king)
	end
	PlayerS[PlayerPosition].Lumber = Lumber - LumberCost
	PlayerS[PlayerPosition].Income = (PlayerS[PlayerPosition].Income or 0) + Income
	BTFGeneral:ShowError(pid, "#BossLevelUpSuccess", "General.Buy")
	if NetTableSync then
		NetTableSync:SyncPlayers()
	end
end

-- Replaced by pure-Lua modifier_boss_levelup_aura (modifiers/modifier_boss_levelup_aura.lua).
function FilterUnit(keys)
end

function UpdateModifier(keys)
end
