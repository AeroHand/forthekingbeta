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
local ability = {
	GetManaCost = function() return 1 end, GetGoldCost = function() return 125 end,
	GetLevel = function() return 1 end, GetAbilityName = function() return "Q1_00" end,
}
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

balance = balance - 125
build.conditions(keys)
build.CancelBuild(keys)
assert(balance == 575 and refunds == 3)
sale.SaleBuild({caster = unit})
restored()
sale.NiCeSuccess({caster = unit, target = unit})
restored()
assert(attempts == 4 and refunds == 3 and balance == 575)
print("PASS nil spawn: retry, refund once, late cancel, sale and commander recovery")
