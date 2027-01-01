-- Pure-Lua replacement for BossLevelup's 1s UpdateModifier polling loop (systems/crystal_shop.lua).
-- Damage and regeneration use modifier properties. Creature health is adjusted by delta on aura events.

local applyHealthBonus = require("systems/health_bonus")

local UNIT_LEVEL_BONUS = {
	npc_king_left_LC = { dmg = 10, hp = 350, regen = 3.5 },
	npc_king_right_LC = { dmg = 10, hp = 350, regen = 3.5 },
	npc_unit_huweidui_left_BZ = { dmg = 1, hp = 35, regen = 0.35 },
	npc_unit_huweidui_right_BZ = { dmg = 1, hp = 35, regen = 0.35 },
	npc_general_1_LH = { dmg = 2, hp = 70, regen = 0.7 },
	npc_general_2_LH = { dmg = 2, hp = 70, regen = 0.7 },
	npc_general_3_LH = { dmg = 2, hp = 70, regen = 0.7 },
	npc_general_4_LH = { dmg = 2, hp = 70, regen = 0.7 },
	npc_general_5_LH = { dmg = 2, hp = 70, regen = 0.7 },
	npc_general_6_LH = { dmg = 2, hp = 70, regen = 0.7 },
}

local function clampByte(n)
	n = tonumber(n) or 0
	if n < 0 then
		return 0
	end
	if n > 255 then
		return 255
	end
	return math.floor(n)
end

-- Pack three 0..255 upgrade levels into one integer for compact transmitter sync.
-- Buff StackCount stays the visible sum (ad + h + hr) matching the legacy HUD icon.
local function packLevels(ad, h, hr)
	return clampByte(ad) + clampByte(h) * 256 + clampByte(hr) * 65536
end

local function unpackLevels(packed)
	packed = math.floor(tonumber(packed) or 0)
	local ad = packed % 256
	local rest = (packed - ad) / 256
	local h = rest % 256
	local hr = (rest - h) / 256
	return ad, h, hr
end

if IsServer() then
	if KingLevelupAura == nil then
		KingLevelupAura = {
			_buffsByCaster = {},
		}
	end

	function KingLevelupAura:Sync(king)
		if not IsValidEntity(king) then
			return
		end
		if GameRules:State_Get() >= DOTA_GAMERULES_STATE_POST_GAME then
			return
		end
		local casterIdx = king:entindex()
		local buffs = self._buffsByCaster[casterIdx]
		if buffs and next(buffs) ~= nil then
			for parentIdx, buff in pairs(buffs) do
				if buff and not buff:IsNull() then
					buff:ForceRefresh()
				else
					buffs[parentIdx] = nil
				end
			end
			return
		end
		-- LinkLuaModifier runs in an isolated VM from require(), so _buffsByCaster
		-- may be empty in server _G; scan friendly units to ForceRefresh aura buffs.
		local units = FindUnitsInRadius(
			king:GetTeamNumber(),
			king:GetAbsOrigin(),
			nil,
			FIND_UNITS_EVERYWHERE,
			DOTA_UNIT_TARGET_TEAM_FRIENDLY,
			DOTA_UNIT_TARGET_HERO + DOTA_UNIT_TARGET_BASIC,
			DOTA_UNIT_TARGET_FLAG_INVULNERABLE + DOTA_UNIT_TARGET_FLAG_OUT_OF_WORLD,
			FIND_ANY_ORDER,
			false
		)
		for i = 1, #units do
			local buff = units[i]:FindModifierByName("modifier_boss_levelup_aura_buff")
			if buff and not buff:IsNull() then
				local owner = (buff.GetAuraOwner and buff:GetAuraOwner()) or buff:GetCaster()
				if owner and not owner:IsNull() and owner:entindex() == casterIdx then
					buff:ForceRefresh()
				end
			end
		end
	end

	function KingLevelupAura:AttachIfEligible(unit, unitName, replaceLegacy)
		if not unitName or not UNIT_LEVEL_BONUS[unitName] then
			return
		end
		if not IsValidEntity(unit) or not unit.HasModifier or not unit.AddNewModifier then
			return
		end
		if replaceLegacy and unit.RemoveModifierByName and unit:HasModifier("modifier_boss_levelup_aura_buff") then
			unit:RemoveModifierByName("modifier_boss_levelup_aura_buff")
		end
		if unit:HasModifier("modifier_boss_levelup_aura_buff") then
			return
		end
		local king
		if unitName == "npc_king_left_LC" or unitName == "npc_king_right_LC" then
			king = unit
		else
			king = (unit:GetTeamNumber() == DOTA_TEAM_GOODGUYS) and king_left or king_right
		end
		if IsValidEntity(king) then
			unit:AddNewModifier(king, nil, "modifier_boss_levelup_aura_buff", {})
		end
	end

	local function ensureAllEligible(replaceLegacy)
		for _, king in ipairs({ king_left, king_right }) do
			if IsValidEntity(king) and king.HasModifier and king.AddNewModifier then
				if replaceLegacy and king.RemoveModifierByName and king:HasModifier("modifier_boss_levelup_aura_buff") then
					king:RemoveModifierByName("modifier_boss_levelup_aura_buff")
				end
				if not king:HasModifier("modifier_boss_levelup_aura_buff") then
					king:AddNewModifier(king, nil, "modifier_boss_levelup_aura_buff", {})
				end
			end
		end
		if AandDSystemTable then
			for _, rec in pairs(AandDSystemTable) do
				local u = rec and rec.Unit
				if IsValidEntity(u) and (not u.IsAlive or u:IsAlive()) and u.GetUnitName then
					KingLevelupAura:AttachIfEligible(u, u:GetUnitName(), replaceLegacy)
				end
			end
		end
	end

	function KingLevelupAura:EnsureAll()
		local strippedLegacy = false
		for _, king in ipairs({ king_left, king_right }) do
			if IsValidEntity(king) and king.HasModifier and king.RemoveModifierByName
				and king:HasModifier("modifier_boss_levelup_aura") then
				king:RemoveModifierByName("modifier_boss_levelup_aura")
				strippedLegacy = true
			end
		end
		ensureAllEligible(strippedLegacy)
		if strippedLegacy and GameRules and GameRules.GetGameModeEntity then
			local gameMode = GameRules:GetGameModeEntity()
			if IsValidEntity(gameMode) and gameMode.SetContextThink then
				local scheduleGameTime = require("core/schedule_game_time")
				scheduleGameTime(gameMode, "KingLevelupAuraReattach", 0.6, function()
					if GameRules:State_Get() < DOTA_GAMERULES_STATE_POST_GAME then
						ensureAllEligible(false)
					end
					return nil
				end)
			end
		end
	end
