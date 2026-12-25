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

function ItemPurchased(index, keys)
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
	CrystalShop:RefreshPlayerStock(PlayerPosition, now)
	local stockMap = CrystalShop:EnsurePlayerStock(PlayerPosition)
	local st = stockMap[itemname]
	if not st then
		return
	end

	local GoldCost = cfg.gold_cost
	local LumberCost = cfg.lumber_cost
	local NeedScore = cfg.need_score
	local Income = cfg.income
	local Stock = st.stock
	local Gold = PlayerResource:GetGold(pid)
	local Lumber = PlayerS[PlayerPosition].Lumber or 0
	local Score = PlayerS[PlayerPosition].Score or 0

	if GameRules:IsGamePaused() then
		return
	end

	if cfg.kind == "general" then
		if Lumber >= LumberCost and Gold >= GoldCost and Score >= NeedScore and Stock > 0 then
			PlayerResource:SetGold(pid, Gold - GoldCost, false)
			PlayerS[PlayerPosition].Lumber = Lumber - LumberCost
			PlayerS[PlayerPosition].Income = (PlayerS[PlayerPosition].Income or 0) + Income
			st.stock = st.stock - 1
			if st.next_restock <= 0 then
				st.next_restock = now + cfg.stock_time
			end
			UnitManager:CreateGeneral(pid, itemname)
			EmitGlobalSound("Hero_LegionCommander.Duel")
			BTFGeneral:ShowError(pid, "", "General.Buy")
			local message = "#Team1GeneralMessage"
			if PlayerResource:GetTeam(pid) == DOTA_TEAM_BADGUYS then
				message = "#Team2GeneralMessage"
			end
			GameRules:SendCustomMessage(message, -1, 0)
			CrystalShop:SyncPlayerStock(PlayerPosition)
			if NetTableSync then
				NetTableSync:SyncPlayers()
			end
		else
			if Stock <= 0 then
				BTFGeneral:ShowError(pid, "#NoStock", "General.NoGold")
			elseif Gold < GoldCost then
				BTFGeneral:ShowError(pid, "#NoEnoughMoney", "General.NoGold")
			elseif Lumber < LumberCost then
				BTFGeneral:ShowError(pid, "#NoEnoughLumber", "General.NoGold")
			elseif Score < NeedScore then
				BTFGeneral:ShowError(pid, "#NoEnoughScore5000", "General.NoGold")
			end
		end
		return
	end

	local way = tonumber(keys.Way) or 0
	if way == 0 then
		way = PlayerPosition
	elseif way >= 1 and way <= 4 then
		if PlayerResource:GetTeam(pid) == DOTA_TEAM_BADGUYS then
			way = way + 4
		end
	else
		BTFGeneral:ShowError(pid, "#InvalidWay", "General.NoGold")
		return
	end

	local targetPs = PlayerS[way]
	if Lumber >= LumberCost and Gold >= GoldCost and Score >= NeedScore and Stock > 0 and targetPs and targetPs.NewHire then
		PlayerResource:SetGold(pid, Gold - GoldCost, false)
		PlayerS[PlayerPosition].Lumber = Lumber - LumberCost
		PlayerS[PlayerPosition].Income = (PlayerS[PlayerPosition].Income or 0) + Income
		st.stock = st.stock - 1
		if st.next_restock <= 0 then
			st.next_restock = now + cfg.stock_time
		end
		UnitManager:HireUnit(pid, itemname, way)
		BTFGeneral:ShowError(pid, "", "General.Buy")
		CrystalShop:SyncPlayerStock(PlayerPosition)
		if NetTableSync then
			NetTableSync:SyncPlayers()
		end
	else
		if not targetPs or not targetPs.NewHire then
			BTFGeneral:ShowError(pid, "#InvalidWay", "General.NoGold")
		elseif Stock <= 0 then
			BTFGeneral:ShowError(pid, "#NoStock", "General.NoGold")
		elseif Gold < GoldCost then
			BTFGeneral:ShowError(pid, "#NoEnoughMoney", "General.NoGold")
		elseif Lumber < LumberCost then
			BTFGeneral:ShowError(pid, "#NoEnoughLumber", "General.NoGold")
		elseif Score < NeedScore then
			BTFGeneral:ShowError(pid, "#NoEnoughScore", "General.NoGold")
		end
	end
end

