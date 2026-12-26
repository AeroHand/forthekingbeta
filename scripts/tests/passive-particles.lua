-- 继承技能不能要求 E2 拥有原施法者的模型挂点。粒子归被动所有，读数粒子一次性释放。
package.path = "game/dota_addons/wangzhetest/scripts/vscripts/?.lua;" .. package.path
local e, g, r = require("abilities/race_e"), require("abilities/race_g"), require("abilities/race_r")
local fx = require("abilities/passive_particles")
local count, particles, released = 0, {}, 0
PATTACH_POINT_FOLLOW, PATTACH_ABSORIGIN_FOLLOW, PATTACH_POINT, PATTACH_ABSORIGIN = 1, 2, 3, 4
function IsValidEntity(obj) return obj and not obj.gone end
function Vector(x, y, z) return {x, y, z} end
ParticleManager = {}
function ParticleManager:CreateParticle(path, mode, unit)
    count = count + 1
    particles[count] = {path = path, mode = mode, unit = unit, points = {}, modes = {}, controls = {}}
    return count
end
function ParticleManager:SetParticleControlEnt(id, key, unit, mode, name)
    if mode == PATTACH_POINT_FOLLOW or mode == PATTACH_POINT then
        assert(unit:ScriptLookupAttachment(name) > 0, name)
    end
    particles[id].points[key] = name or ""
    particles[id].modes[key] = mode
end
function ParticleManager:SetParticleControl(id, key, value)
    particles[id].controls[key] = value
end
function ParticleManager:ReleaseParticleIndex(id)
    assert(not particles[id].owner and not particles[id].released)
    particles[id].released = true
    released = released + 1
end
local function passive(name, native, key, fn)
    local u, a, owner = {}, {}, {}
    function a:GetAbilityName() return name end
    function a:GetSpecialValueFor(field) return ({attackedcount = 5, maxcount = 6})[field] end
    function u:ScriptLookupAttachment(point) return (native or point == "attach_hitloc") and 1 or 0 end
    function u:FindModifierByNameAndCaster(mod, target)
        assert(target == u and mod == "modifier_" .. name)
        return self.owner
    end
    function u:HasModifier() return true end
    function u:SetModifierStackCount(_, unit, stacks) assert(unit == self) self.stacks = stacks end
    function u:GetOrigin() return 0 end
    function u:StartGesture() assert(native) self.gesture = true end
    function owner:GetAbility() return a end
    function owner:AddParticle(id)
        assert(not particles[id].owner)
        particles[id].owner = self
    end
    u.owner = owner
    local keys = {caster = u, target = u, ability = a, Mode = 1, Red = 0, Green = 191, Blue = 255}
    fn(keys)
    local created = count
    fn(keys)
    assert(count == created)
    if native then assert(owner[key]) end
    return u, owner, keys
end

local u1, armor = passive("jn_E4_10", true, "wzArmorFX", e.jn_E4_10)
local face, wings = passive("jn_G3_11", true, "wzWingFX", g.particle_G3)
local gyro, rotor = passive("jn_R6_00", true, "wzGyroFX", r.particle_R6)
assert(count == 4 and gyro.gesture)
assert(particles[armor.wzArmorFX].points[0] == "attach_armor" and particles[armor.wzArmorFX].points[4] == "attach_chimmney")
assert(particles[wings.wzFaceFX].points[0] == "attach_eye_l" and particles[wings.wzWingFX].points[8] == "attach_wing_r3")
assert(particles[rotor.wzGyroFX].points[3] == "attach_exhaust")
local graft, buff, keys = passive("jn_E4_10", false, nil, e.jn_E4_10)
passive("jn_G3_00a", false, nil, g.particle_G3)
passive("jn_R6_11a", false, nil, r.particle_R6)
assert(count == 5)
for _, particle in pairs(particles) do assert(particle.owner) end
local plate = particles[buff.wzArmorFX]
assert(plate.points[0] == "attach_hitloc" and plate.points[4] == "attach_hitloc")
keys.Mode = 2
for i = 1, 35 do
    e.jn_E4_10(keys)
    assert((graft.stacks or 0) == math.min(6, math.floor(i / 5)))
