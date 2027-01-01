-- 在仓库根目录运行 lua scripts/tests/spawn-health.lua，覆盖出生帧与延迟缝合两种生命值更新。
local scripts = "game/dota_addons/wangzhetest/scripts/"
package.path = scripts .. "vscripts/?.lua;" .. package.path
local common = require("abilities/common")
local stitch = require("abilities/race_e").jn_E2_11
require("systems/unit_abilities")
require("systems/unit_spawn")
AddLabel = common.AddLabel
DOTA_TEAM_GOODGUYS = 2
local hero = {}
PlayerS = {{Hero = hero}}
PlayerCalc = {GetPlayerPositionByID = function(_, pid) if pid == 0 then return 1 end end}
PlayerResource = {GetTeam = function() return 2 end}
function IsValidEntity(u) return u and not u.gone end
function DoUniqueString(name) return name end
function CreateAandDSystem(u) u._aandd = true UnitManager:AddDefaultAbility(u) end
function GetAandDSystem(u) return u and u._aandd end
local vec = {}
function Vector(x, y, z) return setmetatable({x = x, y = y, z = z}, vec) end
function vec.__add(a, b) return Vector(a.x + b.x, a.y + b.y, a.z + b.z) end

local unit = {}
local function creature(hp, birth)
    return setmetatable({base = hp, max = hp, hp = hp, birth = birth, skills = {}, min = 5, high = 10}, {__index = unit})
end
function unit:IsAlive() assert(not self.gone) return not self.dead end
function unit:GetBaseMaxHealth() assert(not self.gone) return self.base end
function unit:GetMaxHealth() return self.max end
function unit:GetHealth() return self.hp end
function unit:SetBaseMaxHealth(value)
    local old = self.base
    self.base = math.floor(value)
    if self.birth then
        self.max, self.hp = self.max + self.base - old, self.hp + self.base - old
    end
end
function unit:SetMaxHealth(value) self.max = value end
function unit:SetHealth(value) assert(value <= self.max) self.hp = value end
function unit:GetBaseDamageMin() return self.min end
function unit:GetBaseDamageMax() return self.high end
function unit:SetBaseDamageMin(value) self.min = value end
function unit:SetBaseDamageMax(value) self.high = value end
function unit:GetTeamNumber() return 2 end
function unit:GetPlayerOwnerID() return self.pid end
function unit:GetUnitName() return "npc_unit_F4_1a_BZ" end
function unit:GetAbsOrigin() return Vector(0, 0, 0) end
function unit:entindex() return 1 end
function unit:SetOwner(owner) self.owner = owner end
function unit:SetControllableByPlayer() end
function unit:AddNewModifier() end
function unit:SetContextThink() self.orders = (self.orders or 0) + 1 end
function unit:HasGroundMovementCapability() return not self.flying end
function unit:Kill() self.dead = true end
function unit:GetAbilityCount() return #self.skills end
function unit:GetAbilityByIndex(i) return self.skills[i + 1] end
function unit:FindAbilityByName(name) return self.skills[name] end
function unit:HasAbility(name) return self.skills[name] ~= nil end
function unit:HasModifier(name) return self.modifier == name end
function unit:AddAbility(name)
    assert(not self.skills[name], "duplicate registration " .. name)
    local a = {level = 0}
    function a:GetAbilityName() return name end
    function a:SetLevel(level) self.level = level end
    function a:GetLevel() return self.level end
    function a:ApplyDataDrivenModifier(_, target, modifier) target.modifier = modifier end
    self.skills[name] = a
    table.insert(self.skills, a)
    return a
end

