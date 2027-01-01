if CombatSystem == nil then
	CombatSystem = {}
end

local ATTACK_SHORT_TO_NAME = {
	B = "normal",
	P = "pierce",
	M = "magic",
	S = "siege",
	L = "chaos",
	H = "hero",
}

local DEFENSE_SHORT_TO_NAME = {
	Z = "large",
	S = "medium",
	W = "small",
	C = "fort",
	B = "none",
	H = "hero",
}

local DEFAULT_AANDD_TABLE = require("config/armor_multipliers")

-- Pre-indexed modifier lookup tables (O(1) dispatch on single FindAllModifiers pass).
local LIFESTEAL_MODIFIERS = {
	modifier_jn_king_50_buff = { bucket = "total", value = 0.15 },
	modifier_jn_Q3_10 = { bucket = "b1", special = "lifesteal", scale = 0.01, fallback = 0.18 },
	modifier_jn_Q3_20a = { bucket = "b1", special = "lifesteal", scale = 0.01, fallback = 0.40 },
	modifier_jn_E5_10b_buff = { bucket = "b1", value = 0.32 },
	modifier_jn_hire_10b_buff = { bucket = "b1", value = 0.20 },
	modifier_armament_24_buff = { bucket = "item24" },
	modifier_jn_G1_10a_buff = { bucket = "b2", value = 0.30 },
	modifier_jn_G1_00_buff = { bucket = "b2", value = 0.15 },
	modifier_jn_general_3_buff = { bucket = "b2", value = 0.15 },
}

-- Checked in descending tier order to match original math.max across all 3 items.
local ARMAMENT_24_TIERS = {
	{ item = "item_armament_24_level3", value = 0.30 },
	{ item = "item_armament_24_level2", value = 0.20 },
	{ item = "item_armament_24", value = 0.10 },
}

-- Magic-attack absorb shields, applied in fixed order to match DamageFilter.
local SHIELD_ORDER = {
	{ key = "jn_X5_00c", contextKey = "jn_X5_00c_absorb", modifierName = "modifier_jn_X5_00c_buff", field = "_x5Shield00", activeKey = "hasX5_00c" },
	{ key = "jn_X5_10c", contextKey = "jn_X5_10c_absorb", modifierName = "modifier_jn_X5_10c_buff", field = "_x5Shield10", activeKey = "hasX5_10c" },
}

local SHIELD_BY_KEY = {
	jn_X5_00c = SHIELD_ORDER[1],
	jn_X5_10c = SHIELD_ORDER[2],
	[1] = SHIELD_ORDER[1],
	[2] = SHIELD_ORDER[2],
}

local VAL_KING_50 = LIFESTEAL_MODIFIERS.modifier_jn_king_50_buff.value
local VAL_E5_10B = LIFESTEAL_MODIFIERS.modifier_jn_E5_10b_buff.value
local VAL_HIRE_10B = LIFESTEAL_MODIFIERS.modifier_jn_hire_10b_buff.value
local VAL_G1_10A = LIFESTEAL_MODIFIERS.modifier_jn_G1_10a_buff.value
local VAL_G1_00 = LIFESTEAL_MODIFIERS.modifier_jn_G1_00_buff.value
local VAL_GENERAL_3 = LIFESTEAL_MODIFIERS.modifier_jn_general_3_buff.value
local MAX_ARMAMENT_24 = ARMAMENT_24_TIERS[1].value

local TRACKED_SELF_ABILITIES = {
	jn_king_50 = "_hasKing50",
	jn_Q3_10 = "_hasQ3_10",
	jn_Q3_20a = "_hasQ3_20a",
	jn_E5_10b = "_hasE5_10b",
}

local TRACKED_MATCH_ABILITIES = {
	jn_hire_10b = "hasHire10b",
	jn_G1_00 = "hasG1_00",
	jn_G1_10a = "hasG1_10a",
	jn_general_3 = "hasGeneral3",
	jn_G2_00 = "hasG2_00",
	jn_G2_10a = "hasG2_10a",
	jn_X5_00c = "hasX5_00c",
	jn_X5_10c = "hasX5_10c",
}

-- Used on script_reload to recover auras lingering up to 0.5s after source death.
local RESCAN_AURA_MODIFIERS = {
	modifier_jn_hire_10b_buff = "hasHire10b",
	modifier_armament_24_buff = "hasArmament24",
	modifier_jn_G1_00_buff = "hasG1_00",
	modifier_jn_G1_10a_buff = "hasG1_10a",
	modifier_jn_general_3_buff = "hasGeneral3",
	modifier_jn_G2_00_buff = "hasG2_00",
	modifier_jn_G2_10a_buff = "hasG2_10a",
}

