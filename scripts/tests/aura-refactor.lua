-- Lua 5.3+. Run from repository root: lua scripts/tests/aura-refactor.lua
-- Verifies Phase 1 O(N) Q3_00 Lua aura, event-driven F4_11a notification, and filtered portal aura.
package.path = "game/dota_addons/wangzhetest/scripts/vscripts/?.lua;" .. package.path

function class(t)
	return t or {}
end
function IsServer()
	return true
end
function IsValidEntity(u)
	return u ~= nil and not u.removed
end
function LinkLuaModifier() end

DOTA_TEAM_GOODGUYS = 2
DOTA_TEAM_BADGUYS = 3
DOTA_UNIT_TARGET_TEAM_FRIENDLY = 1
DOTA_UNIT_TARGET_HERO = 1
DOTA_UNIT_TARGET_BASIC = 18
DOTA_UNIT_TARGET_CREEP = 18
DOTA_UNIT_TARGET_FLAG_NONE = 0
FIND_ANY_ORDER = 0
LUA_MODIFIER_MOTION_NONE = 0

local now = 10.0
GameRules = { GetGameTime = function() return now end }

require("abilities/lua/jn_q3_00")
require("modifiers/modifier_jn_q3_00")
require("modifiers/modifier_portal_aura")
local raceF = require("abilities/race_f")
local common = require("abilities/common")

-- 1. jn_Q3_00 intrinsic modifier tests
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
			isBase = opts.isBase == true,
			originReads = 0,
		}
		function u:GetUnitName() return self.name end
		function u:GetTeamNumber() return self.team end
		function u:IsAlive() return self.alive end
		function u:HasAbility(abName) return abName == "build_base" and self.isBase end
		function u:GetAbsOrigin()
			self.originReads = self.originReads + 1
			return { x = self.x, y = self.y, z = 0 }
		end
		local ab = {
			IsNull = function() return false end,
			GetSpecialValueFor = function(_, key)
				return ({ attackspeed1 = 5, attackspeed2 = 10, maxattackspeed = 50, radius = 1000 })[key]
			end,
		}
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

	-- Lone Q3_00 -> 0 stacks, hidden; lone Q3_10 -> 5 visible; lone Q3_20 -> 10 visible
	local _, m00 = makeQ3Unit("npc_unit_Q3_00_BZ", 2, 0, 0)
	m00:OnCreated()
	assert(m00.stacks == 0 and m00:IsHidden() == true and m00.interval == 0.5)
	assert(m00:GetTexture() == "custom/jn_Q3_00")

	local _, m10 = makeQ3Unit("npc_unit_Q3_10_BZ", 2, 0, 0)
	m10:OnCreated()
	assert(m10.stacks == 5 and m10:IsHidden() == false and m10:GetModifierAttackSpeedBonus_Constant() == 5)
	m10:OnDestroy()

	local _, m20 = makeQ3Unit("npc_unit_Q3_20_BZ", 2, 0, 0)
	m20:OnCreated()
	assert(m20.stacks == 10 and m20:IsHidden() == false and m20:GetModifierAttackSpeedBonus_Constant() == 10)
	m00:OnDestroy()
	m20:OnDestroy()

	-- Mixed cluster differential check: 2x in-range Q3_10 + 1x out-of-range Q3_10 (1001)
	-- + 2x in-range Q3_20 + enemy Q3_20 + statue Q3_20 (build_base) -> exact 30 stacks
	modifier_jn_Q3_00_buff._ResetRegistry()
	now = 20.0
	local _, q0 = makeQ3Unit("npc_unit_Q3_00_BZ", 2, 0, 0)
	local _, q1a = makeQ3Unit("npc_unit_Q3_10_BZ", 2, 100, 0)
	local _, q1b = makeQ3Unit("npc_unit_Q3_10_BZ", 2, 1000, 0) -- exactly on radius boundary (included)
	local _, q1far = makeQ3Unit("npc_unit_Q3_10_BZ", 2, 2001, 0) -- outside radius of all other units
	local u2a, q2a = makeQ3Unit("npc_unit_Q3_20_BZ", 2, -200, 0)
	local _, q2b = makeQ3Unit("npc_unit_Q3_20_BZ", 2, 0, 300)
	local _, enemy = makeQ3Unit("npc_unit_Q3_20_BZ", 3, 0, 0)
	local _, statue = makeQ3Unit("npc_unit_Q3_20_BZ", 2, 0, 0, { isBase = true })
	local _, graft = makeQ3Unit("npc_unit_E2_11_BS", 2, 0, 0)
	local all = { q0, q1a, q1b, q1far, q2a, q2b, enemy, statue, graft }
	for _, m in ipairs(all) do m:OnCreated() end
	now = 20.5
	tickAll(all)
	assert(q0.stacks == 30, "expected 30 on q0, got " .. tostring(q0.stacks))
	assert(graft.stacks == 30, "inherited E2 should receive 30, got " .. tostring(graft.stacks))
	assert(enemy.stacks == 10, "enemy Q3_20 must only count itself, got " .. tostring(enemy.stacks))
	assert(q1far.stacks == 5, "out-of-range Q3_10 must only count itself, got " .. tostring(q1far.stacks))

	-- Death & OnDestroy cleanup drops stacks back to 0
	u2a.alive = false
	q2b:OnDestroy()
	q1a:OnDestroy()
	q1b:OnDestroy()
	now = 21.0
	tickAll({ q0, graft })
	assert(q0.stacks == 0 and q0:IsHidden() == true, "expected q0 reset to 0, got " .. tostring(q0.stacks))
	assert(graft.stacks == 0 and graft:IsHidden() == true, "expected graft reset to 0")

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

