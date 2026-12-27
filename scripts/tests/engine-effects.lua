-- 只模拟数据边界。真实 DataDriven 事件时序由 Workshop 多波交战验收。
package.path = "game/dota_addons/wangzhetest/scripts/vscripts/?.lua;" .. package.path
function IsValidEntity(u) return u and not u.gone end
local now = 70
GameRules = {GetGameTime = function() return now end}
local q = require("abilities/race_q")
local d = require("abilities/race_d")
local w = require("abilities/race_w")
local g = require("abilities/race_g")
local x = require("abilities/race_x")
local e = require("abilities/race_e")
local common = require("abilities/common")
local life = require("abilities/health_changes")()
local armaments = require("abilities/armaments")
local function oneShot(callback)
    local ready, hits = true, 0
    local u, a = {mana = 19}, {}
    function u:GetAbilityCount() return 1 end
    function u:GetAbilityByIndex(i) assert(i == 0) return a end
    function u:GetPlayerOwnerID() return 1 end
    function u:GetMana() return self.mana end
    function u:SetMana(value) self.mana = value end
    function u:GetHealthPercent() return 15 end
    function a:IsCooldownReady() return ready end
    function a:GetManaCost(level) assert(level == -1) return 20 end
    function a:StartCooldown(length) assert(length > 0 and length <= 1024) ready = false end
    function a:EndCooldown() ready = true end
    local keys = {caster = u, ability = a}
    function u:CastAbilityImmediately(skill, owner)
        assert(skill == a and owner == 1)
        hits = hits + 1
        callback(keys) -- 引发同帧的生命阈值回调
    end
    callback(keys)
    assert(hits == 0)
    u.mana = 20
    callback(keys)
    now = now + 1025
    ready = true
    callback(keys)
    assert(hits == 1, "engine cooldown overflow allowed repeated activation")
    armaments.item_armament_35({target = u, ability = {GetSpecialValueFor = function(_, k)
        assert(k == "mana") return 60
    end}})
    callback(keys)
    assert(hits == 2 and u.mana == 60, "refresh lost its effect")
    now = now + 99999
    ready = true
    callback(keys)
    assert(hits == 3)
    a.gone = true
    callback(keys)
end

for _, callback in ipairs({q.jn_Q2_10, q.jn_Q2_20a, q.jn_Q5_10, g.jn_G5_00, life.jn_Q1_21b, life.jn_D2_10b}) do
    oneShot(callback)
end

local record, victim = {}, {}
function GetAandDSystem(unit) if unit == victim and not unit.gone then return record end end
function record:AddAttacktypeResistance(kind, amount, key)
    assert(not self.key and kind == "magic")
    self.key, self.ratio = key, amount
end
function record:RemoveAttacktypeResistance(kind, key)
    assert(kind == "magic" and self.key == key)
    self.key = nil
end
for _, action in ipairs({w.jn_W2_10b, d.jn_D2_10b_buff, g.jn_G6_11b}) do
    local a = {GetSpecialValueFor = function(_, key) assert(key == "resistance") return 77 end}
    local keys = {caster = victim, target = victim, ability = a, Mode = 1}
    action(keys)
    assert(record.ratio == (action == d.jn_D2_10b_buff and 1 or 0.77))
    keys.Mode, keys.ability = 2, nil
    action(keys)
    assert(not record.key)
    victim.gone = true
    action(keys)
    victim.gone = false
end

local count = 0
ParticleManager = {}
function ParticleManager:CreateParticle() count = count + 1 return count end
function ParticleManager:SetParticleControlEnt() end
local parent = {GetOrigin = function() return 0 end}
local frost = {GetAbilityName = function() return "jn_D7_10" end}
local function freeze()
    local target = {}
    function target:FindModifierByNameAndCaster(name, owner)
        assert(name == "modifier_jn_D7_10_buff" and owner == parent)
        return {AddParticle = function(_, particle) self.effect = particle end}
    end
    function target:GetOrigin() return 0 end
    function target:EmitSound() self.playing = true end
    function target:StopSound() self.playing = false end
    d.jn_D7_00_particle({Mode = 1, ability = frost, caster = parent, target = target})
    return target
end
local a, b = freeze(), freeze()
assert(a.effect == 1 and b.effect == 2)
d.jn_D7_00_particle({Mode = 2, target = a})
assert(not a.playing and b.playing)
d.jn_D7_00_particle({Mode = 2})
common.AttackOrder({})
x.jn_X5_10c({})
e.jn_E2_11({})
w.jn_W5_10_channelfinish({})
local missile = require("abilities/race_r").jn_R6_11b
local rocket = {}
function rocket:GetSpecialValueFor(key)
    return ({wait_time=5, radius=220, other_damage=100, kill_health=300, damage=300})[key]
end
local gyro = {GetTeamNumber=function() return 2 end, GetOrigin=function() return 0 end,
    GetUnitName=function() return "npc_unit_R6_11_BZ" end}
function gyro:IsAlive() return not self.dead end
function gyro:ScriptLookupAttachment(name) return name == "attach_rocket1" and 9 or 0 end
function rocket:ApplyDataDrivenModifier(caster, target, name, opts)
    assert(caster == gyro and name == "modifier_jn_R6_11b_buff" and opts.duration == 5)
    target.mark = {AddParticle=function(_, particle) target.particle = particle end}
    target.slow = true