end

modifier_boss_levelup_aura = class({})

function modifier_boss_levelup_aura:IsHidden()
	return true
end

function modifier_boss_levelup_aura:IsPurgable()
	return false
end

function modifier_boss_levelup_aura:IsDebuff()
	return false
end

function modifier_boss_levelup_aura:RemoveOnDeath()
	return false
end

function modifier_boss_levelup_aura:IsAura()
	return true
end

function modifier_boss_levelup_aura:IsAuraActiveOnDeath()
	return false
end

function modifier_boss_levelup_aura:GetModifierAura()
	return "modifier_boss_levelup_aura_buff"
end

function modifier_boss_levelup_aura:GetAuraRadius()
	return 99999
end

function modifier_boss_levelup_aura:GetAuraSearchTeam()
	return DOTA_UNIT_TARGET_TEAM_FRIENDLY
end

function modifier_boss_levelup_aura:GetAuraSearchType()
	return DOTA_UNIT_TARGET_HERO + DOTA_UNIT_TARGET_BASIC
end

function modifier_boss_levelup_aura:GetAuraSearchFlags()
	return DOTA_UNIT_TARGET_FLAG_NONE
end

function modifier_boss_levelup_aura:GetAuraEntityReject(hEntity)
	if not hEntity or hEntity:IsNull() then
		return true
	end
	local reject = hEntity._rejectKingAura
	if reject ~= nil then
		return reject
	end
	reject = UNIT_LEVEL_BONUS[hEntity:GetUnitName()] == nil
	hEntity._rejectKingAura = reject
	return reject
end

modifier_boss_levelup_aura_buff = class({})

function modifier_boss_levelup_aura_buff:IsHidden()
	return false
end

function modifier_boss_levelup_aura_buff:IsPurgable()
	return false
end

function modifier_boss_levelup_aura_buff:IsDebuff()
	return false
end

function modifier_boss_levelup_aura_buff:RemoveOnDeath()
	return true
end

function modifier_boss_levelup_aura_buff:GetTexture()
	return "custom/BossLevelup"
end

function modifier_boss_levelup_aura_buff:DeclareFunctions()
	return {
		MODIFIER_PROPERTY_PREATTACK_BONUS_DAMAGE,
		MODIFIER_PROPERTY_HEALTH_REGEN_CONSTANT,
	}
