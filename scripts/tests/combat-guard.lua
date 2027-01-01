-- Lua 5.3+. Exercise the bindings used by DataDriven RunScript.
package.path = "game/dota_addons/wangzhetest/scripts/vscripts/?.lua;" .. package.path
require("abilities")
DOTA_UNIT_TARGET_HERO, DOTA_UNIT_TARGET_BASIC, FIND_ANY_ORDER = 1, 18, 0
function IsValidEntity(value) return value and not value.removed end

local function shields()
    local prevGetAandD = GetAandDSystem
    GetAandDSystem = function() return true end
    for _, tier in ipairs({"10", "00"}) do
        local name = "jn_F6_" .. tier
        local buff = "modifier_" .. name .. "_buff"
        local unit = {mods = {[buff] = true}}
        function unit:HasModifier(key) return self.mods[key] end
        function unit:RemoveModifierByName(key) self.mods[key] = nil end
        assert(AddLabel(unit, "jn_F6_00") and HasLabel(unit, "jn_F6_00"))
        local ab = {GetAbilityName = function() return name end}
        local limit = tier == "10" and 350 or 200
        local event = {unit = unit, ability = ab, DamageAbsorb = limit, Damage = limit - 1}
        jn_F6_00_buff(event)
        assert(unit.mods[buff] and unit.jn_F6_00_absorb == limit - 1)
        event.Damage = 1
        jn_F6_00_buff(event)
        assert(not unit.mods[buff], "wrong shield removed for " .. name)
        jn_F6_00_removelabel({target = unit})
        assert(unit.jn_F6_00_absorb == 0 and not HasLabel(unit, "jn_F6_00"))
        unit.mods[buff], event.ability, event.Damage = true, nil, limit
        jn_F6_00_buff(event)
        assert(not unit.mods[buff], "expired ability left an exhausted shield")
    end
    GetAandDSystem = prevGetAandD
end