-- Pre-indexed unit-name cache for passive lifesteal abilities (fallback if passive mod absent).
local UNIT_LIFESTEAL_ABILITY = {
	npc_unit_Q3_10_BZ = { abilityName = "jn_Q3_10", fallback = 0.18 },
	npc_unit_Q3_20_BZ = { abilityName = "jn_Q3_20a", fallback = 0.40 },
}

local _matrix = nil
local _abilityLifestealCache = {}
local _unitLifestealCache = {}
local _recordInnateLifesteal = setmetatable({}, { __mode = "k" })
local _damageMessageViewers = nil
local _damageMessageSynced = false
local FX_THROTTLE_INTERVAL = 0.25
local _lifestealFxNextTime = setmetatable({}, { __mode = "k" })
local _reflectFxNextTime = setmetatable({}, { __mode = "k" })
local _kingLeftRef, _kingLeftIdx, _kingLeftUnknown = nil, nil, false
local _kingRightRef, _kingRightIdx, _kingRightUnknown = nil, nil, false
local _matchTracking = false
local _active = {}

function CombatSystem:RebuildMatrix()
	local source = _G.AandD_table or DEFAULT_AANDD_TABLE
	local matrix = {}
	for atkShort, atkName in pairs(ATTACK_SHORT_TO_NAME) do
		local row = {}
		for defShort, defName in pairs(DEFENSE_SHORT_TO_NAME) do
			row[defName] = source[atkShort .. defShort] or 1
		end
		matrix[atkName] = row
	end
	_matrix = matrix
	return matrix
end

