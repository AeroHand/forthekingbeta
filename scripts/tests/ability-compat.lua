-- Lua 5.3+. Run from the repository root: lua scripts/tests/ability-compat.lua
-- Match the server API surface without defining the removed method or attachment.
package.path = "game/dota_addons/wangzhetest/scripts/vscripts/?.lua;" .. package.path
local raceD = require("abilities/race_d")
local raceE = require("abilities/race_e")
local raceG = require("abilities/race_g")
local raceQ = require("abilities/race_q")
local raceR = require("abilities/race_r")
local raceW = require("abilities/race_w")
local raceX = require("abilities/race_x")
local hires = require("abilities/hires")
local common = require("abilities/common")
local bounce = require("abilities/bounce")

DOTA_UNIT_TARGET_TEAM_ENEMY, DOTA_UNIT_TARGET_HERO, DOTA_UNIT_TARGET_BASIC = 2, 1, 18
DOTA_UNIT_TARGET_FLAG_NOT_ATTACK_IMMUNE, DOTA_UNIT_TARGET_FLAG_NOT_CREEP_HERO = 16384, 131072
DOTA_UNIT_TARGET_FLAG_NO_INVIS, DOTA_PROJECTILE_ATTACHMENT_HITLOCATION = 256, 3
FIND_ANY_ORDER, FIND_CLOSEST, UF_SUCCESS = 0, 1, 0
ParticleManager, UnitManager, DamageManager, ProjectileManager, GameRules = {}, {}, {}, {}, {}
function ParticleManager:CreateParticle() return 1 end
function ParticleManager:ReleaseParticleIndex() end
function ParticleManager:SetParticleControl() end
function ParticleManager:SetParticleControlEnt() end
function Vector() return {} end
function EmitSoundOn() end
function IsValidEntity(entity) return entity and not entity.removed end
function GameRules:IsGamePaused() return self.paused end
function DoUniqueString(name) return name end
function UnitManager:GetAttackTypeFromName() return "normal" end

local caster, ability = {}, {}
function caster:GetTeamNumber() return 2 end
function caster:GetUnitName() assert(not self.removed, "expired caster"); return "caster" end
function ability:GetSpecialValueFor(key)
    assert(self[key] ~= nil, key)
    return self[key]
end
function DamageManager:CustomDamage(source, target, kind, amount, attack)
    assert(source == caster and kind == "normal")
    assert(not target.damage, "hit twice")
    target.damage, target.attack = amount, attack
end

local origin = setmetatable({}, {__sub = function()
    return {Length2D = function() return 900 end}
end})
local function unit(mana)
    local u = {mana = mana}
    function u:GetAbsOrigin() return origin end
    function u:GetOrigin() assert(not self.removed, "expired unit"); return origin end
    function u:EmitSound() end
    function u:GetMaxMana() return 100 end
    function u:GetMana() return self.mana end
    function u:Script_ReduceMana(amount, source)
        assert(source == ability and amount == ability.manaburn)
        self.mana = math.max(0, self.mana - amount)
    end
    return u
end

local function manaBreak()
    ability.manaburn, ability.coefficient = 2, 1
    local target, excluded = unit(80), unit(50)
    function UnitFilter(u, _, _, flags)
        assert(flags == DOTA_UNIT_TARGET_FLAG_NOT_CREEP_HERO)
        return u == target and UF_SUCCESS or 1
    end
    raceG.jn_G7_00({attacker = caster, target = target, ability = ability})
    raceG.jn_G7_00({attacker = caster, target = excluded, ability = ability})
    assert(target.mana == 78 and target.damage == 22 and target.attack)
    assert(excluded.mana == 50 and not excluded.damage)
end