end
assert(plate.controls[2][1] == 4)
-- Dota 移除技能后，旧修饰器仍可能收到攻击事件。不能计入下一次叠层。
e.jn_E4_10({caster = graft, Mode = 2})
e.jn_E4_10({caster = graft, ability = {gone = true}, Mode = 2})
assert(graft.jn_E4_10_attackedcount == 0)
g.jn_G3_11({attacker = face, unit = graft})
r.jn_R6_00({caster = gyro, Mode = 1})
r.jn_R6_00({caster = gyro, Mode = 2})
r.jn_R6_00({caster = gyro, Mode = 3})
graft.owner = {GetAbility = function() return {} end}
assert(not fx.owner(graft, keys.ability))
fx.bind(buff.wzArmorFX, 6, graft, "attach_rocket2", false)
assert(plate.points[6] == "attach_hitloc")
function graft:ScriptLookupAttachment() return 0 end
fx.bind(buff.wzArmorFX, 6, graft, "attach_rocket1", false)
assert(plate.points[6] == "")
require("core/popup_numbers")
for i = 1, 100 do PopupGoldGain(u1, i) end
assert(released == 100 and count == 105)

-- 两级军备 32 共用一个修饰器，装备者与获得效果的兵是两个实体。
local armament = require("abilities/armaments").item_armament_32
local hero, item = {}, {}
for _, native in ipairs({true, false}) do
    local target, mark = {}, {}
    function target:FindModifierByNameAndCaster(name, caster)
        assert(name == "modifier_armament_32_buff" and caster == hero)
        return mark
    end
    function target:ScriptLookupAttachment(point)
        assert(point == "attach_attack1")
        return native and 2 or 0
    end
    function target:GetOrigin() return 0 end
    function mark:GetAbility() return item end
    function mark:AddParticle(id) particles[id].owner = self end
    local before = count
    armament({caster = hero, target = target, ability = {}})
    assert(count == before, "stale item")
    local args = {caster = hero, target = target, ability = item}
    armament(args)
    armament(args)
    assert(count == before + 1)
    local effect = particles[count]
    assert(effect.owner == mark and effect.unit == target and effect.mode == PATTACH_ABSORIGIN_FOLLOW)
    assert(effect.path == "particles/units/heroes/hero_chaos_knight/chaos_knight_reality_rift_buff.vpcf")
    assert(effect.points[0] == (native and "attach_attack1" or nil))
end

-- 暗影之舞有常规烟雾和带控制点的第二层。二者都跟随一秒增益，不能跟随永久被动。
local dance = require("abilities/race_q").jn_Q5_10_particle
local path = "particles/units/heroes/hero_slark/slark_shadow_dance.vpcf"
local kv = assert(io.open("game/dota_addons/wangzhetest/scripts/npc/kv/abilities/race_q.kv"))
local buffKV = assert(kv:read("*a"):match('"modifier_jn_Q5_10_buff"%s*%{(.-)"Properties"'))
kv:close()
assert(buffKV:find(path, 1, true) and buffKV:match('"EffectAttachType"%s*"follow_origin"'))
assert(buffKV:match('"OnCreated"%s*%{%s*"RunScript"%s*%{.-"Function"%s*"jn_Q5_10_particle"'))
assert(not buffKV:find('"AttachEffect"', 1, true))
for _, points in ipairs({
    {attach_hitloc = 5, attach_eyeL = 3, attach_eyeR = 4},
    {attach_hitloc = 9},
    {attach_hitloc = 1, attach_eyeL = 2},
    {attach_hitloc = 1, attach_eyeR = 2},
    {},
}) do
    local unit, skill, mark = {}, {}, {}
    function unit:FindModifierByNameAndCaster(name, caster)
        assert(name == "modifier_jn_Q5_10_buff" and caster == self)
        return self.active
    end
    function unit:ScriptLookupAttachment(name) return points[name] or 0 end
    function unit:GetOrigin() return 0 end
    function mark:GetAbility() return skill end
    function mark:AddParticle(id) particles[id].owner = self end
    local before = count
    local args = {caster = unit, target = unit, ability = skill}
    dance(args)
    unit.active = mark
    dance({caster = unit, target = unit, ability = {}})
    assert(count == before, "missing or stale modifier")
    dance(args)
    dance(args)
    assert(count == before + 1)
    local effect = particles[count]
    assert(effect.owner == mark and effect.unit == unit and effect.mode == PATTACH_ABSORIGIN_FOLLOW)
    assert(effect.path == path)
    for i, name in ipairs({"attach_hitloc", "attach_hitloc", "attach_hitloc", "attach_eyeL", "attach_eyeR"}) do
        assert(effect.points[i - 1] == (points[name] and name or ""))
        assert(effect.modes[i - 1] == (points[name] and PATTACH_POINT_FOLLOW or PATTACH_ABSORIGIN_FOLLOW))
    end
end
print("PASS particles: native points, stitched models, modifier ownership, armament 32, shadow dance, rocket fallback and 100 popups")
