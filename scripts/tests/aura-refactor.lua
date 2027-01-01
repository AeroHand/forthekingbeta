-- Lua 5.3+. Run from repository root: lua scripts/tests/aura-refactor.lua
-- Verifies O(N) Q3_00 Lua aura, event-driven F4_11a notification, filtered portal aura, and client modifier parity.
local vscripts = "game/dota_addons/wangzhetest/scripts/vscripts/"
package.path = vscripts .. "?.lua;" .. package.path

local isServer = true
function class(t)
	return t or {}
end
function IsServer()
	return isServer
end
function IsValidEntity(u)
	return u ~= nil and not u.removed
end
function LinkLuaModifier() end

DOTA_TEAM_GOODGUYS = 2
DOTA_TEAM_BADGUYS = 3
DOTA_UNIT_TARGET_TEAM_FRIENDLY = 1
DOTA_UNIT_TARGET_HERO = 1
DOTA_UNIT_TARGET_CREEP = 2
DOTA_UNIT_TARGET_BASIC = 18
DOTA_UNIT_TARGET_FLAG_NONE = 0
DOTA_UNIT_TARGET_FLAG_INVULNERABLE = 64
FIND_ANY_ORDER = 0
LUA_MODIFIER_MOTION_NONE = 0
MODIFIER_PROPERTY_ATTACKSPEED_BONUS_CONSTANT = 101
MODIFIER_PROPERTY_PHYSICAL_ARMOR_BONUS = 102
MODIFIER_PROPERTY_PREATTACK_BONUS_DAMAGE = 103

local now = 10.0
GameRules = { GetGameTime = function() return now end }

require("abilities/lua/jn_q3_00")
require("modifiers/modifier_jn_q3_00")
require("modifiers/modifier_portal_aura")
local raceQ = require("abilities/race_q")
local raceF = require("abilities/race_f")
local common = require("abilities/common")

-- 1. Verify server/client LinkLuaModifier parity statically
local function testClientLinkParity()
	local function readLinks(file)
		local f = assert(io.open(vscripts .. file, "rb"))
		local text = f:read("*a")
		f:close()
		local links = {}
		for mod, path in text:gmatch('LinkLuaModifier%("([^"]+)"%s*,%s*"([^"]+)"') do
			links[mod] = path
		end
		return links
	end
	local serverLinks = readLinks("addon_game_mode.lua")
	local clientLinks = readLinks("addon_game_mode_client.lua")
	for mod, path in pairs(serverLinks) do
		assert(clientLinks[mod] == path, "addon_game_mode_client.lua missing/mismatched LinkLuaModifier for " .. mod)
	end
	assert(clientLinks.modifier_jn_Q3_00_buff == "modifiers/modifier_jn_q3_00")
	assert(clientLinks.modifier_portal_aura == "modifiers/modifier_portal_aura")
	assert(clientLinks.modifier_jidiguanghuang_buff == "modifiers/modifier_portal_aura")
end