local function manaVoid()
    ability.manaburn, ability.coefficient, ability.radius = 20, 1.5, 200
    local victim, first, second = unit(60), unit(10), unit(90)
    local flags, order
    function FindUnitsInRadius(_, _, _, radius, team, types, filter, sort)
        assert(radius == 200 and team == DOTA_UNIT_TARGET_TEAM_ENEMY)
        assert(types == DOTA_UNIT_TARGET_HERO + DOTA_UNIT_TARGET_BASIC)
        flags, order = filter, sort
        return {first, second}
    end
    raceG.jn_G7_11b({attacker = caster, unit = victim, ability = ability})
    assert(flags == DOTA_UNIT_TARGET_FLAG_NOT_ATTACK_IMMUNE + DOTA_UNIT_TARGET_FLAG_NOT_CREEP_HERO)
    assert(order == FIND_ANY_ORDER)
    assert(first.mana == 0 and second.mana == 70 and victim.mana == 60)
    -- Each hit uses the slain unit's missing mana, irrespective of the recipient.
    assert(first.damage == 60 and second.damage == 60 and first.attack and second.attack)
end

local function projectile()
    local previous, target, now, onHit = unit(0), unit(0), 0
    ability.radius = 1000
    function FindUnitsInRadius(_, _, _, _, _, _, _, order)
        assert(order == FIND_CLOSEST)
        return {previous, target}
    end
    function ProjectileManager:CreateTrackingProjectile(info)
        assert(info.iSourceAttachment == DOTA_PROJECTILE_ATTACHMENT_HITLOCATION, "missing hit attachment")
        assert(info.Source == previous and info.Target == target and info.iMoveSpeed == 900)
        assert(info.bIsAttack == false, "visual projectile must not consume an attack record")
    end
    function GameRules:GetGameTime() return now end
    function target:SetContextThink(_, fn, delay)
        assert(delay == 1, "projectile must sleep for its travel time")
        onHit = fn
    end
    bounce({thinkName = "bounce"}, caster, ability, previous, 100, 0.25, 0, 1, {}, "test")
    now, GameRules.paused = 0.25, true
    assert(onHit() == 0.75 and onHit() == 0.75 and not target.damage)
    now = 1
    assert(onHit() > 0 and not target.damage, "hit during pause")
    GameRules.paused = false
    assert(onHit() == nil and target.damage == 75 and target.attack == false)
    bounce({thinkName = "bounce"}, caster, ability, previous, 100, 0.25, 0, 1, {}, "test")
    now = 2
    caster.removed = true
    local ok, result = pcall(onHit)
    caster.removed = false
    assert(ok and result == nil, "projectile read a removed caster")
end

local function summonStrike()
    HasLabel = common.HasLabel
    local prevGetAandD = GetAandDSystem
    GetAandDSystem = function() return true end
    ability.damage, ability.mana = 45, 5
    local target, other = unit(0), unit(0)
    assert(common.AddLabel(target, "SummonUnit"))
    GetAandDSystem = prevGetAandD
    local restored = 0
    function caster:GiveMana(amount) restored = restored + amount end
    raceD.jn_D1_10b({attacker = caster, target = other, ability = ability})
    assert(restored == 0 and not other.damage)
    raceD.jn_D1_10b({attacker = caster, target = target, ability = ability})
    assert(restored == 5 and target.damage == 45 and target.attack == false)
end

