-- Lua 5.3+. Run from the repository root. Simulate a failed native spawn, including Stop re-entry.
local root = "game/dota_addons/wangzhetest/scripts/vscripts/"
package.path = root .. "?.lua;" .. package.path
local player = { Hero = {}, CurFood = 3, FullFood = 8, Score = 400, NewBuild = {}, hex_Q3 = true }
local balance, refunds, attempts = 575, 0, 0
PlayerS = { player }
PlayerCalc = { GetPlayerPositionByID = function(_, pid) assert(pid == 0) return 1 end }
PlayerResource = {
	GetPlayer = function() return {} end, GetTeam = function() return 2 end,
	GetGold = function() return balance end,
	GetUnreliableGold = function() return balance end,
	SetGold = function(_, pid, gold, reliable)
		assert(pid == 0 and not reliable)
		balance, refunds = gold, refunds + 1
	end,
}
GameRules = { LeftScore = 400, RightScore = 0 }
UnitManager = {}
AbilityManager = { AddAndSet = function(_, unit, name) assert(name == "build_base") unit.base = true end }
function IsValidEntity(e) return e ~= nil end
function Vector(x, y, z) return {x = x, y = y, z = z} end
function CreateUnitByName()
	attempts = attempts + 1
	return nil
end
local build = require("building/construction")
local sale = require("building/sale")
require("systems/unit_spawn")
require("systems/build_swap")

local point = Vector(80, 16, 120)
local function buildAbility(name, cost, food)
	return {
		GetManaCost = function() return food end, GetGoldCost = function() return cost end,
		GetLevel = function() return 1 end, GetAbilityName = function() return name end,
	}