local function checkSpawn()
    local file = assert(io.open(scripts .. "npc/kv/abilities/misc.kv", "rb"))
    local kv = file:read("*a"):gsub("//[^\r\n]*", "")
    file:close()
    local caster = creature(100)
    caster.pid = 0
    for tier = 0, 4 do
        local name = "npc_unit_F4_1a_BZ_spawn" .. (tier == 0 and "" or "_" .. tier)
        local body = assert(kv:match('"' .. name .. '"%s*(%b{})'))
        local event = assert(body:match('"OnSpawn"%s*(%b{})'))
        assert(tonumber(body:match('"Duration"%s*"(%d+)"')) == 20 + 3 * tier)
        assert(event:find('"npc_unit_F4_1a_BZ_death"', 1, true))
        local calls, script = 0
        for block in event:gmatch('"RunScript"%s*(%b{})') do calls, script = calls + 1, block end
        local action = assert(script:match('"Function"%s*"([^"]+)"'))
        local keys = {caster = caster, target = creature(375, true),
            TargetUnit = script:match('"TargetUnit"%s*"([^"]+)"'), ExtraHealth = script:match('"ExtraHealth"%s*"([^"]+)"')}
        -- 本构建中重复键会按次数执行最后一个同名动作。
        for _ = 1, calls do common[action](keys) end
        local u, expected = keys.target, 375 + tier * 30
        assert(u.base == expected and u.max == expected and u.hp == expected, name .. " HP " .. u.hp)
        assert(calls == 1 and action == "Spawn" and u.owner == hero and u.orders == 1)
        assert(common.HasLabel(u, "SummonUnit") and not u:HasAbility("buff_register") and not u:HasAbility("ability_dummy"))
        common.Spawn(keys)
        assert(u.hp == expected and u.orders == 1 and caster.hp == 100)
    end
    local refused = creature(375, true)
    common.Spawn({caster = creature(1), target = refused, ExtraHealth = 30})
    common.Spawn({caster = caster, target = {gone = true}, ExtraHealth = 30})
    common.AddHealth({caster = caster, target = {gone = true}, TargetUnit = "TARGET", ExtraHealth = 30})
    common.AddHealth({caster = caster, TargetUnit = "TARGET", ExtraHealth = 30})
    assert(refused.hp == 375 and not refused.orders and caster.hp == 100)
    common.Spawn({caster = caster, target = refused, ExtraHealth = 30})
    assert(refused.hp == 405 and refused.orders == 1, "failed registration blocked a later valid callback")
end

local group
function FindUnitsInRadius(_, _, _, radius) assert(radius == 300) return group end
local function checkStitch()
    for _, birth in ipairs({false, true}) do
        local caster, a, b, third = creature(1, birth), creature(420), creature(420), creature(420)
        a:AddAbility("jn_test")
        b:AddAbility("jn_test")
        group = {caster, {gone = true}, {dead = true, IsAlive = unit.IsAlive}, a, b, third}
        stitch({caster = caster, ability = {}})
        assert(caster.base == 673 and caster.max == 673 and caster.hp == 673,
            ("E2_11 base=%d max=%d hp=%d"):format(caster.base, caster.max, caster.hp))
        assert(a.dead and b.dead and not third.dead and caster.min == 13 and caster.high == 26)
        assert(caster:GetAbilityCount() == 1 and caster:HasAbility("jn_test"))
    end
    local caster, flying = creature(9), creature(420)
    caster.max, caster.hp, flying.flying = 30, 5, true
    group = {flying}
    stitch({caster = caster, ability = {}})
    assert(caster.hp == 5 and not flying.dead)
    local single, donor = creature(1), creature(424)
    group = {donor}
    stitch({caster = single, ability = {gone = true}})
    stitch({caster = {gone = true}, ability = {}})
    assert(not donor.dead and single.hp == 1)
    stitch({caster = single, ability = {}})
    assert(donor.dead and single.base == 340 and single.max == 340 and single.hp == 340)
    group = {creature(421), creature(421)}
    stitch({caster = caster, ability = {}})
    assert(caster.base == 681 and caster.max == 702 and caster.hp == 677, "round separately and retain missing health")
end

local spawned, spawnError = pcall(checkSpawn)
local stitched, stitchError = pcall(checkStitch)
assert(spawned and stitched, (spawnError or "") .. "\n" .. (stitchError or ""))
print("PASS F4: five KV tiers, summon registration, duplicate callbacks and rejected summons")
print("PASS E2: spawn-frame and delayed health, two-target cap, per-target rounding and skill transfer")