local function lightning()
    Lightning = common.Lightning
    local now, nextHop, hits = 0, nil, {}
    local first, second, third = unit(0), unit(0), unit(0)
    function caster:GetOrigin() return origin end
    function caster:SetContextThink(_, fn, delay)
        assert(delay == 0.2, "lightning must sleep between hops")
        nextHop = fn
    end
    function GameRules:GetGameTime() return now end
    function DamageManager:SpellDamage(source, target, damage)
        assert(source == caster and damage == 60)
        hits[#hits + 1] = target
    end
    function FindUnitsInRadius(_, _, _, radius, _, _, flags, order)
        assert(radius == 600 and flags == DOTA_UNIT_TARGET_FLAG_NO_INVIS and order == FIND_CLOSEST)
        if #hits == 1 then return {first, second, third} end
        return {second, first, third}
    end
    ability.attackcount, ability.damage, ability.radius, ability.count = 5, 60, 600, 3
    for _ = 1, 5 do raceD.jn_D3_00({attacker = caster, target = first, ability = ability}) end
    assert(#hits == 1 and hits[1] == first and nextHop() == 0.2)
    now, GameRules.paused = 0.1, true
    assert(nextHop() == 0.1 and #hits == 1)
    GameRules.paused = false
    now = 0.2
    assert(nextHop() == nil and hits[2] == second)
    now = 0.4
    assert(nextHop() == nil and hits[3] == third, "chain revisited an earlier unit")

    -- A removed target must not be dereferenced between hops.
    Lightning(caster, caster, first, 60, 0.2, 600, 1, 3, {})
    first.removed = true
    now = 1
    assert(nextHop() == nil and #hits == 4)
end

local function soulAssumption()
    local target, stacks, bolts = unit(0), 0, 0
    ability.maxsoulcount, ability.radius = 6, 600
    function ability:GetCastRange() return self.radius end
    function caster:GetOrigin() return origin end
    function caster:GetAbsOrigin() return origin end
    function caster:EmitSound() end
    function caster:SetModifierStackCount(_, _, count) stacks = count end
    function RandomInt(lo) return lo end
    function FindUnitsInRadius(_, _, _, radius)
        assert(radius == 600)
        return {target}
    end
    function ProjectileManager:CreateTrackingProjectile(info)
        assert(info.Target == target)
        bolts = bolts + 1
    end
    local function fire(mode)
        raceR.jn_R2_11({Mode = mode, caster = caster, ability = ability})
    end
    fire(1)
    assert(stacks == 6)
    fire(2) -- Attack lands before the first 0.5s interval.
    assert(stacks == 6, "full souls overflowed")
    fire(3)
    assert(bolts == 1 and stacks == 0)
    for _ = 1, 5 do fire(2) end
    fire(3)
    assert(bolts == 1 and stacks == 5)
    fire(2)
    fire(3)
    assert(bolts == 2 and stacks == 0)
end

local function summons()
    local hero, victim = unit(0), unit(0)
    PlayerS = {{Hero = hero, hex_Q3 = true}}
    PlayerCalc = {GetPlayerPositionByID = function() return 1 end}
    function caster:GetOrigin() return origin end
    function caster:GetAngles() return {} end
    function caster:GetPlayerOwnerID() return 0 end
    function victim:GetUnitName() return "victim" end
    function victim:HasModifier() return false end
    HasLabel = common.HasLabel
    function UnitManager:CreateUnitByName() return nil end
    function UnitManager:SummonUnit() return nil end
    function CreateUnitByName() return nil end
    assert(not common.CreateIllusionByUnit(caster, ability, origin))
    raceG.jn_G2_11({attacker = caster, unit = victim, ability = ability})
    raceQ.jn_Q3_20z({caster = caster, Duration = 7})
    raceE.jn_E2_10a({caster = hero, target = victim, Mode = 2})
    local rejected = unit(0)
    function rejected:RemoveSelf() self.removed = true end
    function CreateUnitByName() return rejected end
    raceG.jn_G3_11({attacker = caster, unit = victim, ability = ability, Duration = 16})
    assert(rejected.removed and not victim.removed, "only the failed new summon can be discarded")

    -- The egg can outlive its caster and must still hatch for its original player.
    local now, hatch, spiders, egg = 0, nil, 0, unit(0)
    function GameRules:GetGameTime() return now end
    function egg:AddNewModifier() end
    function egg:IsAlive() return true end
    function egg:RemoveSelf() self.removed = true end
    function egg:SetContextThink(_, fn, delay) hatch = fn; assert(delay == 5) end
    function hero:GetTeamNumber() return 2 end
    function CreateUnitByName(name, _, _, owner)
        assert(IsValidEntity(owner))
        if name == "npc_unit_G2_1b_MC" then return egg end
        assert(name == "npc_unit_G2_1a_MC")
        return unit(0)
    end
    function UnitManager:SummonUnit(owner, child)
        assert(owner == hero)
        spiders = spiders + 1
        return child
    end
    function RandomInt() return 50 end
    ability.chance = 50
    raceG.jn_G2_11({attacker = caster, unit = victim, ability = ability})
    now = 2
    assert(hatch() == 3 and spiders == 0)
    caster.removed, now = true, 5
    assert(hatch() == nil and spiders == 2 and egg.removed)
    caster.removed = false
    local ghost, expire = unit(0)
    function CreateUnitByName() return ghost end
    function UnitManager:SummonUnit(_, child) return child end
    function ability:ApplyDataDrivenModifier() end
    function ghost:SetContextThink(_, fn, delay) expire = fn; assert(delay == 16) end
    function ghost:RemoveSelf() self.removed = true end
    raceG.jn_G3_11({attacker = caster, unit = victim, ability = ability, Duration = 16})
    now = 20
    assert(expire() == 1 and not ghost.removed)
    now = 21
    assert(expire() == nil and ghost.removed)
end

local function healing()
    local now, tick, first, second, third = 0, nil, unit(0), unit(0), unit(0)
    ability.heal, ability.healreduce, ability.count, ability.radius = 100, 20, 2, 500
    function GameRules:GetGameTime() return now end
    function GameRules:GetGameModeEntity() return self end
    function GameRules:SetContextThink(_, fn, delay)
        assert(delay == 0.2, "healing must sleep before its first tick")
        tick = fn
    end
    function caster:GetAbsOrigin() return origin end
    function caster:GetOrigin() return origin end
    function caster:ScriptLookupAttachment(name) return name == "attach_attack1" and 1 or 0 end
    function IsCommander() return false end
    function FindUnitsInRadius() return {first, second, third} end
    -- 第二跳经过没有命中点的友军。它同时是第一段的终点和下一段的起点。
    PATTACH_POINT_FOLLOW, PATTACH_ABSORIGIN_FOLLOW = 1, 2
    local previous, bindings = ParticleManager.SetParticleControlEnt, {}
    function ParticleManager:SetParticleControlEnt(_, cp, entity, mode, name)
        assert(cp == #bindings % 2)
        if entity == second then
            assert(mode == PATTACH_ABSORIGIN_FOLLOW and name == "", "dummy attachment")
        else
            assert(mode == PATTACH_POINT_FOLLOW and entity:ScriptLookupAttachment(name) > 0)
        end
        bindings[#bindings + 1] = entity
    end
    for _, patient in ipairs({first, second, third}) do
        function patient:ScriptLookupAttachment(name)
            return self ~= second and name == "attach_hitloc" and 1 or 0
        end
        function patient:HasAbility() return false end
        function patient:GetHealthPercent() return 50 end
        function patient:Heal(amount)
            assert(not self.removed and not self.heal)
            self.heal = amount
        end
    end
    raceX.jn_X4_00a_heal({caster = caster, target = first, ability = ability})
    now, GameRules.paused = 0.2, true
    assert(tick() > 0 and not first.heal)
    GameRules.paused = false
    assert(tick() == 0.2 and first.heal == 100)
    now = 0.35
    assert(tick() > 0 and not second.heal)
    now = 0.5
    assert(tick() == 0.2 and second.heal == 80)
    now = 0.61
    assert(tick() > 0 and not third.heal, "late tick caused burst healing")
    now = 0.71
    assert(tick() == nil and third.heal == 64)
    assert(#bindings == 6)
    for i, expected in ipairs({caster, first, first, second, second, third}) do
        assert(bindings[i] == expected)
    end
    raceX.jn_X4_00a_heal({caster = caster, target = first, ability = ability})
    first.removed, now = true, 1
    assert(tick() == nil)
    ParticleManager.SetParticleControlEnt = previous
end

-- DataDriven can issue a queued OnIntervalThink after RemoveAbility.
local function detachedIntervals()
    Entities = {FindAllByName = function() return {} end}
    function caster:GetName() return "fixture" end
    function caster:GetPlayerOwnerID() return 0 end
    local callbacks = {
        jn_hire_12c = hires, jn_D6_00 = raceD, jn_D6_11a = raceD,
        jn_R8_00 = raceR, jn_R2_11 = raceR, jn_R1_10 = raceR, jn_W5_10 = raceW,
        jn_E7_11b = raceE, jn_Q6_20b = raceQ, jn_R3_10 = raceR
    }
    local removed = setmetatable({removed = true}, {__index = function() error("expired handle") end})
    local failed = {}
    for name, module in pairs(callbacks) do
        for _, keys in ipairs({
            {caster = caster}, {caster = caster, ability = removed},
            {caster = removed, ability = ability}
        }) do
            keys.Mode, keys.target = 3, removed
            local ok, err = pcall(module[name], keys)
            if not ok then
                failed[#failed + 1] = name .. " " .. err
                break
            end
        end
    end
    assert(#failed == 0, table.concat(failed, "\n"))
    local casts = 0
    function caster:CastAbilityNoTarget(ab)
        assert(ab == ability)
        casts = casts + 1
    end
    function ability:IsCooldownReady() return true end
    raceR.jn_R8_00({caster = caster, ability = ability})
    assert(casts == 1)
end

local function hoistedEngineCalls()
    local prevFind = FindUnitsInRadius
    local prevHasLabel = HasLabel
    local prevSpellDamage = DamageManager.SpellDamage
    local prevCustomDamage = DamageManager.CustomDamage
    local prevSetEnt = ParticleManager.SetParticleControlEnt
    local prevCreateProj = ProjectileManager.CreateTrackingProjectile
    local prevRandomInt = RandomInt
    local prevAtt1 = DOTA_PROJECTILE_ATTACHMENT_ATTACK_1
    local prevAtt2 = DOTA_PROJECTILE_ATTACHMENT_ATTACK_2
    local ok, err = pcall(function()
    ParticleManager.SetParticleControlEnt = function() end

    -- 1. raceD.jn_D1_00 Mode 2 (3 targets incl. 1 summon + jn_D1_10b)
    do
        local counts = { name = 0, findAb = 0, dmg = 0, pct = 0, targetOrigin = 0, mana = 0 }
        local src = {
            GetTeamNumber = function() return 2 end,
            GetUnitName = function() counts.name = counts.name + 1; return "npc_unit_D1_10_MW" end,
            FindAbilityByName = function(_, n)
                assert(n == "jn_D1_10b")
                counts.findAb = counts.findAb + 1
                return { GetSpecialValueFor = function(_, k) return k == "damage" and 15 or 7 end }
            end,
            GiveMana = function(_, m) counts.mana = counts.mana + m end,
        }
        local ab = {
            GetSpecialValueFor = function(_, k)
                if k == "radius" then return 250 end
                if k == "damage" then counts.dmg = counts.dmg + 1; return 20 end
                if k == "damagepercent" then counts.pct = counts.pct + 1; return 50 end
                error("unexpected key: " .. k)
            end,
        }
        local tMain = { GetOrigin = function() counts.targetOrigin = counts.targetOrigin + 1; return origin end }
        local tSummon, tPlain = {}, {}
        local dealt = {}
        HasLabel = function(u, label) return u == tSummon and label == "SummonUnit" end
        FindUnitsInRadius = function() return { tMain, tSummon, tPlain } end
        DamageManager.CustomDamage = function(_, _, dst, _, amt, atk) dealt[dst] = { amt, atk } end
        raceD.jn_D1_00({ Mode = 2, caster = src, target = tMain, ability = ab, Damage = 100 })
        assert(counts.name == 1 and counts.findAb == 1 and counts.dmg == 1 and counts.pct == 1 and counts.targetOrigin == 1)
        assert(dealt[tMain][1] == 20 and dealt[tMain][2] == true)
        assert(dealt[tSummon][1] == 75 and dealt[tSummon][2] == false and counts.mana == 7)
        assert(dealt[tPlain][1] == 60 and dealt[tPlain][2] == false)
    end

    -- 2. raceQ.jn_Q2_20b (matching Name5)
    do
        local counts, applied = { name = 0, hasAb = 0 }, nil
        local src = { FindAbilityByName = function() return { ApplyDataDrivenModifier = function(_, _, _, mod) applied = mod end } end }
        local dst = {
            GetUnitName = function() counts.name = counts.name + 1; return "n5" end,
            HasAbility = function(_, n) assert(n == "build_base"); counts.hasAb = counts.hasAb + 1; return false end,
        }
        raceQ.jn_Q2_20b({ caster = src, target = dst, Name1 = "n1", Name2 = "n2", Name3 = "n3", Name4 = "n4", Name5 = "n5" })
        assert(counts.name == 1 and counts.hasAb == 1 and applied == "modifier_jn_Q2_20b_buff5")
    end

    -- 3. raceR.jn_R3_00 (splashDamage: 2 inner + 2 extra outer)
    do
        local counts = { team = 0, origin = 0, name = 0, p1 = 0, p2 = 0 }
        local src = {
            GetTeamNumber = function() counts.team = counts.team + 1; return 2 end,
            GetUnitName = function() counts.name = counts.name + 1; return "npc_unit_R3_00_LW" end,
        }
        local ab = {
            GetSpecialValueFor = function(_, k)
                if k == "radius1" then return 100 end
                if k == "radius2" then return 250 end
                if k == "damagepercent1" then counts.p1 = counts.p1 + 1; return 60 end
                if k == "damagepercent2" then counts.p2 = counts.p2 + 1; return 30 end
                error("unexpected key: " .. k)
            end,
        }
        local tMain = { GetOrigin = function() counts.origin = counts.origin + 1; return origin end }
        local i1, o1, o2 = {}, {}, {}
        local dealt = {}
        FindUnitsInRadius = function(_, _, _, r) return r == 100 and { tMain, i1 } or { tMain, i1, o1, o2 } end
        DamageManager.CustomDamage = function(_, _, dst, _, amt) dealt[dst] = amt end
        raceR.jn_R3_00({ caster = src, target = tMain, ability = ab, Damage = 100 })
        assert(counts.team == 1 and counts.origin == 1 and counts.name == 1 and counts.p1 == 1 and counts.p2 == 1)
        assert(dealt[i1] == 60 and dealt[o1] == 30 and dealt[o2] == 30 and not dealt[tMain])
    end

    -- 4. raceW.jn_W1_11 (3 targets)
    do
        local counts = { origin = 0, name = 0, pct = 0 }
        local src = {
            GetTeamNumber = function() return 2 end,
            GetUnitName = function() counts.name = counts.name + 1; return "npc_unit_W1_11_SW" end,
        }
        local ab = {
            GetSpecialValueFor = function(_, k)
                if k == "radius" then return 200 end
                if k == "damagepercent" then counts.pct = counts.pct + 1; return 40 end
                error("unexpected key: " .. k)
            end,
        }
        local tMain = { GetOrigin = function() counts.origin = counts.origin + 1; return origin end }
        local e1, e2, dealt = {}, {}, {}
        FindUnitsInRadius = function() return { tMain, e1, e2 } end
        DamageManager.CustomDamage = function(_, _, dst, _, amt) dealt[dst] = amt end
        raceW.jn_W1_11({ caster = src, target = tMain, ability = ab, Damage = 50 })
        assert(counts.origin == 1 and counts.name == 1 and counts.pct == 1 and dealt[e1] == 20 and dealt[e2] == 20)
    end

    -- 5. raceG.jn_G7_11b (3 targets)
    do
        local counts = { radius = 0, burn = 0, coef = 0, name = 0, maxMana = 0, mana = 0 }
        local src = {
            GetTeamNumber = function() return 2 end,
            GetUnitName = function() counts.name = counts.name + 1; return "npc_unit_G7_11_BS" end,
        }
        local ab = {
            GetSpecialValueFor = function(_, k)
                if k == "radius" then counts.radius = counts.radius + 1; return 200 end
                if k == "manaburn" then counts.burn = counts.burn + 1; return 20 end
                if k == "coefficient" then counts.coef = counts.coef + 1; return 1.5 end
                error("unexpected key: " .. k)
            end,
        }
        local victim = {
            GetAbsOrigin = function() return origin end,
            GetMaxMana = function() counts.maxMana = counts.maxMana + 1; return 100 end,
            GetMana = function() counts.mana = counts.mana + 1; return 60 end,
        }
        local targets = { unit(50), unit(50), unit(50) }
        for _, t in ipairs(targets) do
            function t:Script_ReduceMana(amount, source)
                assert(source == ab and amount == 20)
                self.mana = math.max(0, self.mana - amount)
            end
        end
        local dealt = {}
        FindUnitsInRadius = function() return targets end
        DamageManager.CustomDamage = function(_, _, dst, _, amt) dealt[dst] = amt end
        raceG.jn_G7_11b({ attacker = src, unit = victim, ability = ab })
        assert(counts.radius == 1 and counts.burn == 1 and counts.coef == 1
            and counts.name == 1 and counts.maxMana == 1 and counts.mana == 1)
        for _, t in ipairs(targets) do assert(t.mana == 30 and dealt[t] == 60) end
    end

    -- 6. raceX.jn_X5_00a Mode 2 (4 targets, count = 2)
    do
        local counts, hit = { casterOrigin = 0, unitOrigin = 0 }, {}
        local src = {
            GetTeamNumber = function() return 2 end,
            GetOrigin = function() counts.casterOrigin = counts.casterOrigin + 1; return origin end,
        }
        local ab = {
            GetSpecialValueFor = function(_, k)
                if k == "radius" then return 500 end
                if k == "damage" then return 250 end
                if k == "count" then return 2 end
                error("unexpected key: " .. k)
            end,
        }
        local function makeTarget()
            local t = { origins = 0 }
            function t:GetOrigin()
                self.origins = self.origins + 1
                counts.unitOrigin = counts.unitOrigin + 1
                return origin
            end
            return t
        end
        local targets = { makeTarget(), makeTarget(), makeTarget(), makeTarget() }
        FindUnitsInRadius = function() return targets end
        DamageManager.SpellDamage = function(_, _, dst, dmg) hit[#hit + 1] = { dst, dmg } end
        raceX.jn_X5_00a({ Mode = 2, caster = src, target = targets[1], ability = ab })
        -- 1 FindUnitsInRadius center read on targets[1] + 1 read per hit target (targets[1], targets[2])
        assert(counts.casterOrigin == 1 and counts.unitOrigin == 3 and #hit == 2)
        assert(targets[1].origins == 2 and targets[2].origins == 1 and targets[3].origins == 0 and targets[4].origins == 0)
        assert(hit[1][1] == targets[1] and hit[2][1] == targets[2] and hit[1][2] == 250)
    end

    -- 7. 1v1 single-target lazy checks (raceD.jn_D1_00, raceR.jn_R3_00, raceW.jn_W1_11)
    do
        local counts = { findAb = 0, dmg = 0, pct = 0 }
        local src = {
            GetTeamNumber = function() return 2 end,
            GetUnitName = function() return "npc_unit_D1_10_MW" end,
            FindAbilityByName = function() counts.findAb = counts.findAb + 1; return nil end,
        }
        local ab = {
            GetSpecialValueFor = function(_, k)
                if k == "radius" then return 250 end
                if k == "damage" then counts.dmg = counts.dmg + 1; return 20 end
                if k == "damagepercent" then counts.pct = counts.pct + 1; return 50 end
                error("unexpected key: " .. k)
            end,
        }
        local tMain = { GetOrigin = function() return origin end }
        local dealt = {}
        FindUnitsInRadius = function() return { tMain } end
        DamageManager.CustomDamage = function(_, _, dst, _, amt, atk) dealt[dst] = { amt, atk } end
        raceD.jn_D1_00({ Mode = 2, caster = src, target = tMain, ability = ab, Damage = 100 })
        assert(counts.dmg == 1 and counts.pct == 0 and counts.findAb == 0 and dealt[tMain][1] == 20 and dealt[tMain][2] == true)
    end
    do
        local counts = { name = 0, p1 = 0, p2 = 0 }
        local src = {
            GetTeamNumber = function() return 2 end,
            GetUnitName = function() counts.name = counts.name + 1; return "npc_unit_R3_00_LW" end,
        }
        local ab = {
            GetSpecialValueFor = function(_, k)
                if k == "radius1" then return 100 end
                if k == "radius2" then return 250 end
                if k == "damagepercent1" then counts.p1 = counts.p1 + 1; return 60 end
                if k == "damagepercent2" then counts.p2 = counts.p2 + 1; return 30 end
                error("unexpected key: " .. k)
            end,
        }
        local tMain = { GetOrigin = function() return origin end }
        FindUnitsInRadius = function() return { tMain } end
        DamageManager.CustomDamage = function() error("unexpected splash damage in 1v1") end
        raceR.jn_R3_00({ caster = src, target = tMain, ability = ab, Damage = 100 })
        assert(counts.name == 0 and counts.p1 == 0 and counts.p2 == 0)
    end
    do
        local counts = { name = 0, pct = 0 }
        local src = {
            GetTeamNumber = function() return 2 end,
            GetUnitName = function() counts.name = counts.name + 1; return "npc_unit_W1_11_SW" end,
        }
        local ab = {
            GetSpecialValueFor = function(_, k)
                if k == "radius" then return 200 end
                if k == "damagepercent" then counts.pct = counts.pct + 1; return 40 end
                error("unexpected key: " .. k)
            end,
        }
        local tMain = { GetOrigin = function() return origin end }
        FindUnitsInRadius = function() return { tMain } end
        DamageManager.CustomDamage = function() error("unexpected splash damage in 1v1") end
        raceW.jn_W1_11({ caster = src, target = tMain, ability = ab, Damage = 50 })
        assert(counts.name == 0 and counts.pct == 0)
    end

    -- 8. raceR.jn_R6_00 Mode 2 lazy R6_ATTACHMENTS initialization after require
    do
        DOTA_PROJECTILE_ATTACHMENT_ATTACK_1 = 101
        DOTA_PROJECTILE_ATTACHMENT_ATTACK_2 = 102
        local absOriginCalls = 0
        local projectiles = {}
        local src = {
            IsNull = function() return false end,
            GetAbsOrigin = function() absOriginCalls = absOriginCalls + 1; return origin end,
            GetTeamNumber = function() return 2 end,
        }
        local ab = {
            IsNull = function() return false end,
            GetSpecialValueFor = function(_, k)
                if k == "count" then return 3 end
                if k == "radius" then return 500 end
                error("unexpected key: " .. k)
            end,
        }
        local tMain, extra1, extra2 = {}, {}, {}
        FindUnitsInRadius = function() return { tMain, extra1, extra2 } end
        RandomInt = function(a, b)
            assert(a == 1 and b == 2)
            return b
        end
        ProjectileManager.CreateTrackingProjectile = function(_, info)
            projectiles[#projectiles + 1] = info
        end
        raceR.jn_R6_00({ Mode = 2, caster = src, target = tMain, ability = ab })
        assert(absOriginCalls == 1 and #projectiles == 2)
        assert(projectiles[1].Target == extra1 and projectiles[1].iSourceAttachment == 102)
        assert(projectiles[2].Target == extra2 and projectiles[2].iSourceAttachment == 102)
    end

    -- 9. raceW.jn_W6_21b Mode 2 stack decrement and <= 0 removal
    do
        local function runW6(initial)
            local setVal, removed = nil, 0
            local src = {
                GetModifierStackCount = function() return initial end,
                SetModifierStackCount = function(_, mod, _, val)
                    assert(mod == "modifier_jn_W6_21b_buff")
                    setVal = val
                end,
                RemoveModifierByName = function(_, mod)
                    assert(mod == "modifier_jn_W6_21b_buff")
                    removed = removed + 1
                end,
            }
            raceW.jn_W6_21b({ Mode = 2, caster = src })
            return setVal, removed
        end
        local s2, r2 = runW6(2)
        assert(s2 == 1 and r2 == 0)
        local s1, r1 = runW6(1)
        assert(s1 == nil and r1 == 1)
        local s0, r0 = runW6(0)
        assert(s0 == nil and r0 == 1)
    end
    end)

    FindUnitsInRadius = prevFind
    HasLabel = prevHasLabel
    DamageManager.SpellDamage = prevSpellDamage
    DamageManager.CustomDamage = prevCustomDamage
    ParticleManager.SetParticleControlEnt = prevSetEnt
    ProjectileManager.CreateTrackingProjectile = prevCreateProj
    RandomInt = prevRandomInt
    DOTA_PROJECTILE_ATTACHMENT_ATTACK_1 = prevAtt1
    DOTA_PROJECTILE_ATTACHMENT_ATTACK_2 = prevAtt2
    if not ok then error(err, 0) end
end

local errors = {}
for _, run in ipairs({manaBreak, manaVoid, projectile, summonStrike, lightning, soulAssumption, summons, healing, detachedIntervals, hoistedEngineCalls}) do
    GameRules.paused = false
    local ok, err = pcall(run)
    if not ok then errors[#errors + 1] = err end
end
assert(#errors == 0, table.concat(errors, "\n"))
print("ability compatibility: mana burn, bounce, summon strike, arc lightning, souls, summons, healing and hoisted engine calls passed")