end
DOTA_UNIT_TARGET_BASIC, DOTA_UNIT_TARGET_HERO, FIND_ANY_ORDER = 2, 1, 0
function UnitFilter() return UF_SUCCESS end
function RandomInt() return 1 end
UnitManager = {GetAttackTypeFromName = function() return "B" end}
DamageManager = {CustomDamage = function(_, src, target, _, dmg) target.hp = target.hp - dmg end}
function EmitSoundOnLocationWithCaster() end
local function markTarget()
    local t = {hp = 800, GetOrigin=gyro.GetOrigin}
    function t:FindModifierByNameAndCaster() return self.mark end
    function t:HasModifier() return self.mark ~= nil end
    function t:RemoveModifierByName() self.slow = false end
    function t:IsAlive() return self.hp > 0 end
    function t:GetHealth() return self.hp end
    function t:RemoveModifierByNameAndCaster()
        self.mark = nil
        missile({Mode=2, target=self, caster=gyro, ability=rocket})
    end
    missile({Mode=1, target=t, attacker=gyro, ability=rocket})
    missile({Mode=1, target=t, attacker=gyro, ability=rocket})
    return t
end
local primary, secondary = markTarget(), markTarget()
function FindUnitsInRadius(_, _, _, _, _, _, _, order, canGrow)
    assert(order == FIND_ANY_ORDER and not canGrow)
    return {primary, secondary}
end
assert(primary.particle == 3 and secondary.particle == 4)
primary:RemoveModifierByNameAndCaster()
primary:RemoveModifierByNameAndCaster()
assert(primary.hp == 500 and secondary.hp == 700 and not primary.slow and secondary.slow)
missile({Mode=3, caster=gyro, ability=rocket})
assert(secondary.hp == 700 and not secondary.slow and not rocket.missiles)
-- ForceKill without an attacker can skip OnDeath, leaving an armed missile to expire.
local cancelled = markTarget()
gyro.dead = true
cancelled:RemoveModifierByNameAndCaster()
assert(cancelled.hp == 800 and not cancelled.slow and not next(rocket.missiles))
secondary.slow = true
missile({Mode=2, target=secondary})
missile({Mode=2})
assert(not secondary.slow)
print("PASS missile expiry, duplicate callbacks, caster death and ability removal")
local pulse = require("abilities/race_f").jn_F3_11_pulse
local patient = { team = 3, hp = 100, name = "unit" }
function patient:GetTeamNumber() return self.team end
function patient:GetUnitName() return self.name end
function patient:Heal(n, src) assert(src == gyro) self.hp = self.hp + n end
function DamageManager:SpellDamage(src, target, n) assert(src == gyro) target.hp = target.hp - n end
local tick = { caster = gyro, target = patient, Damage = 13, HealAmount = 10 }
pulse(tick)
assert(patient.hp == 87)
patient.team = 2
pulse(tick)
assert(patient.hp == 97)
patient.name = "npc_unit_F3_11a_BB"
pulse(tick)
patient.gone = true
pulse(tick)
pulse({})
assert(patient.hp == 97)
print("PASS F3 ward damage, ally healing and ward exclusion")
print("PASS six refreshable passives, three resistance lifecycles, independent frost effects and removed casters")

-- 让两档 W2 的真实 KV 回调共用同一单位和攻防记录，模拟缝合或吞噬。
require("abilities")
function class(t) return t end
require("systems/armor_resistance")
local file = assert(io.open("game/dota_addons/wangzhetest/scripts/npc/kv/abilities/race_w.kv", "rb"))
local data = file:read("*a")
file:close()
local function block(body, key)
    return assert(body:match('"' .. key .. '"%s*(%b{})'), key)
end
local carrier = {entindex = function() return 7 end}
local defense = AandDSystem:new()
defense:Init()
defense.Unit, AandDSystemTable[7] = carrier, defense
local function w2(tier, event, detached)
    local name = "jn_W2_" .. tier .. "b"
    local skill = block(data, name)
    local buff = block(skill, "modifier_" .. name .. "_buff")
    local keys = {caster = carrier}
    for key, value in block(block(buff, event), "RunScript"):gmatch('"(%w+)"%s*"([^"]+)"') do
        keys[key] = tonumber(value) or value
    end
    if event == "OnCreated" then
        keys.ability = {GetSpecialValueFor = function(_, key)
            assert(key == "resistance")
            return tonumber(block(skill, "AbilityValues"):match('"resistance"%s*"(%d+)"'))
        end}
    elseif detached then
        keys.ability = {gone = true}
    end
    _G[keys.Function](keys)
end
local function expectResistance(expected)
    local actual = defense:GetAttacktypeResistance("magic")
    assert(math.abs(actual - expected) < 1e-8, "W2 expected " .. expected .. ", got " .. actual)
end
for _, first in ipairs({"10", "20"}) do
    local second = first == "10" and "20" or "10"
    w2(first, "OnCreated")
    expectResistance(0.77)
    w2(second, "OnCreated")
    expectResistance(0.9471)
    w2(first, "OnDestroy", true)
    expectResistance(0.77)
    w2(first, "OnDestroy")
    expectResistance(0.77)
    w2(second, "OnDestroy")
    expectResistance(0)
end
print("PASS W2 independent resistance lifecycles through KV and attack profiles")
