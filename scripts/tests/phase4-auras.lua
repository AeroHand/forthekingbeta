-- Lua 5.3+. From the repository root: lua scripts/tests/phase4-auras.lua
local root = "game/dota_addons/wangzhetest/scripts/"
package.path = root .. "vscripts/?.lua;" .. package.path

function class(t) return t or {} end
function IsServer() return true end
function IsValidEntity(e) return e ~= nil and not e.removed end

DOTA_TEAM_GOODGUYS, DOTA_TEAM_BADGUYS = 2, 3
DOTA_UNIT_ORDER_ATTACK_MOVE = 4
DOTA_GAMERULES_STATE_POST_GAME = 11
local simTime = 10
local scheduledThinks = {}
GameRules = {
    State_Get = function() return 10 end,
    GetGameTime = function() return simTime end,
    IsGamePaused = function() return false end,
    GetGameModeEntity = function(self) return self end,
    SetContextThink = function(_, name, fn, delay)
        scheduledThinks[#scheduledThinks + 1] = { name = name, fn = fn, delay = delay, at = simTime + delay }
    end,
}
function DoUniqueString(prefix) return prefix end
function Vector(x, y, z)
    return setmetatable({ x = x, y = y, z = z }, {
        __add = function(a, b) return Vector(a.x + b.x, a.y + b.y, a.z + b.z) end,
    })
end
function RandomVector() return Vector(0, 0, 0) end
function FindClearSpaceForUnit(u, p) u.origin = p end
function ExecuteOrderFromTable(o) o._executed = true end
function EmitGlobalSound() end
AandDSystemTable = {}
PlayerS = {}

require("systems/unit_abilities")
require("systems/armor_resistance")
local OwnerArmaments = require("systems/owner_armaments")
local armaments = require("abilities/armaments")
require("modifiers/modifier_boss_levelup_aura")
local raceQ = require("abilities/race_q")
local Deployment = require("systems/round_deployment")
require("systems/unit_spawn")

local function makeUnit(idx, name, owner, team, ranged)
    local u = {
        idx = idx,
        name = name,
        owner = owner == nil and -1 or owner,
        team = team or DOTA_TEAM_GOODGUYS,
        ranged = ranged == true,
        alive = true,
        attackImmune = false,
        baseMaxHp = 100,
        maxHp = 100,
        hp = 100,
        ctx = {},
        mods = {},
        abilities = {},
        modCalls = 0,
        ownerCalls = 0,
        added = {},
        immediateMaxHp = false,
    }
    function u:entindex() return self.idx end
    function u:GetUnitName() return self.name end
    function u:GetPlayerOwnerID() self.ownerCalls = self.ownerCalls + 1; return self.owner end
    function u:GetTeamNumber() return self.team end
    function u:GetAbsOrigin() return self.origin or Vector(0, 0, 0) end
    function u:IsAlive() return self.alive and not self.removed end
    function u:IsNull() return self.removed == true end
    function u:IsRangedAttacker() return self.ranged end
    function u:IsAttackImmune() return self.attackImmune end
    function u:GetBaseMaxHealth() return self.baseMaxHp end
    function u:SetBaseMaxHealth(v)
        if self.immediateMaxHp then
            self.maxHp = self.maxHp + (v - self.baseMaxHp)
        end
        self.baseMaxHp = v
    end
    function u:GetMaxHealth() return self.maxHp end
    function u:SetMaxHealth(v)
        self.maxHp = v
        if self.hp > v then self.hp = v end
    end
    function u:GetHealth() return self.hp end
    function u:SetHealth(v) self.hp = v end
    function u:SetBaseDamageMin(v) self.dmgMin = v end
    function u:SetBaseDamageMax(v) self.dmgMax = v end
    function u:GetContext(k) return self.ctx[k] end
    function u:SetContextNum(k, v) self.ctx[k] = v end
    function u:SetOwner(h) self.ownerHero = h end
    function u:SetContextThink(name, fn, delay)
        scheduledThinks[#scheduledThinks + 1] = { name = name, fn = fn, delay = delay, at = simTime + delay, owner = self }
    end
    function u:HasModifier(modName) self.modCalls = self.modCalls + 1; return self.mods[modName] ~= nil end
    function u:FindModifierByName(modName) return self.mods[modName] end
    function u:RemoveModifierByName(modName)
        local m = self.mods[modName]
        self.mods[modName] = nil
        if m and m.OnDestroy then m:OnDestroy() end
    end
    function u:AddNewModifier(caster, ab, modName)
        local mod = {
            GetCaster = function() return caster end,
            GetAbility = function() return ab end,
            GetParent = function() return self end,
            SetHasCustomTransmitterData = function() end,
            SetStackCount = function(m, v) m.stacks = v end,
            GetStackCount = function(m) return m.stacks or 0 end,
            SendBuffRefreshToClients = function() end,
            IsNull = function() return false end,
            ForceRefresh = function(m) if m.OnRefresh then m:OnRefresh() end end,
        }
        if modName == "modifier_boss_levelup_aura_buff" then
            setmetatable(mod, { __index = modifier_boss_levelup_aura_buff })
        end
        self.mods[modName] = mod
        if mod.OnCreated then mod:OnCreated() end
        return mod
    end
    function u:AddAbility(abName)
        local ab = {
            name = abName,
            level = 0,
            SetLevel = function(self, l) self.level = l end,
            ApplyDataDrivenModifier = function(self, caster, target, modName)
                target.mods[modName] = { GetCaster = function() return caster end, GetAbility = function() return self end }
            end,
        }
        self.abilities[abName] = ab
        self.added[#self.added + 1] = abName
        if abName == "kexuanmajia" then
            self.mods.modifier_kexuanmajia = { GetCaster = function() return self end, GetAbility = function() return ab end }
        end
        return ab
    end
    function u:RemoveAbility(abName) self.abilities[abName] = nil end
    function u:FindAbilityByName(abName) return self.abilities[abName] end
    function u:HasAbility(abName) return self.abilities[abName] ~= nil end
    function u:GetItemInSlot(slot) return self.slots and self.slots[slot] or nil end
    return u
end

local function makeItem(name)
    local item = { name = name }
    function item:GetName() return self.name end
    function item:ApplyDataDrivenModifier(caster, target, modName)
        target.mods[modName] = {
            GetCaster = function() return caster end,
            GetAbility = function() return self end,
        }
    end
    return item
end

local function makeNonReplacingItem(name)
    local item = { name = name }
    function item:GetName() return self.name end
    function item:ApplyDataDrivenModifier(caster, target, modName)
        if not target.mods[modName] then
            target.mods[modName] = {
                GetCaster = function() return caster end,
                GetAbility = function() return self end,
            }
        end
    end
    return item
end

-- 1. Event-driven KingLevelupAura + hot-reload EnsureAll post-linger reattach
local function testKingLevelupAura()
    AandDSystemTable = {}
    OwnerArmaments:Reset()
    scheduledThinks = {}
    simTime = 10
    king_left = makeUnit(1, "npc_king_left_LC", -1, DOTA_TEAM_GOODGUYS)
    king_right = makeUnit(2, "npc_king_right_LC", -1, DOTA_TEAM_BADGUYS)

    local plain = makeUnit(3, "npc_unit_Q1_10_BZ", 0, DOTA_TEAM_GOODGUYS)
    KingLevelupAura:AttachIfEligible(plain, "npc_unit_Q1_10_BZ")
    assert(plain.modCalls == 0 and not plain.mods.modifier_boss_levelup_aura_buff)

    local guardL = makeUnit(4, "npc_unit_huweidui_left_BZ", -1, DOTA_TEAM_GOODGUYS)
    local genR = makeUnit(5, "npc_general_1_LH", 3, DOTA_TEAM_BADGUYS)
    KingLevelupAura:AttachIfEligible(guardL, guardL.name)
    KingLevelupAura:AttachIfEligible(genR, genR.name)
    assert(guardL.mods.modifier_boss_levelup_aura_buff:GetCaster() == king_left)
    assert(genR.mods.modifier_boss_levelup_aura_buff:GetCaster() == king_right)

    -- Hot-reload EnsureAll replaces legacy aura-child buffs immediately AND schedules 0.6s reattach sweep
    local legacyGuardMod = {
        legacy = true,
        GetCaster = function() return king_left end,
        GetAbility = function() return nil end,
    }
    king_left:AddNewModifier(king_left, nil, "modifier_boss_levelup_aura", {})
    king_left.mods.modifier_boss_levelup_aura_buff = { legacy = true, GetCaster = function() return king_left end }
    guardL.mods.modifier_boss_levelup_aura_buff = legacyGuardMod
    AandDSystemTable[4] = { Unit = guardL }
    AandDSystemTable[3] = { Unit = plain }
    KingLevelupAura:EnsureAll()
    assert(not king_left.mods.modifier_boss_levelup_aura)
    assert(not king_left.mods.modifier_boss_levelup_aura_buff.legacy)
    assert(not guardL.mods.modifier_boss_levelup_aura_buff.legacy)
    assert(king_left.mods.modifier_boss_levelup_aura_buff:GetCaster() == king_left)
    assert(king_right.mods.modifier_boss_levelup_aura_buff:GetCaster() == king_right)
    assert(guardL.mods.modifier_boss_levelup_aura_buff:GetCaster() == king_left)
    assert(not plain.mods.modifier_boss_levelup_aura_buff)

    -- Verify scheduled 0.6s KingLevelupAuraReattach re-attaches if a lingering aura destroyed the buff
    local reattach
    for _, t in ipairs(scheduledThinks) do
        if t.name:match("^KingLevelupAuraReattach") then
            reattach = t
        end
    end
    assert(reattach and math.abs(reattach.delay - 0.6) < 1e-6)
    king_left.mods.modifier_boss_levelup_aura_buff = nil
    guardL.mods.modifier_boss_levelup_aura_buff = nil
    simTime = simTime + 0.6
    assert(reattach.fn() == nil)
    assert(king_left.mods.modifier_boss_levelup_aura_buff:GetCaster() == king_left)
    assert(guardL.mods.modifier_boss_levelup_aura_buff:GetCaster() == king_left)
end

-- 2. Spec P1-1: Guard spawn sets wave base health BEFORE KingLevelupAura attaches
local function testGuardSpawnHealthOrder()
    local prevCreate = CreateUnitByName
    local ok, err = pcall(function()
        for _, immediate in ipairs({ false, true }) do
            AandDSystemTable = {}
            OwnerArmaments:Reset()
            scheduledThinks = {}
            king_left = makeUnit(1, "npc_king_left_LC", -1, DOTA_TEAM_GOODGUYS)
            king_right = makeUnit(2, "npc_king_right_LC", -1, DOTA_TEAM_BADGUYS)
            king_left:SetContextNum("healthlevel", 2, 0)
            king_right:SetContextNum("healthlevel", 0, 0)
            local nextIdx = 100
            local leftGuards = {}
            CreateUnitByName = function(name)
                nextIdx = nextIdx + 1
                local g = makeUnit(nextIdx, name, -1,
                    name == "npc_unit_huweidui_left_BZ" and DOTA_TEAM_GOODGUYS or DOTA_TEAM_BADGUYS)
                g.immediateMaxHp = immediate
                if name == "npc_unit_huweidui_left_BZ" then
                    leftGuards[#leftGuards + 1] = g
                end
                return g
            end
            Deployment.guards(5)
            local g = assert(leftGuards[1])
            assert(g.baseMaxHp == 220 and g.maxHp == 220 and g.hp == 220,
                ("immediate=%s expected 220/220/220, got %s/%s/%s"):format(
                    tostring(immediate), tostring(g.baseMaxHp), tostring(g.maxHp), tostring(g.hp)))
            king_left:SetContextNum("healthlevel", 3, 0)
            KingLevelupAura:Sync(king_left)
            assert(g.baseMaxHp == 255 and g.maxHp == 255 and g.hp == 255,
                ("immediate=%s after sync expected 255/255/255, got %s/%s/%s"):format(
                    tostring(immediate), tostring(g.baseMaxHp), tostring(g.maxHp), tostring(g.hp)))
        end
    end)
    CreateUnitByName = prevCreate
    if not ok then error(err, 0) end
end

-- 3. Event-driven OwnerArmaments + Unregister edge cases + ATTACK_IMMUNE + HireUnit + item_armament_25
local function testOwnerArmaments()
    AandDSystemTable = {}
    PlayerS = {}
    OwnerArmaments:Reset()
    scheduledThinks = {}
    local notedArm24 = 0
    local prevCombat = CombatSystem
    local prevCreate = CreateUnitByName
    local prevCalc = PlayerCalc
    local prevRes = PlayerResource
    local prevEntities = Entities
    CombatSystem = { NoteArmament24 = function() notedArm24 = notedArm24 + 1 end }
    local ok, err = pcall(function()
        local hero0 = makeUnit(10, "hero0", 0, DOTA_TEAM_GOODGUYS)
        local hero1 = makeUnit(11, "hero1", 1, DOTA_TEAM_GOODGUYS)
        local ownMelee = makeUnit(12, "npc_unit_Q1_10_BZ", 0, DOTA_TEAM_GOODGUYS, false)
        local ownRanged = makeUnit(13, "npc_unit_W1_10_PS", 0, DOTA_TEAM_GOODGUYS, true)
        local mateUnit = makeUnit(14, "npc_unit_Q1_10_BZ", 1, DOTA_TEAM_GOODGUYS, false)
        local ownImmune = makeUnit(15, "npc_unit_Q1_10_BZ", 0, DOTA_TEAM_GOODGUYS, false)
        ownImmune.attackImmune = true
        local ownWaiting = makeUnit(16, "npc_hire_1_BS", 0, DOTA_TEAM_GOODGUYS, false)
        ownWaiting:AddAbility("kexuanmajia")
        local neutralUnit = makeUnit(17, "npc_unit_Q1_10_BZ", -1, DOTA_TEAM_GOODGUYS, false)
        local deadOwn = makeUnit(18, "npc_unit_Q1_10_BZ", 0, DOTA_TEAM_GOODGUYS, false)
        deadOwn.alive = false
        AandDSystemTable = {
            [12] = { Unit = ownMelee },
            [13] = { Unit = ownRanged },
            [14] = { Unit = mateUnit },
            [15] = { Unit = ownImmune },
            [16] = { Unit = ownWaiting },
            [17] = { Unit = neutralUnit },
            [18] = { Unit = deadOwn },
        }

        -- Fast exit when _activeCount == 0 (0 GetPlayerOwnerID calls)
        OwnerArmaments:ApplyToUnit(ownMelee)
        assert(ownMelee.ownerCalls == 0)

        -- item_armament_4 registers via Mode 3 and buffs only eligible alive owner units
        local item4v1 = makeItem("item_armament_4")
        armaments.item_armament_4({ Mode = 3, caster = hero0, ability = item4v1 })
        assert(ownMelee.mods.modifier_armament_4_buff:GetAbility() == item4v1)
        assert(ownRanged.mods.modifier_armament_4_buff:GetAbility() == item4v1)
        assert(not mateUnit.mods.modifier_armament_4_buff)
        assert(not ownImmune.mods.modifier_armament_4_buff)
        assert(not ownWaiting.mods.modifier_armament_4_buff)
        assert(not deadOwn.mods.modifier_armament_4_buff)

        -- Newly spawned units respect attackImmune and kexuanmajia
        local newOwn = makeUnit(19, "npc_unit_Q1_10_BZ", 0, DOTA_TEAM_GOODGUYS, false)
        OwnerArmaments:ApplyToUnit(newOwn)
        assert(newOwn.mods.modifier_armament_4_buff:GetAbility() == item4v1)
        local newImmune = makeUnit(20, "npc_unit_Q1_10_BZ", 0, DOTA_TEAM_GOODGUYS, false)
        newImmune.attackImmune = true
        OwnerArmaments:ApplyToUnit(newImmune)
        assert(not newImmune.mods.modifier_armament_4_buff)

        -- RemoveFromUnit strips owner buffs (e.g., jn_G3_11 reflection illusion) without touching teammates
        mateUnit.mods.modifier_armament_4_buff = { GetAbility = function() return item4v1 end }
        OwnerArmaments:RemoveFromUnit(newOwn)
        assert(not newOwn.mods.modifier_armament_4_buff and mateUnit.mods.modifier_armament_4_buff)
        mateUnit.mods.modifier_armament_4_buff = nil

        -- Same-frame upgrade race A with NON-REPLACING ApplyDataDrivenModifier:
        -- v2 Register removes stale v1 modifier first so GetAbility() immediately equals v2;
        -- v1 Unregister exits early without touching units.
        local item4v2 = makeNonReplacingItem("item_armament_4_level2")
        armaments.item_armament_4({ Mode = 3, caster = hero0, ability = item4v2 })
        item4v1.removed = true
        armaments.item_armament_4({ Mode = 4, caster = hero0, ability = item4v1 })
        assert(ownMelee.mods.modifier_armament_4_buff:GetAbility() == item4v2)
        local postRace = makeUnit(21, "npc_unit_Q1_10_BZ", 0, DOTA_TEAM_GOODGUYS, false)
        OwnerArmaments:ApplyToUnit(postRace)
        assert(postRace.mods.modifier_armament_4_buff:GetAbility() == item4v2)

        -- Unregister safety edge cases (must not crash or strip other players/neutrals/dead units)
        local invalidHero = { removed = true }
        local untrackedItem = makeItem("item_armament_4")
        local neutralHero = makeUnit(22, "neutral", -1, DOTA_TEAM_GOODGUYS)
        neutralUnit.mods.modifier_armament_4_buff = { GetCaster = function() return neutralHero end, GetAbility = function() return untrackedItem end }
        deadOwn.mods.modifier_armament_4_buff = { GetCaster = function() return hero0 end, GetAbility = function() return item4v2 end }
        armaments.item_armament_4({ Mode = 4, caster = invalidHero, ability = nil })
        armaments.item_armament_4({ Mode = 4, caster = invalidHero, ability = untrackedItem })
        armaments.item_armament_4({ Mode = 4, caster = neutralHero, ability = untrackedItem })
        assert(ownMelee.mods.modifier_armament_4_buff:GetAbility() == item4v2)
        assert(neutralUnit.mods.modifier_armament_4_buff)
        assert(deadOwn.mods.modifier_armament_4_buff)
        neutralUnit.mods.modifier_armament_4_buff = nil
        deadOwn.mods.modifier_armament_4_buff = nil

        -- item == nil with live cur.item still in hero0.slots[0] keeps cur & buff
        hero0.slots = { [0] = item4v2 }
        armaments.item_armament_4({ Mode = 4, caster = hero0, ability = nil })
        assert(ownMelee.mods.modifier_armament_4_buff:GetAbility() == item4v2)
        assert(OwnerArmaments._activeCount == 1)

        -- item == nil with removed cur.item clears cur, decrements _activeCount to 0, and strips buff
        item4v2.removed = true
        hero0.slots = {}
        armaments.item_armament_4({ Mode = 4, caster = hero0, ability = nil })
        assert(not ownMelee.mods.modifier_armament_4_buff and not ownRanged.mods.modifier_armament_4_buff)
        assert(OwnerArmaments._activeCount == 0)

        -- Upgrade race B: Destroy BEFORE Create
        local item4v3 = makeItem("item_armament_4_level3")
        armaments.item_armament_4({ Mode = 3, caster = hero0, ability = item4v3 })
        assert(ownMelee.mods.modifier_armament_4_buff:GetAbility() == item4v3)
        armaments.item_armament_4({ Mode = 4, caster = hero0, ability = item4v3 })
        assert(not ownMelee.mods.modifier_armament_4_buff and OwnerArmaments._activeCount == 0)

        -- ApplyToUnit prunes stale entry.item and resets _activeCount to 0
        local item4stale = makeItem("item_armament_4")
        armaments.item_armament_4({ Mode = 3, caster = hero0, ability = item4stale })
        assert(OwnerArmaments._activeCount == 1)
        item4stale.removed = true
        local probe = makeUnit(23, "npc_unit_Q1_10_BZ", 0, DOTA_TEAM_GOODGUYS, false)
        OwnerArmaments:ApplyToUnit(probe)
        assert(OwnerArmaments._activeCount == 0 and not probe.mods.modifier_armament_4_buff)

        -- item_armament_19 respects rangedOnly
        local item19 = makeItem("item_armament_19")
        armaments.item_armament_19({ Mode = 3, caster = hero0, ability = item19 })
        assert(not ownMelee.mods.modifier_armament_19_buff)
        assert(ownRanged.mods.modifier_armament_19_buff:GetAbility() == item19)

        -- HireUnit applies kexuanmajia BEFORE CreateAandDSystem (0 buffs while waiting),
        -- then deployHires removes kexuanmajia and applies active owner buffs immediately.
        PlayerCalc = { GetPlayerPositionByID = function(_, pid) return pid == 0 and 1 or 2 end }
        PlayerResource = { GetTeam = function() return DOTA_TEAM_GOODGUYS end }
        Entities = {
            FindByName = function() return { GetAbsOrigin = function() return Vector(0, 0, 0) end } end,
            FindAllByClassnameWithin = function() return {} end,
        }
        local hireIdx = 50
        CreateUnitByName = function(name)
            hireIdx = hireIdx + 1
            return makeUnit(hireIdx, name, 0, DOTA_TEAM_GOODGUYS, false)
        end
        PlayerS = { [1] = { Hero = hero0, NewHire = {} }, [2] = { Hero = hero1, NewHire = {} } }
        local hired = assert(UnitManager:HireUnit(0, "item_hire_1", 1))
        assert(hired:HasModifier("modifier_kexuanmajia") and not hired.mods.modifier_armament_19_buff)
        OwnerArmaments:Reset()
        local item4h = makeItem("item_armament_4")
        armaments.item_armament_4({ Mode = 3, caster = hero0, ability = item4h })
        local hired4 = assert(UnitManager:HireUnit(0, "item_hire_1", 1))
        assert(hired4:HasModifier("modifier_kexuanmajia") and not hired4.mods.modifier_armament_4_buff)
        scheduledThinks = {}
        Deployment.forPlayer(1, 0, Vector(-4000, 0, 0))
        PlayerS[1].NewHire = { hired4 }
        simTime = simTime + 1
        assert(scheduledThinks[1] and scheduledThinks[1].fn() == nil)
        assert(not hired4:HasAbility("kexuanmajia") and not hired4:HasModifier("modifier_kexuanmajia"))
        assert(hired4.mods.modifier_armament_4_buff:GetAbility() == item4h)

        -- item_armament_24 notifies CombatSystem:NoteArmament24
        local item24 = makeItem("item_armament_24_level2")
        armaments.item_armament_24({ Mode = 3, caster = hero1, ability = item24 })
        assert(notedArm24 == 1 and mateUnit.mods.modifier_armament_24_buff:GetAbility() == item24)

        -- RebuildFromHeroes recovers equipped items across PlayerS[1..8].Hero slots 0..5,
        -- including single-tier item_armament_25 (and ignoring invalid item_armament_25_level2)
        ownMelee.mods, ownRanged.mods, mateUnit.mods = {}, {}, {}
        local item25 = makeItem("item_armament_25")
        local item25Bad = makeItem("item_armament_25_level2")
        hero0.slots = { [2] = item19, [3] = item25 }
        hero1.slots = { [4] = item25Bad, [5] = item24 }
        PlayerS = { [1] = { Hero = hero0 }, [2] = { Hero = hero1 } }
        OwnerArmaments:RebuildFromHeroes()
        assert(notedArm24 == 2)
        assert(not ownMelee.mods.modifier_armament_19_buff and ownRanged.mods.modifier_armament_19_buff:GetAbility() == item19)
        assert(ownMelee.mods.modifier_armament_25_buff:GetAbility() == item25)
        assert(not mateUnit.mods.modifier_armament_25_buff)
        assert(mateUnit.mods.modifier_armament_24_buff:GetAbility() == item24)
    end)
    CombatSystem = prevCombat
    CreateUnitByName = prevCreate
    PlayerCalc = prevCalc
    PlayerResource = prevRes
    Entities = prevEntities
    if not ok then error(err, 0) end
end

-- 3. Guard jn_hwd_shanbi dynamic assignment via config/round.lua guardAbilities
local function testGuardEvasionAndUnitName()
    AandDSystemTable = {}
    OwnerArmaments:Reset()
    king_left = makeUnit(1, "npc_king_left_LC", -1, DOTA_TEAM_GOODGUYS)
    king_right = makeUnit(2, "npc_king_right_LC", -1, DOTA_TEAM_BADGUYS)
    local guardL = makeUnit(20, "npc_unit_huweidui_left_BZ", -1, DOTA_TEAM_GOODGUYS)
    local guardR = makeUnit(21, "npc_unit_huweidui_right_BZ", -1, DOTA_TEAM_BADGUYS)
    local plain = makeUnit(22, "npc_unit_Q1_10_BZ", 0, DOTA_TEAM_GOODGUYS)
    CreateAandDSystem(guardL, "B", "Z", "npc_unit_huweidui_left_BZ")
    CreateAandDSystem(guardR, "B", "Z", "npc_unit_huweidui_right_BZ")
    CreateAandDSystem(plain, "B", "Z", "npc_unit_Q1_10_BZ")
    assert(guardL:HasAbility("jn_hwd_shanbi") and guardL.abilities.jn_hwd_shanbi.level == 1)
    assert(guardR:HasAbility("jn_hwd_shanbi") and guardR.abilities.jn_hwd_shanbi.level == 1)
    assert(guardL.mods.modifier_boss_levelup_aura_buff and guardR.mods.modifier_boss_levelup_aura_buff)
    assert(not plain:HasAbility("jn_hwd_shanbi") and not plain.mods.modifier_boss_levelup_aura_buff)
end

-- 4. jn_Q2_20b elseif dispatch + per-item armaments.kv contract + reverted Q2/R7 Aura_Flags
local function testQ2AndArmamentsKVContract()
    local qSrc = makeUnit(30, "npc_unit_Q2_20_BZ", 0, DOTA_TEAM_GOODGUYS)
    local qAb = qSrc:AddAbility("jn_Q2_20b")
    local dst = makeUnit(31, "npc_unit_Q2_1a_BZ", 0, DOTA_TEAM_GOODGUYS)
    local nameReads = 0
    function dst:GetUnitName() nameReads = nameReads + 1; return self.name end
    raceQ.jn_Q2_20b({
        caster = qSrc, target = dst, ability = qAb,
        Name1 = "npc_unit_Q2_1a_BZ", Name2 = "npc_unit_Q2_1a_BZ",
        Name3 = "n3", Name4 = "n4", Name5 = "n5",
    })
    assert(nameReads == 1 and dst.mods.modifier_jn_Q2_20b_buff1 and not dst.mods.modifier_jn_Q2_20b_buff2)

    local f = assert(io.open(root .. "npc/kv/items/armaments.kv", "rb"))
    local kv = f:read("*a"):gsub("//[^\n]*", "")
    f:close()
    local bodyByName = {}
    local itemsRoot = assert(kv:match('"DOTAAbilities"%s*(%b{})')):sub(2, -2)
    for name, body in itemsRoot:gmatch('"([%w_]+)"%s*(%b{})') do
        bodyByName[name] = body
    end
    local families = {
        { id = 4, maxLv = 3 }, { id = 16, maxLv = 3 }, { id = 19, maxLv = 3 }, { id = 23, maxLv = 3 },
        { id = 24, maxLv = 3 }, { id = 25, maxLv = 1 }, { id = 26, maxLv = 3 }, { id = 33, maxLv = 3 },
    }
    for _, fam in ipairs(families) do
        local auraMod = '"modifier_armament_' .. fam.id .. '_aura"'
        for lv = 1, fam.maxLv do
            local itemName = "item_armament_" .. fam.id .. (lv == 1 and "" or ("_level" .. lv))
            local body = assert(bodyByName[itemName], "missing item in armaments.kv: " .. itemName)
            assert(not body:find(auraMod, 1, true), itemName .. " still has " .. auraMod)
            local passiveMod = "modifier_armament_" .. fam.id .. (lv == 1 and "" or ("_level" .. lv))
            local mod = assert(body:match('"' .. passiveMod .. '"%s*(%b{})'), itemName .. " missing base modifier " .. passiveMod)
            assert(mod:find('"Passive"%s+"1"'), itemName .. " base modifier must be Passive 1")
            assert(not mod:find('"Aura"%s+'), itemName .. " base modifier must not define Aura")
            local onCreated = assert(mod:match('"OnCreated"%s*(%b{})'), itemName .. " missing OnCreated")
            local onDestroy = assert(mod:match('"OnDestroy"%s*(%b{})'), itemName .. " missing OnDestroy")
            assert(onCreated:find('"Mode"%s+"3"'), itemName .. " OnCreated must pass Mode 3")
            assert(onDestroy:find('"Mode"%s+"4"'), itemName .. " OnDestroy must pass Mode 4")
        end
    end

    local fq = assert(io.open(root .. "npc/kv/abilities/race_q.kv", "rb"))
    local kvQ = fq:read("*a")
    fq:close()
    local q2Mod = assert(kvQ:match('"modifier_jn_Q2_20b"%s*(%b{})'))
    assert(not q2Mod:find('"Aura_Flags"', 1, true), "modifier_jn_Q2_20b must not define Aura_Flags")

    local fr = assert(io.open(root .. "npc/kv/abilities/race_r.kv", "rb"))
    local kvR = fr:read("*a")
    fr:close()
    local r7Mod = assert(kvR:match('"modifier_jn_R7_10"%s*(%b{})'))
    assert(r7Mod:find('"Aura_Flags"%s+"DOTA_UNIT_TARGET_FLAG_NONE"'),
        "modifier_jn_R7_10 must use DOTA_UNIT_TARGET_FLAG_NONE")
end

local failures = {}
for _, fn in ipairs({ testKingLevelupAura, testGuardSpawnHealthOrder, testOwnerArmaments, testGuardEvasionAndUnitName, testQ2AndArmamentsKVContract }) do
    local ok, err = pcall(fn)
    if not ok then failures[#failures + 1] = err end
end
assert(#failures == 0, table.concat(failures, "\n"))
print("PASS phase4 auras: event-driven king/owner buffs, guard HP order, linger reattach, Unregister edges, attack-immune parity, HireUnit and KV contracts")