local BOSS_LEVELUP_FIELDS = {
	attackdamage = { contextKey = "attackdamagelevel", playerKey = "ADLevel", maxErr = "#BossADLevelIsMax" },
	health = { contextKey = "healthlevel", playerKey = "HLevel", maxErr = "#BossHLevelIsMax" },
	healthregen = { contextKey = "healthregenlevel", playerKey = "HRLevel", maxErr = "#BossHRLevelIsMax" },
}

function BossLevelup(index, keys)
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
	PlayerS[PlayerPosition].Lumber = Lumber - LumberCost
	PlayerS[PlayerPosition].Income = (PlayerS[PlayerPosition].Income or 0) + Income
	BTFGeneral:ShowError(pid, "#BossLevelUpSuccess", "General.Buy")
	if NetTableSync then
		NetTableSync:SyncPlayers()
	end
end

function FilterUnit(keys)
	local caster = keys.caster
	local ab = keys.ability
	local target = keys.target
	if target:GetUnitName() == "npc_king_left_LC" or target:GetUnitName() == "npc_king_right_LC" or target:GetUnitName() == "npc_unit_huweidui_left_BZ" or target:GetUnitName() == "npc_unit_huweidui_right_BZ" or target:GetUnitName() == "npc_general_1_LH" or target:GetUnitName() == "npc_general_2_LH" or target:GetUnitName() == "npc_general_3_LH" or target:GetUnitName() == "npc_general_4_LH" or target:GetUnitName() == "npc_general_5_LH" or target:GetUnitName() == "npc_general_6_LH" then
		ab:ApplyDataDrivenModifier(caster, target, "modifier_BossLevelup_aura_buff", nil)
	end
end

function UpdateModifier(keys)
	if GameRules:State_Get() < DOTA_GAMERULES_STATE_POST_GAME then
		local caster = keys.caster
		local target = keys.target
		local adlevel = caster:GetContext("attackdamagelevel")
		local hlevel = caster:GetContext("healthlevel")
		local hrlevel = caster:GetContext("healthregenlevel")
		local level = adlevel+hlevel+hrlevel
		local attackdamage = 0
		local health = 0
		local healthregen = 0
		target:SetModifierStackCount("modifier_BossLevelup_aura_buff", caster, level)
		if target:GetUnitName() == "npc_king_left_LC" or target:GetUnitName() == "npc_king_right_LC" then
			attackdamage = adlevel*10
			health = hlevel*350
			healthregen = hrlevel*3.5
		elseif target:GetUnitName() == "npc_unit_huweidui_left_BZ" or target:GetUnitName() == "npc_unit_huweidui_right_BZ" then
			attackdamage = adlevel*1
			health = hlevel*35
			healthregen = hrlevel*0.35
		elseif target:GetUnitName() == "npc_general_1_LH" or target:GetUnitName() == "npc_general_2_LH" or target:GetUnitName() == "npc_general_3_LH" or target:GetUnitName() == "npc_general_4_LH" or target:GetUnitName() == "npc_general_5_LH" or target:GetUnitName() == "npc_general_6_LH" then
			attackdamage = adlevel*2
			health = hlevel*70
			healthregen = hrlevel*0.7
		end
		if target:GetContext("attackdamage") == nil then
			target:SetContextNum("attackdamage",0,0)
		end
		if attackdamage ~= target:GetContext("attackdamage") then
			target:SetBaseDamageMax(target:GetBaseDamageMax()+attackdamage-target:GetContext("attackdamage"))
			target:SetBaseDamageMin(target:GetBaseDamageMin()+attackdamage-target:GetContext("attackdamage"))
			target:SetContextNum("attackdamage", attackdamage, 0)
		end

		if target:GetContext("health") == nil then
			target:SetContextNum("health",0,0)
		end
		if health ~= target:GetContext("health") then
			local healthpercent = target:GetHealthPercent()
			target:SetBaseMaxHealth(target:GetBaseMaxHealth()+health-target:GetContext("health"))
			target:SetMaxHealth(target:GetMaxHealth()+health-target:GetContext("health"))
			target:SetHealth(target:GetMaxHealth()*healthpercent*0.01)
			target:SetContextNum("health", health, 0)
		end

		if target:GetContext("healthregen") == nil then
			target:SetContextNum("healthregen",0,0)
		end
		if healthregen ~= target:GetContext("healthregen") then
			target:SetBaseHealthRegen(target:GetBaseHealthRegen()+healthregen-target:GetContext("healthregen"))
			target:SetContextNum("healthregen", healthregen, 0)
		end
	end
end