function CombatSystem:RefreshDamageMessageViewers()
	local viewers = {}
	if AllPlayers and PlayerS then
		for _, playerPosition in pairs(AllPlayers) do
			local ps = PlayerS[playerPosition]
			if ps and ps.show_damage_message == true then
				viewers[#viewers + 1] = playerPosition
			end
		end
	end
	_damageMessageViewers = viewers
	_damageMessageSynced = true
end

function CombatSystem:ResetCaches()
	_matrix = nil
	_abilityLifestealCache = {}
	_unitLifestealCache = {}
	_recordInnateLifesteal = setmetatable({}, { __mode = "k" })
	_damageMessageViewers = nil
	_damageMessageSynced = false
	_lifestealFxNextTime = setmetatable({}, { __mode = "k" })
	_reflectFxNextTime = setmetatable({}, { __mode = "k" })
	_kingLeftRef, _kingLeftIdx, _kingLeftUnknown = nil, nil, false
	_kingRightRef, _kingRightIdx, _kingRightUnknown = nil, nil, false
	_matchTracking = false
	_active = {}
end

function CombatSystem:NoteAbility(unit, abilityName)
	if not abilityName then
		return
	end
	local selfField = TRACKED_SELF_ABILITIES[abilityName]
	if selfField and unit then
		unit[selfField] = true
		return
	end
	local matchField = TRACKED_MATCH_ABILITIES[abilityName]
	if matchField then
		_active[matchField] = true
	end
end

function CombatSystem:NoteArmament24()
	_active.hasArmament24 = true
end

function CombatSystem:NoteX5Shield(target, keyOrTier, absorb)
	if not target then
		return
	end
	local cfg = SHIELD_BY_KEY[keyOrTier]
	if cfg then
		_active[cfg.activeKey] = true
		target[cfg.field] = absorb
	end
end

function CombatSystem:IsMatchTracking()
	return _matchTracking
end

local function scanUnitForTracking(self, u)
	if not u or (IsValidEntity and not IsValidEntity(u)) then
		return
	end
	if u.GetAbilityCount and u.GetAbilityByIndex then
		for i = 0, u:GetAbilityCount() - 1 do
			local ab = u:GetAbilityByIndex(i)
			if ab and (not IsValidEntity or IsValidEntity(ab)) then
				self:NoteAbility(u, ab:GetAbilityName())
			end
		end
	end
	if u.HasModifier then
		for modName, field in pairs(RESCAN_AURA_MODIFIERS) do
			if not _active[field] and u:HasModifier(modName) then
				_active[field] = true
			end
		end
		for i = 1, #SHIELD_ORDER do
			local cfg = SHIELD_ORDER[i]
			if u:HasModifier(cfg.modifierName) then
				_active[cfg.activeKey] = true
				u[cfg.field] = (u.GetContext and u:GetContext(cfg.contextKey)) or 0
			end
		end
	end
end

function CombatSystem:ArmMatchTracking()
	_matchTracking = true
	if AandDSystemTable then
		for _, rec in pairs(AandDSystemTable) do
			if rec and rec.Unit then
				scanUnitForTracking(self, rec.Unit)
			end
		end
	end
	scanUnitForTracking(self, king_left)
	scanUnitForTracking(self, king_right)
	if PlayerS then
		for pos = 1, 8 do
			local hero = PlayerS[pos] and PlayerS[pos].Hero
			if hero and (not IsValidEntity or IsValidEntity(hero)) then
				scanUnitForTracking(self, hero)
				if hero.HasItemInInventory then
					for i = 1, #ARMAMENT_24_TIERS do
						if hero:HasItemInInventory(ARMAMENT_24_TIERS[i].item) then
							_active.hasArmament24 = true
							break
						end
					end
				end
			end
		end
	end
end

function CombatSystem:GetAttackArmorMultiplier(attackType, defenseType)
	if not _matrix then
		self:RebuildMatrix()
	end
	local row = _matrix[attackType]
	if row then
		return row[defenseType] or 1
	end
	return 1
end

local function getAttackResistance(damagedAandD, attackType)
	if damagedAandD.Resistance and damagedAandD.Resistance[attackType] ~= nil then
		return damagedAandD.Resistance[attackType]
	end
	if damagedAandD.GetAttacktypeResistance then
		local res = damagedAandD:GetAttacktypeResistance(attackType)
		if res ~= nil then
			return res
		end
	end
	local defenseType = damagedAandD.Defensetype or (damagedAandD.GetDefensetype and damagedAandD:GetDefensetype())
	return 1 - CombatSystem:GetAttackArmorMultiplier(attackType, defenseType)
end

local function getModifierSpecialLifesteal(modName, sourceUnit, mod, entry)
	local cached = _abilityLifestealCache[modName]
	if cached ~= nil then
		return cached
	end
	if not mod and sourceUnit.FindModifierByName then
		mod = sourceUnit:FindModifierByName(modName)
	end
	local ab = mod and mod.GetAbility and mod:GetAbility()
	if ab and not ab:IsNull() then
		local val = ab:GetSpecialValueFor(entry.special) * entry.scale
		_abilityLifestealCache[modName] = val
		return val
	end
	return entry.fallback
end

local function lookupAandDByIndex(unit, index)
	if GetAandDSystemByIndex then
		return GetAandDSystemByIndex(unit, index)
	end
	return GetAandDSystem and GetAandDSystem(unit) or nil
end

local function getUnitInnateLifesteal(unit, sourceAandD)
	local recCached = _recordInnateLifesteal[sourceAandD]
	if recCached ~= nil then
		return recCached
	end
	local unitName = unit:GetUnitName()
	local cached = _unitLifestealCache[unitName]
	if cached ~= nil then
		_recordInnateLifesteal[sourceAandD] = cached
		return cached
	end
	local entry = UNIT_LIFESTEAL_ABILITY[unitName]
	if not entry then
		_unitLifestealCache[unitName] = 0
		_recordInnateLifesteal[sourceAandD] = 0
		return 0
	end
	local ab = unit:FindAbilityByName(entry.abilityName)
	if not ab then
		return 0
	end
	local val = ab:GetSpecialValueFor("lifesteal") * 0.01
	_unitLifestealCache[unitName] = val
	_recordInnateLifesteal[sourceAandD] = val
	return val
end

local function applyShieldDelta(target, absorb, damage, cfg, writeField)
	absorb = absorb - damage
	if writeField then
		target[cfg.field] = absorb
	end
	target:SetContextNum(cfg.contextKey, absorb, 0)
	if absorb <= 0 then
		target:RemoveModifierByName(cfg.modifierName)
	end
	return absorb < 0 and -absorb or 0
end

local function absorbOneUntracked(target, damage, cfg)
	if not target:HasModifier(cfg.modifierName) then
		return damage
	end
	local absorb = target:GetContext(cfg.contextKey) or 0
	if absorb <= 0 then
		return damage
	end
	return applyShieldDelta(target, absorb, damage, cfg, false)
end

local function absorbOneTracked(target, damage, cfg)
	local field = cfg.field
	local absorb = target[field]
	if not absorb or absorb <= 0 then
		return damage
	end
	if not target:HasModifier(cfg.modifierName) then
		target[field] = 0
		return damage
	end
	return applyShieldDelta(target, absorb, damage, cfg, true)
end

function CombatSystem:AbsorbX5Shields(target, damage)
	if damage <= 0 then
		return damage
	end
	if _matchTracking and not _active.hasX5_00c and not _active.hasX5_10c then
		return damage
	end
	for i = 1, #SHIELD_ORDER do
		local cfg = SHIELD_ORDER[i]
		if _matchTracking then
			if _active[cfg.activeKey] then
				damage = absorbOneTracked(target, damage, cfg)
			end
		else
			damage = absorbOneUntracked(target, damage, cfg)
		end
		if damage <= 0 then
			return 0
		end
	end
	return damage
end

local function syncKingIndex(king, ref, idx, unknown)
	if king == ref then
		return ref, idx, unknown
	end
	if king == nil then
		return nil, nil, false
	end
	if IsValidEntity and not IsValidEntity(king) then
		return king, nil, false
	end
	if king.entindex then
		return king, king:entindex(), false
	end
	return king, nil, true
end

local function getPlayerHero(playerOwnerID)
	if playerOwnerID == -1 then
		return nil
	end
	local playerPosition = PlayerCalc:GetPlayerPositionByID(playerOwnerID)
	local ps = playerPosition and PlayerS[playerPosition]
	return ps and ps.Hero or nil
end

local function canSpawnThrottledFX(cache, unit)
	if not GameRules or not GameRules.GetGameTime then
		return true
	end
	local now = GameRules:GetGameTime()
	local nextTime = cache[unit]
	if nextTime and now < nextTime then
		return false
	end
	cache[unit] = now + FX_THROTTLE_INTERVAL
	return true
end

local function spawnLifestealFX(sourceUnit)
	if sourceUnit:GetHealthPercent() == 100 then
		return
	end
	if not canSpawnThrottledFX(_lifestealFxNextTime, sourceUnit) then
		return
	end
	local particleId = ParticleManager:CreateParticle(
		"particles/generic_gameplay/generic_lifesteal.vpcf",
		PATTACH_CUSTOMORIGIN,
		sourceUnit
	)
	ParticleManager:SetParticleControlEnt(
		particleId,
		0,
		sourceUnit,
		PATTACH_POINT_FOLLOW,
		nil,
		sourceUnit:GetOrigin(),
		true
	)
	ParticleManager:ReleaseParticleIndex(particleId)
end

local function spawnReflectFX(damagedUnit, sourceUnit)
	if not canSpawnThrottledFX(_reflectFxNextTime, damagedUnit) then
		return
	end
	local particleId = ParticleManager:CreateParticle(
		"particles/units/heroes/hero_nyx_assassin/nyx_assassin_spiked_carapace_hit.vpcf",
		PATTACH_ABSORIGIN_FOLLOW,
		damagedUnit
	)
	ParticleManager:SetParticleControlEnt(
		particleId,
		1,
		sourceUnit,
		PATTACH_ABSORIGIN_FOLLOW,
		"attach_hitloc",
		sourceUnit:GetOrigin(),
		true
	)
	ParticleManager:SetParticleControl(particleId, 2, Vector(0.2, 0, 0))
	ParticleManager:ReleaseParticleIndex(particleId)
end

-- Untracked fallback intentionally omits isRanged filtering for G1 to match standalone combat-compat.lua mocks.
local function scanAttackerLifesteal(sourceUnit, sourceAandD)
	local lifestealTotal = 0
	local lifesteal1 = 0
	local lifesteal2 = 0
	local hasKing50 = false
	local hasArmament24 = false
	local sawQ3Modifier = false

	-- Prefer GetModifierCount + GetModifierNameByIndex to avoid FindAllModifiers table allocation and handle boxing.
	local useIndex = sourceUnit.GetModifierCount and sourceUnit.GetModifierNameByIndex
	local mods, count
	if useIndex then
		count = sourceUnit:GetModifierCount()
	else
		mods = sourceUnit:FindAllModifiers()
		count = #mods
	end

	for i = 1, count do
		local mod, modName
		if useIndex then
			modName = sourceUnit:GetModifierNameByIndex(i - 1)
		else
			mod = mods[i]
			modName = mod:GetName()
		end
		local entry = modName and LIFESTEAL_MODIFIERS[modName]
		if entry then
			local bucket = entry.bucket
			if bucket == "total" then
				if not hasKing50 then
					hasKing50 = true
					lifestealTotal = lifestealTotal + entry.value
				end
			elseif bucket == "b1" then
				local val = entry.value
				if val == nil then
					sawQ3Modifier = true
					val = getModifierSpecialLifesteal(modName, sourceUnit, mod, entry)
				end
				if val > lifesteal1 then
					lifesteal1 = val
				end
			elseif bucket == "b2" then
				if entry.value > lifesteal2 then
					lifesteal2 = entry.value
				end
			elseif bucket == "item24" then
				hasArmament24 = true
			end
		end
	end

	if not sawQ3Modifier then
		local innate = getUnitInnateLifesteal(sourceUnit, sourceAandD)
		if innate > lifesteal1 then
			lifesteal1 = innate
		end
	end

	return lifestealTotal, lifesteal1, lifesteal2, hasArmament24
end

local function scanAttackerLifestealTracked(sourceUnit, sourceAandD, isRanged)
	local lifestealTotal = 0
	local lifesteal1 = 0
	local lifesteal2 = 0
	local hasArmament24 = false
	local sawQ3Modifier = false

	if sourceUnit._hasKing50 and sourceUnit:HasModifier("modifier_jn_king_50_buff") then
		lifestealTotal = VAL_KING_50
	end

	if sourceUnit._hasQ3_20a and sourceUnit:HasModifier("modifier_jn_Q3_20a") then
		sawQ3Modifier = true
		local val = getModifierSpecialLifesteal("modifier_jn_Q3_20a", sourceUnit, nil, LIFESTEAL_MODIFIERS.modifier_jn_Q3_20a)
		if val > lifesteal1 then
			lifesteal1 = val
		end
	end
	if sourceUnit._hasQ3_10 and sourceUnit:HasModifier("modifier_jn_Q3_10") then
		sawQ3Modifier = true
		local val = getModifierSpecialLifesteal("modifier_jn_Q3_10", sourceUnit, nil, LIFESTEAL_MODIFIERS.modifier_jn_Q3_10)
		if val > lifesteal1 then
			lifesteal1 = val
		end
	end
	if lifesteal1 < VAL_E5_10B and sourceUnit._hasE5_10b and sourceUnit:HasModifier("modifier_jn_E5_10b_buff") then
		lifesteal1 = VAL_E5_10B
	end
	if lifesteal1 < VAL_HIRE_10B and _active.hasHire10b and sourceUnit:HasModifier("modifier_jn_hire_10b_buff") then
		lifesteal1 = VAL_HIRE_10B
	end
	if not sawQ3Modifier and (sourceUnit._hasQ3_10 or sourceUnit._hasQ3_20a) then
		local innate = getUnitInnateLifesteal(sourceUnit, sourceAandD)
		if innate > lifesteal1 then
			lifesteal1 = innate
		end
	end

	if not isRanged then
		if _active.hasG1_10a and sourceUnit:HasModifier("modifier_jn_G1_10a_buff") then
			lifesteal2 = VAL_G1_10A
		elseif _active.hasG1_00 and sourceUnit:HasModifier("modifier_jn_G1_00_buff") then
			lifesteal2 = VAL_G1_00
		end
	end
	if lifesteal2 < VAL_GENERAL_3 and _active.hasGeneral3 and sourceUnit:HasModifier("modifier_jn_general_3_buff") then
		lifesteal2 = VAL_GENERAL_3
	end
	if lifesteal2 < MAX_ARMAMENT_24 and _active.hasArmament24 and sourceUnit:HasModifier("modifier_armament_24_buff") then
		hasArmament24 = true
	end

	return lifestealTotal, lifesteal1, lifesteal2, hasArmament24
end

function CombatSystem:DamageFilter(filterTable)
	local victimIndex = filterTable.entindex_victim_const
	local attackerIndex = filterTable.entindex_attacker_const
	if not victimIndex or not attackerIndex then
		return true
	end

	if not _damageMessageSynced then
		self:RefreshDamageMessageViewers()
	end
	local viewerCount = #_damageMessageViewers

	_kingLeftRef, _kingLeftIdx, _kingLeftUnknown = syncKingIndex(king_left, _kingLeftRef, _kingLeftIdx, _kingLeftUnknown)
	_kingRightRef, _kingRightIdx, _kingRightUnknown = syncKingIndex(king_right, _kingRightRef, _kingRightIdx, _kingRightUnknown)

	local isPhysical = (filterTable.damagetype_const == DAMAGE_TYPE_PHYSICAL)
	local mayHitKing = _kingLeftUnknown or _kingRightUnknown or victimIndex == _kingLeftIdx or victimIndex == _kingRightIdx
	if not isPhysical and not mayHitKing and viewerCount == 0 then
		return true
	end

	local damagedUnit = EntIndexToHScript(victimIndex)
	local sourceUnit = EntIndexToHScript(attackerIndex)
	if not damagedUnit or not sourceUnit then
		return true
	end

	local sourceOwnerID = nil

	if isPhysical then
		local damagedAandD = lookupAandDByIndex(damagedUnit, victimIndex)
		local sourceAandD = lookupAandDByIndex(sourceUnit, attackerIndex)
		if damagedAandD and sourceAandD then
			local attackType = sourceAandD.AttackType or sourceAandD:GetAttackType()
			local isMagicAttack = (attackType == "magic")
			local resistance = getAttackResistance(damagedAandD, attackType)
			local damage = filterTable.damage

			local isRanged = sourceAandD._isRanged
			if isRanged == nil then
				isRanged = sourceUnit:IsRangedAttacker()
				sourceAandD._isRanged = isRanged
			end
			local reflectRatio = 0

			if isMagicAttack then
				damage = self:AbsorbX5Shields(damagedUnit, damage)
			end
			if not isRanged then
				if (not _matchTracking or _active.hasG2_10a) and damagedUnit:HasModifier("modifier_jn_G2_10a_buff") then
					reflectRatio = 0.15
				elseif (not _matchTracking or _active.hasG2_00) and damagedUnit:HasModifier("modifier_jn_G2_00_buff") then
					reflectRatio = 0.10
				end
			end

			local pureDamage = damage * (1 - resistance)
			filterTable.damage = pureDamage

			local lifestealTotal, lifesteal1, lifesteal2, hasArmament24
			if _matchTracking then
				lifestealTotal, lifesteal1, lifesteal2, hasArmament24 = scanAttackerLifestealTracked(sourceUnit, sourceAandD, isRanged)
			else
				lifestealTotal, lifesteal1, lifesteal2, hasArmament24 = scanAttackerLifesteal(sourceUnit, sourceAandD)
			end

			if hasArmament24 and lifesteal2 < MAX_ARMAMENT_24 then
				if sourceOwnerID == nil then
					sourceOwnerID = sourceUnit:GetPlayerOwnerID()
				end
				local sourceHero = getPlayerHero(sourceOwnerID)
				if sourceHero then
					for i = 1, #ARMAMENT_24_TIERS do
						local tier = ARMAMENT_24_TIERS[i]
						if sourceHero:HasItemInInventory(tier.item) then
							if tier.value > lifesteal2 then
								lifesteal2 = tier.value
							end
							break
						end
					end
				end
			end

			local totalLifesteal = lifestealTotal + lifesteal1 + lifesteal2
			if totalLifesteal > 0 and pureDamage > 0 then
				spawnLifestealFX(sourceUnit)
				sourceUnit:Heal(pureDamage * totalLifesteal, sourceUnit)
			end

			if reflectRatio > 0 and pureDamage > 0 then
				spawnReflectFX(damagedUnit, sourceUnit)
				DamageManager:SpellDamage(damagedUnit, sourceUnit, pureDamage * reflectRatio)
			end
		end
	end

	if mayHitKing and (damagedUnit == king_left or damagedUnit == king_right) then
		if sourceOwnerID == nil then
			sourceOwnerID = sourceUnit:GetPlayerOwnerID()
		end
		if sourceOwnerID ~= -1 then
			local playerPosition = PlayerCalc:GetPlayerPositionByID(sourceOwnerID)
			local ps = playerPosition and PlayerS[playerPosition]
			if ps then
				ps.MVP_DamageToKing = ps.MVP_DamageToKing + filterTable.damage
			end
		end
	end

	if viewerCount > 0 then
		if sourceOwnerID == nil then
			sourceOwnerID = sourceUnit:GetPlayerOwnerID()
		end
		if PlayerResource:IsValidPlayer(sourceOwnerID) then
			for i = 1, viewerCount do
				local playerPosition = _damageMessageViewers[i]
				local ps = PlayerS[playerPosition]
				if ps and ps.show_damage_message == true then
					local pid = PlayerCalc:GetPlayerIDByPosition(playerPosition)
					if PlayerResource:IsValidPlayer(pid) then
						SendOverheadEventMessage(
							PlayerResource:GetPlayer(pid),
							OVERHEAD_ALERT_DAMAGE,
							damagedUnit,
							filterTable.damage,
							nil
						)
					end
				end
			end
		end
	end

	return true
end

return CombatSystem