-- 2. jn_F4_11a event-driven notification tests
local function testF4Notification()
	local prevFind = FindUnitsInRadius
	local prevGetAandD = GetAandDSystem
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
				alive = opts.alive ~= false,
				isBase = opts.isBase == true,
				abilities = opts.abilities or {},
			}
			function u:GetUnitName() return self.name end
			function u:GetTeamNumber() return 2 end
			function u:GetOrigin() return { x = 0, y = 0, z = 0 } end
			function u:IsAlive() return self.alive end
			function u:HasAbility(n) return n == "build_base" and self.isBase end
			function u:FindAbilityByName(n)
				if n == "ability_dummy" then return dummyAb end
				return self.abilities[n]
			end
			return u
		end

		local f4_11aAb = {
			IsNull = function() return false end,
			GetSpecialValueFor = function(_, key) assert(key == "maxcount"); return 3 end,
		}
		local f4_10 = makeUnit("npc_unit_F4_10_PZ")
		local f4_11_alive = makeUnit("npc_unit_F4_11_SC", { abilities = { jn_F4_11a = f4_11aAb } })
		local f4_11_statue = makeUnit("npc_unit_F4_11_SC", { isBase = true, abilities = { jn_F4_11a = f4_11aAb } })
		local f4_11_dead = makeUnit("npc_unit_F4_11_SC", { alive = false, abilities = { jn_F4_11a = f4_11aAb } })
		local e2_graft = makeUnit("npc_unit_E2_11_BS")

		local findCalls = 0
		FindUnitsInRadius = function(_, _, _, radius)
			findCalls = findCalls + 1
			if radius == 500 then
				return { f4_10, f4_11_alive, f4_11_statue, f4_11_dead }
			end
			return {}
		end

		-- Casts 1..4 from F4_10 with NotifyF4_11a = "1": only alive non-statue F4_11 reacts, capped at 3
		for i = 1, 4 do
			assert(raceF.npc_unit_F4_1a_BZ_spawn({ caster = f4_10, UnitCount = 2, NotifyF4_11a = "1" }))
		end
		assert(f4_11_alive.jn_F4_11a_count == 3, "expected 3, got " .. tostring(f4_11_alive.jn_F4_11a_count))
		assert(f4_11_statue.jn_F4_11a_count == nil, "statue must not trigger")
		assert(f4_11_dead.jn_F4_11a_count == nil, "dead F4_11 must not trigger")
		-- 4 caster summons (x2 each = 8) + 3 ally F4_11 summons (x1 each = 3) = 11 total
		assert(#applied == 11, "expected 11 applied modifiers, got " .. tostring(#applied))

		-- Death frees one slot so next F4_10 cast triggers again
		raceF.npc_unit_F4_10_PZ_death({ caster = f4_11_alive })
		assert(raceF.npc_unit_F4_1a_BZ_spawn({ caster = f4_10, UnitCount = 1, NotifyF4_11a = "1" }))
		assert(f4_11_alive.jn_F4_11a_count == 3 and #applied == 13)

		-- Non-F4_10 caster (e.g., E2 inheriting F4_10) does not trigger F4_11a
		local beforeFind = findCalls
		assert(raceF.npc_unit_F4_1a_BZ_spawn({ caster = e2_graft, UnitCount = 1, NotifyF4_11a = "1" }))
		assert(findCalls == beforeFind + 1, "non-F4_10 caster must skip 500-radius F4_11a scan")
		assert(f4_11_alive.jn_F4_11a_count == 3 and #applied == 14)

		-- Without NotifyF4_11a, no ally scan occurs
		beforeFind = findCalls
		assert(raceF.npc_unit_F4_1a_BZ_spawn({ caster = f4_10, UnitCount = 1 }))
		assert(findCalls == beforeFind + 1 and #applied == 15)
	end)
	FindUnitsInRadius = prevFind
	GetAandDSystem = prevGetAandD
	if not ok then error(err, 0) end
end

-- 3. Filtered portal aura & buff property tests
local function testPortalAura()
	assert(modifier_portal_aura:IsAura() == true and modifier_portal_aura:IsHidden() == true)
	assert(modifier_portal_aura:GetModifierAura() == "modifier_jidiguanghuang_buff")
	assert(modifier_portal_aura:GetAuraRadius() == 1000)
	assert(modifier_portal_aura:GetAuraSearchTeam() == DOTA_UNIT_TARGET_TEAM_FRIENDLY)
	assert(modifier_portal_aura:GetAuraSearchType() == DOTA_UNIT_TARGET_CREEP)
	assert(modifier_portal_aura:GetAuraSearchFlags() == DOTA_UNIT_TARGET_FLAG_NONE)

	assert(modifier_jidiguanghuang_buff:IsHidden() == false)
	assert(modifier_jidiguanghuang_buff:GetTexture() == "skywrath_mage_ancient_seal")
	assert(modifier_jidiguanghuang_buff:GetModifierPhysicalArmorBonus() == 3)
	assert(modifier_jidiguanghuang_buff:GetModifierPreAttack_BonusDamage() == 3)

	local function makeProbe(name, opts)
		opts = opts or {}
		local p = { calls = 0, isBase = opts.isBase == true }
		function p:IsNull() return opts.isNull == true end
		function p:GetUnitName()
			self.calls = self.calls + 1
			return name
		end
		function p:HasAbility(n) return n == "build_base" and self.isBase end
		return p
	end

	-- Reject nil & null safely
	assert(modifier_portal_aura:GetAuraEntityReject(nil) == true)
	local nullProbe = makeProbe("npc_unit_Q1_00_BZ", { isNull = true })
	assert(modifier_portal_aura:GetAuraEntityReject(nullProbe) == true and nullProbe.calls == 0)

	-- Reject all 8 npc_dummy_* entities and build_base statues, caching result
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
	local statue = makeProbe("npc_unit_Q1_00_BZ", { isBase = true })
	for _ = 1, 5 do
		assert(modifier_portal_aura:GetAuraEntityReject(statue) == true)
	end
	assert(statue.calls == 1)

	-- Accept combat creeps, caching result
	for _, nm in ipairs({ "npc_unit_Q1_00_BZ", "npc_unit_huweidui_left_BZ", "npc_hire_1_BS", "npc_general_1_LH", "npc_unit_F3_11_MW" }) do
		local probe = makeProbe(nm)
		for _ = 1, 5 do
			assert(modifier_portal_aura:GetAuraEntityReject(probe) == false, "should accept " .. nm)
		end
		assert(probe.calls == 1, "expected cached accept for " .. nm)
	end

	-- PortalAuraInit / PortalAuraDestroy wrappers
	local added, removed = 0, 0
	local portal = {
		AddNewModifier = function(_, c, ab, name)
			assert(c == _ and ab == "ab" and name == "modifier_portal_aura")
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

testQ3Aura()
testF4Notification()
testPortalAura()
print("PASS aura refactor: O(N) Q3_00, event-driven F4_11a, and filtered portal aura")