local function necromancy()
    local unit, applied, added = {}, {}, 0
    local function dummy(level)
        local ab = {level = level}
        function ab:GetLevel() return self.level end
        function ab:SetLevel(n) self.level = n end
        function ab:ApplyDataDrivenModifier(_, target, name)
            assert(target == unit and self.level == 1)
            applied[#applied + 1] = name
        end
        return ab
    end
    function unit:GetOrigin() return 0 end
    function unit:GetTeamNumber() return 2 end
    function unit:HasModifier(name) return applied[#applied] == name end
    function unit:FindAbilityByName(name) assert(name == "ability_dummy"); return self.ab end
    function unit:AddAbility()
        added = added + 1
        if not self.full then self.ab = dummy(0) end
        return self.ab
    end
    function unit:RemoveAbility() self.ab = nil end
    local aura = {HasAbility = function(_, name) return name == "jn_F4_11b" end}
    function FindUnitsInRadius(_, _, _, _, _, _, _, order, canGrow)
        assert(order == FIND_ANY_ORDER and not canGrow)
        return {aura, aura, aura, aura, aura}
    end
    local initial = dummy(1)
    unit.ab = initial
    npc_unit_F4_1a_BZ_spawn({caster = unit, UnitCount = 2})
    assert(unit.ab == initial and added == 0, "replaced an existing ability_dummy")
    assert(#applied == 2 and applied[2] == "npc_unit_F4_1a_BZ_spawn_4")
    local prevGetAandD = GetAandDSystem
    GetAandDSystem = nil
    assert(not AddLabel(unit, "jn_F6_00") and not HasLabel(unit, "jn_F6_00") and added == 0)
    GetAandDSystem = function() return true end
    assert(AddLabel(unit, "jn_F6_00") and HasLabel(unit, "jn_F6_00") and added == 0 and #applied == 2)
    RemoveLabel(unit, "jn_F6_00")
    assert(not HasLabel(unit, "jn_F6_00") and added == 0 and #applied == 2)
    GetAandDSystem = prevGetAandD
    unit.ab = nil
    npc_unit_F4_1a_BZ_spawn({caster = unit, UnitCount = 1})
    assert(added == 1 and unit.ab.level == 1)
    unit.ab.level = 0
    npc_unit_F4_1a_BZ_spawn({caster = unit, UnitCount = 1})
    assert(added == 1 and unit.ab.level == 1 and #applied == 4)
    local event = {caster = unit, unit = {GetUnitName = function() return "npc_unit_F4_10_PZ" end}}
    for _ = 1, 4 do jn_F4_11a(event) end
    assert(unit.jn_F4_11a_count == 3 and #applied == 7)
    npc_unit_F4_10_PZ_death({caster = unit})
    unit.ab, unit.full = nil, true
    jn_F4_11a(event)
    assert(unit.jn_F4_11a_count == 2 and #applied == 7, "failed summon consumed its slot")
end

local function statues()
    local base, extra = "modifier_jn_Q6_20b_buff", "modifier_jn_Q6_20b_buff_hidden"
    local caster = {mods = {}}
    function caster:GetName() return "statue" end
    function caster:GetUnitName() return "npc_unit_Q6_20_BS" end
    function caster:GetPlayerOwnerID() return self.pid or 1 end
    function caster:HasAbility(name) return name == "build_base" and self.isBase end
    function caster:HasModifier(name) return self.mods[name] ~= nil end
    function caster:RemoveModifierByName(name) self.mods[name] = nil end
    function caster:SetModifierStackCount(name, _, count) self.mods[name] = count end
    local ab = {count = 3, extracount = 12}
    function ab:GetSpecialValueFor(name) return self[name] end
    function ab:ApplyDataDrivenModifier(_, target, name) target.mods[name] = 1 end
    local own = setmetatable({isBase = true}, {__index = caster})
    local other = setmetatable({isBase = true, pid = 2}, {__index = caster})
    Entities = {}
    for _, row in ipairs({{20, 1, 12}, {6, 1, 3}, {3, 1}, {2}, {3, 1}, {4, 1, 1}}) do
        local roster = {caster, other}
        for _ = 1, row[1] do roster[#roster + 1] = own end
        function Entities:FindAllByName() return roster end
        jn_Q6_20b({caster = caster, ability = ab})
        assert(caster.mods[base] == row[2] and caster.mods[extra] == row[3], "stale bonus at " .. row[1])
    end
end

function Vector(...) return {...} end

local function bounty()
    local balance, shown, released = 20, {}, 0
    PlayerS = {{MVP_TotalGold = 30}}
    PlayerCalc = {GetPlayerPositionByID = function(_, id) if id == 0 then return 1 end end}
    PlayerResource = {}
    function PlayerResource:GetUnreliableGold(id) assert(id == 0); return balance end
    function PlayerResource:SetGold(id, amount, reliable)
        assert(id == 0 and not reliable)
        balance = math.floor(amount)
    end
    ParticleManager = {}
    function ParticleManager:CreateParticleForTeam(_, _, _, team)
        assert(team == 2)
        shown[#shown + 1] = {}
        return #shown
    end
    function ParticleManager:SetParticleControl(id, point, vec) shown[id][point] = vec[2] end
    function ParticleManager:ReleaseParticleIndex(id) assert(id == released + 1); released = id end
    local attacker = {GetPlayerOwnerID = function() return 0 end, GetTeam = function() return 2 end}
    local victim = {gold = 5}
    function victim:GetGoldBounty() return self.gold end
    function victim:GetUnitName() return self.name or "npc_unit_F4_10_PZ" end
    local event = {unit = victim, attacker = attacker}
    jn_F7_00(event)
    jn_F7_00(event)
    assert(balance == 34 and PlayerS[1].MVP_TotalGold == 44, "fractional bounty diverged from the ledger")
    victim.gold = 8
    jn_F7_00(event)
    assert(balance == 46 and PlayerS[1].MVP_TotalGold == 56)
    assert(shown[1][1] == 7 and shown[1][2] == 2 and shown[2][1] == 7)
    assert(shown[3][1] == 12 and shown[3][2] == 3 and released == 3)
    victim.name = "npc_unit_huweidui_left_BZ"
    jn_F7_00(event)
    victim.name = "npc_unit_huweidui_right_BZ"
    jn_F7_00(event)
    victim.name, victim.gold = nil, 0
    jn_F7_00(event)
    assert(balance == 46 and #shown == 3)
end

local function frostArmor()
    local created, destroyed, released = 0, {}, {}
    ParticleManager = {}
    function ParticleManager:CreateParticle() created = created + 1; return created end
    function ParticleManager:DestroyParticle(id) assert(not destroyed[id]); destroyed[id] = true end
    function ParticleManager:ReleaseParticleIndex(id)
        assert(destroyed[id] and not released[id])
        released[id] = true
    end
    function ParticleManager:SetParticleControl() end
    function ParticleManager:SetParticleControlEnt() end
    local target = {GetHullRadius = function() return 8 end, GetOrigin = function() return 0 end}
    function target:HasModifier() return false end
    local event = {target = target}
    for _ = 1, 2 do jn_F2_00_particle(event) end
    for _ = 1, 2 do jn_F2_00_removelabel(event) end
    assert(not target.jn_F2_00_particle and released[1] and released[2], "frost armor particle leak")
    jn_F2_00_removelabel({})
end

local function staleAuras()
    local caster = {FindAbilityByName = function() return nil end}
    local target = {GetUnitName = function() return "npc_unit_Q3_10_BZ" end, HasAbility = function() return false end}
    local event = {caster = caster, target = target, Name1 = "npc_unit_Q3_10_BZ", Mode = 2}
    jn_Q3_00(event)
    jn_Q3_00({target = target, Mode = 2})
    jn_Q2_20b(event)
    jn_Q2_21b_2(event)
    AddLabel(caster, "jn_F6_00")
    assert(not caster.jn_Q3_00_count)
    local ab = {attackspeed1 = 5, attackspeed2 = 10, maxattackspeed = 50}
    function ab:GetSpecialValueFor(name) return self[name] end
    function ab:ApplyDataDrivenModifier() caster.count = 0 end
    function caster:FindAbilityByName() return ab end
    function caster:HasModifier() return self.count ~= nil end
    function caster:SetModifierStackCount(_, _, count) self.count = count end
    function caster:RemoveModifierByName() self.count = nil end
    event.ability, event.Mode = ab, "1"
    jn_Q3_00(event)
    assert(caster.count == 5)
    event.Mode = 2
    jn_Q3_00(event)
    assert(not caster.count and caster.jn_Q3_00_count == 0)
end

local function wardPulse()
    local caster = {GetTeamNumber = function() return 2 end}
    local target = {team = 2, name = "ally", healed = 0, damage = 0}
    function target:GetTeamNumber() return self.team end
    function target:GetUnitName() return self.name end
    function target:Heal(value, source)
        assert(source == caster)
        self.healed = self.healed + value
    end
    local previous = DamageManager
    DamageManager = {}
    function DamageManager:SpellDamage(source, unit, value)
        assert(source == caster and unit == target)
        unit.damage = unit.damage + value
    end
    local event = {caster = caster, target = target, HealAmount = 10}
    jn_F3_11_heal(event)
    assert(target.healed == 10)
    event.Damage = 13
    jn_F3_11_pulse(event)
    assert(target.healed == 20 and target.damage == 0)
    target.name = "npc_unit_F3_11a_BB"
    jn_F3_11_heal(event)
    jn_F3_11_pulse(event)
    assert(target.healed == 20, "ward healed itself")
    target.team, target.name = 3, "enemy"
    jn_F3_11_heal(event)
    assert(target.damage == 0 and target.healed == 20, "legacy healing affected an enemy")
    jn_F3_11_pulse(event)
    assert(target.damage == 13 and target.healed == 20)
    DamageManager = previous
end

local function multicastAura()
    local buff = "modifier_jn_F9_10_buff"
    local target = {name = "npc_unit_F9_00_MW", covered = true}
    function target:GetUnitName() return self.name end
    function target:HasModifier(name) assert(name == "modifier_jn_F9_10_aura"); return self.covered end
    function target:FindModifierByName(name) assert(name == buff); return self.active end
    function target:RemoveModifierByName(name) assert(name == buff); self.active = nil end
    local function source(caster)
        local ability = {}
        function ability:ApplyDataDrivenModifier(owner, unit, name)
            assert(owner == caster and unit == target and name == buff)
            unit.active = {GetCaster = function() return owner end, GetAbility = function() return self end}
        end
        return {target = target, caster = caster, ability = ability, Mode = "1"}
    end
    local old = source({})
    jn_F9_10_aura(old)
    assert(target.active)
    old.caster.removed, old.ability.removed, old.Mode = true, true, "2"
    jn_F9_10_aura(old)
    assert(not target.active, "expired caster left a multicast buff")
    jn_F9_10_aura(old)
    old.Mode = 1
    jn_F9_10_aura(old)
    assert(not target.active, "expired source applied a multicast buff")
    old.Mode = 2

    local orphan = source({})
    jn_F9_10_aura(orphan)
    orphan.caster.removed, orphan.ability.removed = true, true
    jn_F9_10_aura({Mode = 2, target = target})
    assert(not target.active, "missing destroy handles left a multicast buff")

    local current = source({})
    jn_F9_10_aura(current)
    local active = assert(target.active)
    jn_F9_10_aura(old)
    jn_F9_10_aura({Mode = 2, target = target})
    assert(target.active == active, "expired caster removed a replacement buff")
    local replacement = source(current.caster)
    jn_F9_10_aura(replacement)
    current.Mode = 2
    jn_F9_10_aura(current)
    assert(target.active:GetAbility() == replacement.ability, "old ability removed a replacement buff")
    replacement.Mode = 2
    jn_F9_10_aura(replacement)
    assert(not target.active)

    -- 两个 F9 同时覆盖时，引擎光环的施法者已换成第二个，子增益仍然属于第一个。
    local a, b = source({}), source({})
    jn_F9_10_aura(a)
    target.covered = false
    jn_F9_10_aura({Mode = 2, target = target, caster = b.caster, ability = a.ability})
    assert(not target.active, "two living donors moved away but the multicast buff survived")
    jn_F9_10_aura(a)
    jn_F9_10_aura({Mode = 2, target = target, caster = b.caster, ability = b.ability})
    assert(not target.active, "the last donor may already own both handles")
    target.name = "other"
    jn_F9_10_aura(source({}))
    assert(not target.active)
end

local function support()
    local function soldier(health, registered)
        local u = {mods = {}, active = registered, added = 0}
        function u:HasAbility(name) return self.kind == name end
        function u:GetHealthPercent() return health end
        function u:HasModifier(name) return self.mods[name] end
        function u:FindAbilityByName(name) assert(name == "ability_dummy"); return self.helper end
        function u:AddAbility(name)
            assert(name == "ability_dummy" and self.active)
            self.added = self.added + 1
            if self.full then return nil end
            local helper = {level = 0}
            function helper:GetLevel() return self.level end
            function helper:SetLevel(lvl) self.level = lvl end
            function helper:ApplyDataDrivenModifier(_, target, label)
                assert(self.level == 1)
                if not target.reject then target.mods[label] = true end
            end
            self.helper = helper
            return helper
        end
        return u
    end
    local caster, soldier1, soldier2 = soldier(100, true), soldier(35, true), soldier(52, true)
    local decoy, full, egg, phantom = soldier(9), soldier(8, true), soldier(11), soldier(10)
    decoy.kind, full.full, phantom.removed = "majia", true, true
    local ab = {}
    function ab:IsCooldownReady() return true end
    function ab:GetLevel() return 1 end
    function ab:GetManaCost() return 20 end
    function ab:GetCastRange() return 500 end
    function caster:GetMana() return 60 end
    function caster:GetTeamNumber() return 2 end
    function caster:GetOrigin() return 0 end
    function caster:GetPlayerOwnerID() return 0 end
    function caster:CastAbilityOnTarget(target, ability)
        assert(ability == ab)
        self.chosen = target
    end
    local prevGetAandD = GetAandDSystem
    function IsCommander() return false end
    function GetAandDSystem(unit) return unit.active end
    function RandomInt(_, upper) return upper end
    local event = {attacker = caster, ability = ab, ModifierName = "modifier_jn_F6_10_buff"}
    function FindUnitsInRadius() return {phantom, full, decoy, caster, soldier1, soldier2, egg} end
    jn_F6_00(event)
    assert(caster.chosen == full and HasLabel(full, "jn_F6_00"), "full-slot combat unit should be eligible with pure-Lua labels")
    jn_F6_00(event)
    assert(caster.chosen == soldier1 and HasLabel(soldier1, "jn_F6_00"), "invalid support candidate selected")
    jn_F6_00(event)
    assert(caster.chosen == soldier2 and HasLabel(soldier2, "jn_F6_00"), "duplicate shield")
    event.ModifierName = "modifier_jn_F5_00_buff"
    jn_F5_00(event)
    assert(caster.chosen == soldier2 and HasLabel(soldier2, "jn_F5_00"))
    assert(full.added == 0 and soldier1.added == 0 and soldier2.added == 0 and decoy.added + egg.added == 0)
    -- Unregistered units and SummonUnit-labeled units are rejected without casting.
    caster.chosen, soldier1.active = nil, nil
    assert(AddLabel(full, "SummonUnit") and AddLabel(soldier2, "SummonUnit"))
    jn_F5_00(event)
    assert(not caster.chosen, "cast on unregistered or summoned unit")
    function FindUnitsInRadius() return {caster} end
    event.ModifierName = "modifier_jn_F1_00_buff"
    jn_F1_00(event)
    assert(caster.chosen == caster and HasLabel(caster, "jn_F1_00"))
    GetAandDSystem = prevGetAandD
end

function DoUniqueString(name) return name end
local function clock()
    GameRules = {now = 0, paused = false}
    function GameRules:GetGameModeEntity() return self end
    function GameRules:GetGameTime() return self.now end
    function GameRules:IsGamePaused() return self.paused end
    function GameRules:SetContextThink(_, fn, interval) self.tick, self.delay = fn, interval end
    return GameRules
end

local function temporaryHealthModel(immediate, base, maximum, stack)
    local game, timers = clock(), {}
    local caster = {base = base, max = maximum, hp = 150}
    function caster:HasModifier() return self.stacks ~= nil end
    function caster:RemoveModifierByName() self.stacks = nil end
    function caster:GetModifierStackCount() return self.stacks or 0 end
    function caster:SetModifierStackCount(_, _, n) assert(n >= 0); self.stacks = n end
    function caster:GetBaseMaxHealth() return self.base end
    function caster:SetBaseMaxHealth(n)
        if immediate then self.max = self.max + n - self.base end
        self.base = n
    end
    function caster:GetMaxHealth() return self.max end
    function caster:SetMaxHealth(n) self.max, self.hp = n, math.min(n, self.hp) end
    function caster:Heal(n, source)
        assert(n == 10 and source == self)
        self.hp = math.min(self.max, self.hp + n)
    end
    function caster:SetContextThink(_, fn, delay) assert(delay == 8); timers[#timers + 1] = fn end
    local ab = {health = 10, heal = 10, duration = 8}
    function ab:GetSpecialValueFor(name) assert(not self.removed, "read detached ability"); return self[name] end
    function ab:ApplyDataDrivenModifier() caster.stacks = 0 end
    jn_Q5_20({caster = caster, ability = ab})
    assert(caster.stacks == 1 and caster.base == base + 10 and caster.max == maximum + 10 and caster.hp == 160,
        "Q5 hit should add exactly 10 max HP and heal 10")
    if not stack then
        game.now = 8
        assert(timers[1]() == nil and caster.base == base and caster.max == maximum and not caster.stacks)
        assert(caster.hp == 160)
        return
    end
    game.now = 1
    jn_Q5_20({caster = caster, ability = ab})
    assert(caster.stacks == 2 and caster.base == base + 20 and caster.max == maximum + 20 and caster.hp == 170)
    ab.removed, game.now, game.paused = true, 8, true
    assert(timers[1]() > 0 and caster.stacks == 2)
    game.paused = false
    assert(timers[1]() == nil and caster.base == base + 10 and caster.max == maximum + 10 and caster.stacks == 1)
    caster.stacks, game.now = nil, 9
    assert(timers[2]() == nil and caster.base == base and caster.max == maximum and not caster.stacks)
    assert(caster.hp == 170)
end

local function temporaryHealth()
    for _, immediate in ipairs({false, true}) do
        temporaryHealthModel(immediate, 880, 880, false)
        temporaryHealthModel(immediate, 300, 300, true)
        temporaryHealthModel(immediate, 780, 880, true)
    end
end

local function multicast()
    local caster, target = {}, {}
    local passive = {multicast_2_times = 50, multicast_3_times = 25,
        multicast_2_times_extra = 100, multicast_3_times_extra = 50, mana = 1}
    local fire = {multicast_delay = 0.4, stuntime = 3, stuntime_to_king = 0.3}
    function passive:GetSpecialValueFor(name) return self[name] end
    function fire:GetSpecialValueFor(name) assert(not self.removed); return self[name] end
    function fire:GetAbilityName() return "jn_F9_00" end
    function fire:ApplyDataDrivenModifier(owner, unit, name, params)
        assert(owner == caster and unit == target and name == "modifier_jn_F9_00_buff")
        assert(params.Duration == (target.king and 0.3 or 3))
        self.hits = self.hits + 1
    end
    function caster:GiveMana(n) self.mana = n end
    function target:IsConsideredHero() assert(not self.removed); return self.king end
    function target:RemoveModifierByName(name) assert(name == "modifier_jn_F9_00_buff") end
    function EmitSoundOn(sound, unit) assert(unit == caster); caster.sound = sound end
    jn_F9_10({Mode = 3, attacker = caster, ability = passive})
    assert(caster.mana == 1)
    local stale = {removed = true}
    function caster:FindModifierByName(name)
        assert(name == "modifier_jn_F9_10_aura")
        return self.aura
    end
    caster.mana = 0
    jn_F9_10({Mode = 3, attacker = caster, ability = stale})
    assert(caster.mana == 0)
    caster.aura = {GetAbility = function() return passive end}
    jn_F9_10({Mode = 3, attacker = caster, ability = stale})
    assert(caster.mana == 1, "the surviving donor should still grant mana")
    -- 7052 实测在交接首帧，原生光环的施法者已切换，关联技能仍为空。
    local nextDonor = {ability = passive}
    function nextDonor:FindAbilityByName(name) assert(name == "jn_F9_10"); return self.ability end
    caster.aura = {GetCaster = function() return nextDonor end, GetAbility = function() return nil end}
    caster.mana = 0
    jn_F9_10({Mode = 3, attacker = caster})
    assert(caster.mana == 1, "lost mana during the first frame of aura handoff")
    caster.mana, nextDonor.removed = 0, true
    jn_F9_10({Mode = 3, attacker = caster})
    assert(caster.mana == 0, "removed donor still granted mana")
    nextDonor.removed = false
    local picked
    local fireCast = {
        IsCooldownReady = function() return true end,
        GetManaCost = function() return 10 end,
        GetCastRange = function() return 400 end,
    }
    local enemy1, enemy2 = {}, {}
    local fireCaster = {
        GetTeamNumber = function() return 2 end,
        GetOrigin = function() return 0 end,
        GetMana = function() return 20 end,
        GetPlayerOwnerID = function() return 1 end,
        CastAbilityOnTarget = function(_, u, ab, pid)
            assert(ab == fireCast and pid == 1)
            picked = u
        end,
    }
    function FindUnitsInRadius(_, _, _, radius, _, _, _, order, canGrow)
        assert(radius == 400 and order == FIND_ANY_ORDER and not canGrow)
        return {enemy1, enemy2}
    end
    function RandomInt(lo, hi) assert(lo == 1 and hi == 2); return 2 end
    jn_F9_00({attacker = fireCaster, ability = fireCast})
    assert(picked == enemy2)
    local function cast(mode, roll1, roll2, total, lost, source)
        local game, rolls, released, created = clock(), {roll1, roll2}, {}, 0
        fire.hits, target.king = 0, mode == 2
        ParticleManager = {}
        function ParticleManager:CreateParticle() created = created + 1; return created end
        function ParticleManager:SetParticleControl(id, _, vec) assert(vec[1] == id) end
        function ParticleManager:DestroyParticle(id) assert(not released[id]) end
        function ParticleManager:ReleaseParticleIndex(id) assert(not released[id]); released[id] = true end
        function RandomInt(lo, hi) assert(lo == 0 and hi == 100); return table.remove(rolls, 1) end
        jn_F9_10({unit = caster, target = target, ability = source or passive, event_ability = fire, Mode = mode})
        assert(#rolls == 0)
        if total == 1 then assert(not game.tick and created == 0); return end
        assert(game.delay == 0.4 and caster.sound == "Hero_OgreMagi.Fireblast.x" .. (total - 1))
        game.now = 0.2
        assert(game.tick() == 0.2 and fire.hits == 0)
        game.now, game.paused = 0.4, true
        assert(game.tick() > 0 and fire.hits == 0)
        game.paused = false
        if lost then
            lost.removed = true
            assert(game.tick() == nil and fire.hits == 0)
            lost.removed = false
        else
            for i = 2, total do
                assert(game.tick() == (i < total and 0.4 or nil) and fire.hits == i - 1)
                game.now = game.now + 0.4
            end
            assert(created == total)
        end
        for id = 1, created do assert(released[id], "multicast particle leak") end
    end
    cast(1, 50, nil, 3)
    cast(1, 51, 100, 2)
    cast(2, 26, 51, 1)
    cast(2, 26, 50, 2)
    cast(2, 25, nil, 3)
    cast(2, 25, nil, 3, nil, stale)
    for _, lost in ipairs({caster, fire, target}) do cast(1, 0, nil, 3, lost) end
end

local failures = {}
for _, test in ipairs({shields, necromancy, statues, bounty, frostArmor, staleAuras, wardPulse, multicastAura, support, temporaryHealth, multicast}) do
    local ok, err = pcall(test)
    if not ok then failures[#failures + 1] = err end
end
assert(#failures == 0, table.concat(failures, "\n"))
print("combat guards: shields, summons, statues, bounty, armor, auras, wards, support, temporary health and multicast passed")