end

-- MODIFIER_PROPERTY_EXTRA_HEALTH_BONUS does not apply to npc_dota_creature in Source 2;
-- apply delta event-driven on create/refresh/destroy (no polling).
function modifier_boss_levelup_aura_buff:_ApplyHealthBonus(newHpBonus)
	if not IsServer() then
		return
	end
	local applied = self._appliedHpBonus or 0
	local delta = (newHpBonus or 0) - applied
	if delta == 0 then
		return
	end
	local target = self:GetParent()
	if not IsValidEntity(target) then
		return
	end
	applyHealthBonus(target, delta)
	self._appliedHpBonus = newHpBonus or 0
end

function modifier_boss_levelup_aura_buff:_SyncFromCaster(forceSend)
	if not IsServer() then
		return
	end
	if GameRules:State_Get() >= DOTA_GAMERULES_STATE_POST_GAME then
		return
	end
	local caster = (self.GetAuraOwner and self:GetAuraOwner()) or self:GetCaster()
	if not caster or caster:IsNull() then
		return
	end
	local ad = clampByte(caster:GetContext("attackdamagelevel"))
	local h = clampByte(caster:GetContext("healthlevel"))
	local hr = clampByte(caster:GetContext("healthregenlevel"))
	local packed = packLevels(ad, h, hr)
	if forceSend or packed ~= self._packed then
		self._ad = ad
		self._h = h
		self._hr = hr
		self._packed = packed
		local hpBonus = (self._bonus and h) and (h * self._bonus.hp) or 0
		self:_ApplyHealthBonus(hpBonus)
		self:SetStackCount(ad + h + hr)
		self:SendBuffRefreshToClients()
	end
end

function modifier_boss_levelup_aura_buff:OnCreated()
	local parent = self:GetParent()
	if parent and not parent:IsNull() then
		self._bonus = UNIT_LEVEL_BONUS[parent:GetUnitName()]
	end
	self._ad = 0
	self._h = 0
	self._hr = 0
	self._packed = 0
	self._appliedHpBonus = 0
	self:SetHasCustomTransmitterData(true)

	if IsServer() then
		local caster = (self.GetAuraOwner and self:GetAuraOwner()) or self:GetCaster()
		if caster and not caster:IsNull() and parent and not parent:IsNull() then
			self._casterIdx = caster:entindex()
			self._parentIdx = parent:entindex()
			local bucket = KingLevelupAura._buffsByCaster[self._casterIdx]
			if not bucket then
				bucket = {}
				KingLevelupAura._buffsByCaster[self._casterIdx] = bucket
			end
			bucket[self._parentIdx] = self
		end
		self:_SyncFromCaster(true)
	end
end

function modifier_boss_levelup_aura_buff:OnRefresh()
	if IsServer() then
		self:_SyncFromCaster(false)
	end
end

function modifier_boss_levelup_aura_buff:OnDestroy()
	if IsServer() then
		local target = self:GetParent()
		if IsValidEntity(target) and target:IsAlive() then
			self:_ApplyHealthBonus(0)
		end
		if self._casterIdx and self._parentIdx then
			local bucket = KingLevelupAura._buffsByCaster[self._casterIdx]
			if bucket then
				bucket[self._parentIdx] = nil
				if next(bucket) == nil then
					KingLevelupAura._buffsByCaster[self._casterIdx] = nil
				end
			end
			self._casterIdx = nil
			self._parentIdx = nil
		end
	end
end

function modifier_boss_levelup_aura_buff:AddCustomTransmitterData()
	return {
		p = self._packed or 0,
	}
end

function modifier_boss_levelup_aura_buff:HandleCustomTransmitterData(data)
	if not self._bonus then
		local parent = self:GetParent()
		if parent and not parent:IsNull() then
			self._bonus = UNIT_LEVEL_BONUS[parent:GetUnitName()]
		end
	end
	local packed = (data and data.p) or 0
	self._packed = packed
	self._ad, self._h, self._hr = unpackLevels(packed)
end

function modifier_boss_levelup_aura_buff:GetModifierPreAttack_BonusDamage()
	local b = self._bonus
	return (b and self._ad) and (self._ad * b.dmg) or 0
end

function modifier_boss_levelup_aura_buff:GetModifierConstantHealthRegen()
	local b = self._bonus
	return (b and self._hr) and (self._hr * b.regen) or 0
end