-- 2. jn_Q3_00 intrinsic modifier tests + golden differential against legacy raceQ.jn_Q3_00
local function testQ3Aura()
	assert(jn_Q3_00:GetIntrinsicModifierName() == "modifier_jn_Q3_00_buff")
	modifier_jn_Q3_00_buff._ResetRegistry()

	local function makeQ3Unit(name, team, x, y, opts)
		opts = opts or {}
		local u = {
			name = name,
			team = team,
			x = x,
			y = y,
			alive = opts.alive ~= false,
			isEffigy = opts.isEffigy == true,
			originReads = 0,
			legacyStacks = nil,
		}
		function u:GetUnitName() return self.name end
		function u:GetTeamNumber() return self.team end
		function u:IsAlive() return self.alive end
		function u:HasAbility(abName) return abName == "build_base" and self.isEffigy end
		function u:GetAbsOrigin()
			self.originReads = self.originReads + 1
			return { x = self.x, y = self.y, z = 0 }
		end
		function u:FindAbilityByName(abName) return abName == "jn_Q3_00" and self._ab or nil end
		function u:HasModifier(modName) return modName == "modifier_jn_Q3_00_buff" and self.legacyStacks ~= nil end
		function u:SetModifierStackCount(_, _, v) self.legacyStacks = v end
		function u:RemoveModifierByName() self.legacyStacks = nil end
		local vals = opts.values or { attackspeed1 = 5, attackspeed2 = 10, maxattackspeed = 50, radius = 1000 }
		local ab = {
			IsNull = function() return false end,
			GetSpecialValueFor = function(_, key) return vals[key] end,
			ApplyDataDrivenModifier = function(_, _, target) target.legacyStacks = 0 end,
		}
		u._ab = ab
		local mod = setmetatable({ stacks = 0, interval = nil }, { __index = modifier_jn_Q3_00_buff })
		function mod:GetParent() return u end
		function mod:GetAbility() return ab end
		function mod:GetStackCount() return self.stacks end
		function mod:SetStackCount(v) self.stacks = v end
		function mod:StartIntervalThink(dt) self.interval = dt end
		return u, mod
	end

	local function tickAll(mods)
		for i = 1, #mods do
			mods[i]:OnIntervalThink()
		end
	end

	-- Metadata & client-mode behavior (IsServer() == false)
	isServer = false
	local _, mClient = makeQ3Unit("npc_unit_Q3_10_BZ", 2, 0, 0)
	mClient:OnCreated()
	assert(mClient.interval == nil, "client must not start interval think")
	assert(mClient:IsHidden() == true and mClient:IsPurgable() == false and mClient:IsDebuff() == false and mClient:RemoveOnDeath() == true)
	assert(mClient:GetTexture() == "custom/jn_Q3_00")
	local decl = mClient:DeclareFunctions()
	assert(#decl == 1 and decl[1] == MODIFIER_PROPERTY_ATTACKSPEED_BONUS_CONSTANT)
	mClient.stacks = 20
	assert(mClient:IsHidden() == false and mClient:GetModifierAttackSpeedBonus_Constant() == 20)
	isServer = true

	-- Invalid parent & Troop Effigy early return without starting think
	local badMod = setmetatable({ interval = nil }, { __index = modifier_jn_Q3_00_buff })
	function badMod:GetParent() return nil end
	function badMod:StartIntervalThink(dt) self.interval = dt end
	badMod:OnCreated()
	assert(badMod.interval == nil)

	local _, effigyEarly = makeQ3Unit("npc_unit_Q3_20_BZ", 2, 0, 0, { isEffigy = true })
	effigyEarly:OnCreated()
	assert(effigyEarly.interval == nil and effigyEarly.stacks == 0)

	-- Lone Q3_00 -> 0 hidden; lone Q3_10 -> 5 visible; lone Q3_20 -> 10 visible
	local _, m00 = makeQ3Unit("npc_unit_Q3_00_BZ", 2, 0, 0)
	m00:OnCreated()
	assert(m00.stacks == 0 and m00:IsHidden() == true and m00.interval == 0.5)

	local _, m10 = makeQ3Unit("npc_unit_Q3_10_BZ", 2, 0, 0)
	m10:OnCreated()
	assert(m10.stacks == 5 and m10:IsHidden() == false and m10:GetModifierAttackSpeedBonus_Constant() == 5)
	m10:OnDestroy()

	local _, m20 = makeQ3Unit("npc_unit_Q3_20_BZ", 2, 0, 0)
	m20:OnCreated()
	assert(m20.stacks == 10 and m20:IsHidden() == false and m20:GetModifierAttackSpeedBonus_Constant() == 10)
	m00:OnDestroy()
	m20:OnDestroy()

	-- Zero return from GetSpecialValueFor falls back to defaults (5/10/50/1000)
	modifier_jn_Q3_00_buff._ResetRegistry()
	local _, mZero = makeQ3Unit("npc_unit_Q3_20_BZ", 2, 0, 0, {
		values = { attackspeed1 = 0, attackspeed2 = 0, maxattackspeed = 0, radius = 0 },
	})
	mZero:OnCreated()
	assert(mZero.stacks == 10, "GetSpecialValueFor returning 0 must fall back to default 10")
	mZero:OnDestroy()

	-- Golden differential check vs legacy raceQ.jn_Q3_00 on identical mixed cluster
	modifier_jn_Q3_00_buff._ResetRegistry()
	now = 20.0
	local u0, q0 = makeQ3Unit("npc_unit_Q3_00_BZ", 2, 0, 0)
	local u1a, q1a = makeQ3Unit("npc_unit_Q3_10_BZ", 2, 100, 0)
	local u1b, q1b = makeQ3Unit("npc_unit_Q3_10_BZ", 2, 1000, 0) -- boundary included
	local u1far, q1far = makeQ3Unit("npc_unit_Q3_10_BZ", 2, 2001, 0) -- outside all other radii
	local u2a, q2a = makeQ3Unit("npc_unit_Q3_20_BZ", 2, -200, 0)
	local u2b, q2b = makeQ3Unit("npc_unit_Q3_20_BZ", 2, 0, 300)
	local uEnemy, enemy = makeQ3Unit("npc_unit_Q3_20_BZ", 3, 0, 0)
	local uEffigy, effigy = makeQ3Unit("npc_unit_Q3_20_BZ", 2, 0, 0, { isEffigy = true })
	local uGraft, graft = makeQ3Unit("npc_unit_E2_11_BS", 2, 0, 0)
	local units = { u0, u1a, u1b, u1far, u2a, u2b, uEnemy, uEffigy, uGraft }
	local all = { q0, q1a, q1b, q1far, q2a, q2b, enemy, effigy, graft }
	for _, m in ipairs(all) do m:OnCreated() end
	now = 20.5
	tickAll(all)

	local function runLegacy(targetUnit, mode, targets)
		for _, src in ipairs(targets) do
			if src.team == targetUnit.team then
				local dx, dy = src.x - targetUnit.x, src.y - targetUnit.y
				if dx * dx + dy * dy <= 1000 * 1000 then
					raceQ.jn_Q3_00({
						caster = targetUnit, target = src, Mode = mode,
						Name1 = "npc_unit_Q3_10_BZ", Name2 = "npc_unit_Q3_20_BZ",
					})
				end
			end
		end
	end
	for _, receiver in ipairs({ u0, uGraft, uEnemy, u1far }) do
		runLegacy(receiver, 1, units)
	end
	assert(q0.stacks == (u0.legacyStacks or 0) and q0.stacks == 30)
	assert(graft.stacks == (uGraft.legacyStacks or 0) and graft.stacks == 30)
	assert(enemy.stacks == (uEnemy.legacyStacks or 0) and enemy.stacks == 10)
	assert(q1far.stacks == (u1far.legacyStacks or 0) and q1far.stacks == 5)

	-- script_reload persistence check: re-executing modifier file preserves live sources
	dofile(vscripts .. "modifiers/modifier_jn_q3_00.lua")
	now = 20.75
	tickAll({ q0, graft })
	assert(q0.stacks == 30 and graft.stacks == 30, "script_reload must preserve live Q3 registry")

	-- Death & OnDestroy cleanup matches legacy Mode 2
	u2a.alive = false
	q2b:OnDestroy()
	q1a:OnDestroy()
	q1b:OnDestroy()
	now = 21.0
	tickAll({ q0, graft })
	runLegacy(u0, 2, { u2a, u2b, u1a, u1b })
	runLegacy(uGraft, 2, { u2a, u2b, u1a, u1b })
	assert(q0.stacks == (u0.legacyStacks or 0) and q0.stacks == 0 and q0:IsHidden() == true)
	assert(graft.stacks == (uGraft.legacyStacks or 0) and graft.stacks == 0 and graft:IsHidden() == true)

	-- Cap + per-tick origin cache check with 30x Q3_20 at origin
	modifier_jn_Q3_00_buff._ResetRegistry()
	local units30, mods30 = {}, {}
	for i = 1, 30 do
		local u, m = makeQ3Unit("npc_unit_Q3_20_BZ", 2, 0, 0)
		units30[i] = u
		mods30[i] = m
		m:OnCreated()
	end
	now = 30.0
	for i = 1, 30 do units30[i].originReads = 0 end
	tickAll(mods30)
	for i = 1, 30 do
		assert(mods30[i].stacks == 50, "expected capped 50 stacks on #" .. i)
		assert(units30[i].originReads <= 1, "origin read more than once in same tick: " .. tostring(units30[i].originReads))
	end
	modifier_jn_Q3_00_buff._ResetRegistry()
end

-- 3. jn_F4_11a event-driven notification tests
local function testF4Notification()
	local prevFind = FindUnitsInRadius
	local prevLabelAbility = common.labelAbility
	local ok, err = pcall(function()
		local applied = {}
		local dummyAb = {
			level = 1,
			IsNull = function() return false end,
			GetLevel = function(self) return self.level end,
			SetLevel = function(self, lv) self.level = lv end,
			ApplyDataDrivenModifier = function(_, _, _, modName)
				applied[#applied + 1] = modName
			end,
		}
		local function makeUnit(name, opts)
			opts = opts or {}
			local u = {
				name = name,
				x = opts.x or 0,
				y = opts.y or 0,
				alive = opts.alive ~= false,
				isEffigy = opts.isEffigy == true,
				abilities = opts.abilities or {},
			}
			function u:GetUnitName() return self.name end
			function u:GetTeamNumber() return 2 end
			function u:GetOrigin() return { x = self.x, y = self.y, z = 0 } end
			function u:IsAlive() return self.alive end
			function u:HasAbility(n) return n == "build_base" and self.isEffigy end
			function u:FindAbilityByName(n)
				if n == "ability_dummy" then return dummyAb end
				return self.abilities[n]
			end
			return u
		end

		local f4_11aAb = {
			level = 1,
			IsNull = function() return false end,
			GetLevel = function(self) return self.level end,
			GetSpecialValueFor = function(_, key)
				if key == "maxcount" then return 3 end
				if key == "radius" then return 500 end
				error("unexpected key: " .. tostring(key))
			end,
		}
		local f4_11aZero = {
			level = 1,
			IsNull = function() return false end,
			GetLevel = function() return 1 end,
			GetSpecialValueFor = function() return 0 end,
		}
		local f4_11aUnleveled = {
			level = 0,
			IsNull = function() return false end,
			GetLevel = function() return 0 end,
			GetSpecialValueFor = function() return 3 end,
		}
		local f4_11aTight = {
			level = 1,
			IsNull = function() return false end,
			GetLevel = function() return 1 end,
			GetSpecialValueFor = function(_, key) return key == "radius" and 200 or 3 end,
		}

		local f4_10 = makeUnit("npc_unit_F4_10_PZ")
		local f4_11_alive = makeUnit("npc_unit_F4_11_SC", { abilities = { jn_F4_11a = f4_11aAb } })
		local f4_11_effigy = makeUnit("npc_unit_F4_11_SC", { isEffigy = true, abilities = { jn_F4_11a = f4_11aAb } })
		local f4_11_dead = makeUnit("npc_unit_F4_11_SC", { alive = false, abilities = { jn_F4_11a = f4_11aAb } })
		local f4_11_zero = makeUnit("npc_unit_F4_11_SC", { abilities = { jn_F4_11a = f4_11aZero } })
		local f4_11_unleveled = makeUnit("npc_unit_F4_11_SC", { abilities = { jn_F4_11a = f4_11aUnleveled } })
		local f4_11_tight_far = makeUnit("npc_unit_F4_11_SC", { x = 350, abilities = { jn_F4_11a = f4_11aTight } })
		local e2_graft = makeUnit("npc_unit_E2_11_BS")

		local findCalls = 0
		FindUnitsInRadius = function(_, _, _, radius, _, _, flags)
			findCalls = findCalls + 1
			if radius == 500 then
				assert(flags == DOTA_UNIT_TARGET_FLAG_INVULNERABLE)
				return { f4_10, f4_11_alive, f4_11_effigy, f4_11_dead, f4_11_zero, f4_11_unleveled, f4_11_tight_far }
			end
			return {}
		end

		-- Casts 1..4 from F4_10 with NotifyF4_11a = "1"
		for _ = 1, 4 do
			assert(raceF.npc_unit_F4_1a_BZ_spawn({ caster = f4_10, UnitCount = 2, NotifyF4_11a = "1" }))
		end
		assert(f4_11_alive.jn_F4_11a_count == 3, "expected 3, got " .. tostring(f4_11_alive.jn_F4_11a_count))
		assert(f4_11_zero.jn_F4_11a_count == 3, "maxcount=0 fallback to 3 failed")
		assert(f4_11_effigy.jn_F4_11a_count == nil, "Troop Effigy must not trigger")
		assert(f4_11_dead.jn_F4_11a_count == nil, "dead F4_11 must not trigger")
		assert(f4_11_unleveled.jn_F4_11a_count == nil, "unleveled jn_F4_11a must not trigger")
		assert(f4_11_tight_far.jn_F4_11a_count == nil, "ally outside KV radius=200 must not trigger")
		-- 4 caster summons (x2 = 8) + 3 f4_11_alive + 3 f4_11_zero = 14
		assert(#applied == 14, "expected 14 applied modifiers, got " .. tostring(#applied))

		-- Death frees one slot so next F4_10 cast triggers again
		raceF.npc_unit_F4_10_PZ_death({ caster = f4_11_alive })
		assert(raceF.npc_unit_F4_1a_BZ_spawn({ caster = f4_10, UnitCount = 1, NotifyF4_11a = "1" }))
		assert(f4_11_alive.jn_F4_11a_count == 3 and #applied == 16)

		-- Even if caster's own labelAbility fails, F4_11a allies are still notified
		raceF.npc_unit_F4_10_PZ_death({ caster = f4_11_alive })
		common.labelAbility = function(u)
			if u == f4_10 then return nil end
			return dummyAb
		end
		assert(not raceF.npc_unit_F4_1a_BZ_spawn({ caster = f4_10, UnitCount = 1, NotifyF4_11a = "1" }))
		assert(f4_11_alive.jn_F4_11a_count == 3 and #applied == 17)
		common.labelAbility = prevLabelAbility

		-- Non-F4_10 caster (e.g., E2 inheriting F4_10) does not trigger F4_11a
		local beforeFind = findCalls
		assert(raceF.npc_unit_F4_1a_BZ_spawn({ caster = e2_graft, UnitCount = 1, NotifyF4_11a = "1" }))
		assert(findCalls == beforeFind + 1, "non-F4_10 caster must skip 500-radius F4_11a scan")
		assert(#applied == 18)

		-- Without NotifyF4_11a, no ally scan occurs
		beforeFind = findCalls
		assert(raceF.npc_unit_F4_1a_BZ_spawn({ caster = f4_10, UnitCount = 1 }))
		assert(findCalls == beforeFind + 1 and #applied == 19)
	end)
	FindUnitsInRadius = prevFind
	common.labelAbility = prevLabelAbility
	if not ok then error(err, 0) end
end

-- 4. Filtered portal aura & buff property tests
local function testPortalAura()
	assert(modifier_portal_aura:IsAura() == true and modifier_portal_aura:IsHidden() == true)
	assert(modifier_portal_aura:GetModifierAura() == "modifier_jidiguanghuang_buff")
	assert(modifier_portal_aura:GetAuraRadius() == 1000)
	assert(modifier_portal_aura:GetAuraSearchTeam() == DOTA_UNIT_TARGET_TEAM_FRIENDLY)
	assert(modifier_portal_aura:GetAuraSearchType() == DOTA_UNIT_TARGET_CREEP)
	assert(modifier_portal_aura:GetAuraSearchType() ~= DOTA_UNIT_TARGET_BASIC)
	assert(modifier_portal_aura:GetAuraSearchFlags() == DOTA_UNIT_TARGET_FLAG_NONE)

	isServer = false
	assert(modifier_jidiguanghuang_buff:IsHidden() == false)
	assert(modifier_jidiguanghuang_buff:IsPurgable() == false)
	assert(modifier_jidiguanghuang_buff:IsDebuff() == false)
	assert(modifier_jidiguanghuang_buff:RemoveOnDeath() == true)
	assert(modifier_jidiguanghuang_buff:GetTexture() == "skywrath_mage_ancient_seal")
	local decl = modifier_jidiguanghuang_buff:DeclareFunctions()
	assert(#decl == 2 and decl[1] == MODIFIER_PROPERTY_PHYSICAL_ARMOR_BONUS and decl[2] == MODIFIER_PROPERTY_PREATTACK_BONUS_DAMAGE)
	assert(modifier_jidiguanghuang_buff:GetModifierPhysicalArmorBonus() == 3)
	assert(modifier_jidiguanghuang_buff:GetModifierPreAttack_BonusDamage() == 3)
	isServer = true

	local function makeProbe(name, opts)
		opts = opts or {}
		local p = { calls = 0, isEffigy = opts.isEffigy == true }
		function p:IsNull() return opts.isNull == true end
		function p:GetUnitName()
			self.calls = self.calls + 1
			return name
		end
		function p:HasAbility(n) return n == "build_base" and self.isEffigy end
		return p
	end

	-- Reject nil & null safely
	assert(modifier_portal_aura:GetAuraEntityReject(nil) == true)
	local nullProbe = makeProbe("npc_unit_Q1_00_BZ", { isNull = true })
	assert(modifier_portal_aura:GetAuraEntityReject(nullProbe) == true and nullProbe.calls == 0)

	-- Reject all 8 npc_dummy_* entities and build_base Troop Effigies, caching result
	local dummies = {
		"npc_dummy_build_base", "npc_dummy_build_fake", "npc_dummy_portal", "npc_dummy_farmer",
		"npc_dummy_lib", "npc_dummy_pig", "npc_dummy_gushoubei", "npc_dummy_banner",
	}
	for _, nm in ipairs(dummies) do
		local probe = makeProbe(nm)
		for _ = 1, 5 do
			assert(modifier_portal_aura:GetAuraEntityReject(probe) == true, "should reject " .. nm)
		end
		assert(probe.calls == 1, "expected cached reject for " .. nm)
	end
	local effigy = makeProbe("npc_unit_Q1_00_BZ", { isEffigy = true })
	for _ = 1, 5 do
		assert(modifier_portal_aura:GetAuraEntityReject(effigy) == true)
	end
	assert(effigy.calls == 1)

	-- Accept combat creeps including wards/eggs, caching result
	for _, nm in ipairs({
		"npc_unit_Q1_00_BZ", "npc_unit_huweidui_left_BZ", "npc_hire_1_BS",
		"npc_general_1_LH", "npc_unit_F3_11_MW", "npc_unit_F3_11a_BB", "npc_unit_G2_1b_MC",
	}) do
		local probe = makeProbe(nm)
		for _ = 1, 5 do
			assert(modifier_portal_aura:GetAuraEntityReject(probe) == false, "should accept " .. nm)
		end
		assert(probe.calls == 1, "expected cached accept for " .. nm)
	end

	-- PortalAuraInit / PortalAuraDestroy wrappers
	local added, removed = 0, 0
	local portal = {
		AddNewModifier = function(self, c, ab, name)
			assert(c == self and ab == "ab" and name == "modifier_portal_aura")
			added = added + 1
		end,
		RemoveModifierByName = function(_, name)
			assert(name == "modifier_portal_aura")
			removed = removed + 1
		end,
	}
	common.PortalAuraInit({ caster = portal, ability = "ab" })
	common.PortalAuraDestroy({ caster = portal })
	common.PortalAuraInit({})
	common.PortalAuraDestroy({})
	assert(added == 1 and removed == 1)
end

testClientLinkParity()
testQ3Aura()
testF4Notification()
testPortalAura()
print("PASS aura refactor: client parity, golden Q3_00 differential, reload self-heal, event-driven F4_11a, and filtered portal aura")