end
local ability = buildAbility("Q1_00", 125, 1)
local unit = {
	base = true, point = point,
	GetPlayerOwnerID = function() return 0 end, GetTeamNumber = function() return 2 end,
	GetUnitName = function() return "npc_unit_Q3_2z" end,
	GetAbsOrigin = function(self) return self.point end,
	SetAbsOrigin = function(self, p) self.point = p end,
	GetForwardVector = function() return Vector(1, 0, 0) end,
	GetOwner = function() return player.Hero end, GetContext = function() return 400 end,
	HasAbility = function(self) return self.base end,
	RemoveAbility = function(self) self.base = false end,
	AddNoDraw = function(self) self.hidden = true end, RemoveNoDraw = function(self) self.hidden = false end,
	Stop = function(self) build.CancelBuild({caster = self, ability = ability}) end,
}
local keys = { caster = unit, ability = ability, UnitName = "npc_unit_Q1_00_BZ" }
local nextBuild = { caster = unit, ability = buildAbility("G1_00", 325, 2), UnitName = "npc_unit_G1_00_BZ" }
local function restored()
	assert(not unit._selling and not unit._swapping and unit.point == point and unit.base and not unit.hidden)
	assert(player.Score == 400 and player.CurFood == 3 and #player.NewBuild == 0 and player.hex_Q3)
	assert(GameRules.LeftScore == 400 and GameRules.RightScore == 0)
end

for i = 1, 2 do
	balance = balance - 125
	build.conditions(keys)
	assert(player.CurFood == 4)
	assert(BuildSwap_Replace(keys) == nil)
	restored()
	build.CancelBuild(keys)
	BuildSwap_Replace(keys)
	assert(balance == 575 and refunds == i and attempts == i, "late interrupt or duplicate replacement")
end

-- Q1 的失败已退款。迟到的取消和完成都不能动用 G1 的预占。
balance = balance - 325
build.conditions(nextBuild)
build.CancelBuild(keys)
assert(balance == 250 and player.CurFood == 5 and refunds == 2, "late Q1 cancel changed G1 resources")
BuildSwap_Replace(keys)
assert(attempts == 2 and unit._reservedBuild == nextBuild.ability, "late Q1 success attempted to replace G1")
build.CancelBuild(nextBuild)
build.CancelBuild(nextBuild)
build.CancelBuild(keys)
BuildSwap_Replace(nextBuild)
restored()
assert(balance == 575 and refunds == 3 and attempts == 2, "settled reservation was reused")
sale.SaleBuild({caster = unit})
restored()
local locks = {}
function unit:RemoveModifierByNameAndCaster(name, caster)
	assert(name == "modifier_nice_buff" and locks[caster])
	locks[caster] = nil
end
local function reclaim(caster)
	local skill = {}
	function skill:GetChannelTime() return 3 end
	function skill:ApplyDataDrivenModifier(owner, target, name, options)
		assert(owner == caster and target == unit and name == "modifier_nice_buff")
		assert(not locks[caster] and options.duration == self:GetChannelTime())
		locks[caster] = true
	end
	function caster:GetPlayerOwnerID() return 0 end
	function caster:FindAbilityByName(name) if name == "legion_nice" then return skill end end
	local cast = {caster = caster, target = unit, ability = skill}
	sale.NiCeStart(cast)
	return {caster = caster, ability = skill}
end
function unit:IsAlive() return true end
function unit:HasItemInInventory(name) return self.sellable and name == "item_Sale_Build" end
unit.sellable = true
local cast = reclaim(player.Hero)
unit.sellable = false
sale.NiCeSuccess(cast)
unit.sellable = true
cast = reclaim(player.Hero)
unit._swapping = true
sale.NiCeSuccess(cast)
unit._swapping = nil
cast = reclaim(player.Hero)
local originalOwner = unit.GetPlayerOwnerID
function unit:GetPlayerOwnerID() return 1 end
sale.NiCeSuccess(cast)
unit.GetPlayerOwnerID = originalOwner
cast = reclaim(player.Hero)
player.Lib = {}
local second = reclaim(player.Lib)
sale.NiCeCancel({caster = player.Hero, ability = second.ability})
assert(locks[player.Hero] and locks[player.Lib])
sale.NiCeCancel(cast)
assert(not locks[player.Hero] and locks[player.Lib])
sale.NiCeCancel(second)
assert(not next(locks))
sale.NiCeSuccess(cast)
assert(attempts == 3 and refunds == 3, "reclaim accepted stale or cancelled target")
cast = reclaim(player.Hero)
sale.NiCeSuccess(cast)
sale.NiCeSuccess(cast)
restored()
assert(attempts == 4 and refunds == 3 and balance == 575)
sale.NiCeSuccess(reclaim(player.Lib))
assert(not next(locks))
restored()
assert(attempts == 5 and refunds == 3 and balance == 575, "library reclaim was blocked")

-- 兼容重载前已开始、没有记录预占技能的建造。
unit._reservedBuild, unit._buildRolledBack = nil, nil
balance, player.CurFood = balance - 125, player.CurFood + 1
build.CancelBuild(keys)
restored()
assert(balance == 575 and refunds == 4, "legacy cancellation rejected")
unit._reservedBuild, unit._buildRolledBack = nil, nil
BuildSwap_Replace(keys)
restored()
assert(attempts == 6 and refunds == 4, "legacy replacement rejected or refunded an untracked cast")

-- R8 升级同时触发人口和固守限制。即使两个 Stop 都同步中断，也只退一次。
local tower = { caster = unit, ability = buildAbility("R8_10", 400, 2) }
local errors, stops = {}, 0
HudFeedback = { ShowMessage = function(_, _, message) errors[#errors + 1] = message end }
function unit:Stop()
	stops = stops + 1
	build.CancelBuild(tower)
end
balance, player.FullFood, player.Abhere = balance - 400, 4, true
build.conditions(tower)
restored()
assert(stops == 2 and errors[1] == "#NoEnoughFood" and errors[2] == "#NoTowerAfterGushou")
assert(balance == 575 and refunds == 5, "two simultaneous restrictions refunded the same cast twice")

-- Successful replacement strips AandD and disables idle acquire without touching vision.
do
	local DOTA_UNIT_CAP_MOVE_NONE, DOTA_UNIT_CAP_NO_ATTACK, DOTA_TEAM_BADGUYS = 0, 0, 3
	_G.DOTA_UNIT_CAP_MOVE_NONE, _G.DOTA_UNIT_CAP_NO_ATTACK, _G.DOTA_TEAM_BADGUYS =
		DOTA_UNIT_CAP_MOVE_NONE, DOTA_UNIT_CAP_NO_ATTACK, DOTA_TEAM_BADGUYS
	local calls = {}
	local statue = {
		hasAandD = true, hasMod = true, contexts = {}, items = {},
		SetOwner = function() end,
		SetControllableByPlayer = function() end,
		SetContextNum = function(self, k, v) self.contexts[k] = v end,
		HasItemInInventory = function(self, name) return self.items[name] end,
		GetUnitName = function() return "npc_unit_Q1_00_BZ" end,
		AddAbility = function() end,
		HasAbility = function(self, name) return name == "AandD" and self.hasAandD end,
		RemoveAbility = function(self, name)
			calls.removedAbility = name
			if name == "AandD" then self.hasAandD = false end
		end,
		RemoveModifierByName = function(self, name)
			calls.removedModifier = name
			if name == "modifier_common_dont_touch_me" then self.hasMod = false end
		end,
		SetMoveCapability = function(_, v) calls.moveCap = v end,
		SetAttackCapability = function(_, v) calls.attackCap = v end,
		SetIdleAcquire = function(_, v) calls.idleAcquire = v end,
		SetAcquisitionRange = function(_, v) calls.acquisitionRange = v end,
		SetDayTimeVisionRange = function() error("must not modify day vision") end,
		SetNightTimeVisionRange = function() error("must not modify night vision") end,
		SetBaseVisionRange = function() error("must not modify base vision") end,
		SetBaseManaRegen = function() end,
		SetBaseHealthRegen = function() end,
		GetModelScale = function() return 1 end,
		SetModelScale = function() end,
		GetAbsOrigin = function() return point end,
		SetOrigin = function() end,
		SetForwardVector = function() end,
		SetContextThink = function() end,
	}
	building_tech = { ApplyTechSkills = function() end }
	function ResolveNPCPositions() end
	function GetGroundPosition() return Vector(0, 0, 0) end
	function EmitSoundOnClient() end
	function DoUniqueString(s) return s end
	function GameRules:GetGameModeEntity() return { SetContextThink = function() end } end
	local prevCreate = CreateUnitByName
	function CreateUnitByName() return statue end
	unit._reservedBuild, unit._buildRolledBack, unit._selling, unit._swapping = nil, nil, nil, nil
	player.Abhere = false
	local created = BuildSwap_Replace({ caster = unit, ability = ability, UnitName = "npc_unit_Q1_00_BZ" })
	CreateUnitByName = prevCreate
	assert(created == statue)
	assert(calls.moveCap == DOTA_UNIT_CAP_MOVE_NONE and calls.attackCap == DOTA_UNIT_CAP_NO_ATTACK)
	assert(calls.idleAcquire == false and calls.acquisitionRange == 0)
	assert(calls.removedAbility == "AandD" and not statue.hasAandD)
	assert(calls.removedModifier == "modifier_common_dont_touch_me" and not statue.hasMod)
end

print("PASS nil spawn: retry, refund once, stale callbacks, legacy casts, sale, commander recovery and statue combat strip")
