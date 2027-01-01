-- Lua 5.3+. From the repository root: lua scripts/tests/phase5-isolation-auras.lua
local root = "game/dota_addons/wangzhetest/scripts/"
local vscripts = root .. "vscripts/"
package.path = vscripts .. "?.lua;" .. package.path

function class(t) return t or {} end
function IsServer() return true end
function IsValidEntity(e) return e ~= nil and not e.removed end
function EmitGlobalSound() end
function DoUniqueString(prefix) return prefix end
function Vector(x, y, z)
    return setmetatable({ x = x, y = y, z = z }, {
        __add = function(a, b) return Vector(a.x + b.x, a.y + b.y, a.z + b.z) end,
    })
end
function RandomVector() return Vector(0, 0, 0) end
function FindClearSpaceForUnit(u, p) u.origin = p end
function ExecuteOrderFromTable(o) o._executed = true end

DOTA_TEAM_GOODGUYS, DOTA_TEAM_BADGUYS = 2, 3
DOTA_UNIT_ORDER_ATTACK_MOVE = 4
DOTA_GAMERULES_STATE_POST_GAME = 11
DAMAGE_TYPE_PHYSICAL, DAMAGE_TYPE_MAGICAL, DAMAGE_TYPE_PURE = 1, 2, 4
MODIFIER_STATE_INVULNERABLE = 7
UF_SUCCESS = 0
DOTA_UNIT_TARGET_TEAM_ENEMY = 2
DOTA_UNIT_TARGET_HERO, DOTA_UNIT_TARGET_BASIC, DOTA_UNIT_TARGET_BUILDING = 1, 18, 4
DOTA_UNIT_TARGET_FLAG_NOT_ATTACK_IMMUNE = 16384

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

AandDSystemTable = {}
PlayerS = {}
PlayerResource = {
    GetTeam = function(_, pid) return pid < 4 and DOTA_TEAM_GOODGUYS or DOTA_TEAM_BADGUYS end,
    IsValidPlayer = function() return false end,
}
PlayerCalc = {
    GetPlayerPositionByID = function(_, pid) return pid == 0 and 1 or (pid == 1 and 2 or 5) end,
}
Entities = {
    FindByName = function() return { GetAbsOrigin = function() return Vector(0, 0, 0) end } end,
    FindAllByClassnameWithin = function() return {} end,
}

require("modifiers/modifier_facility_invulnerable")
require("systems/unit_abilities")
require("systems/armor_resistance")
require("systems/unit_spawn")
local Deployment = require("systems/round_deployment")
local GlobalUnitAuras = require("systems/global_unit_auras")
local raceQ = require("abilities/race_q")
local raceR = require("abilities/race_r")
local common = require("abilities/common")
require("systems/damage")
local combat = require("systems/combat_system")

local function makeUnit(idx, name, owner, team, opts)
    opts = opts or {}
    local u = {
        idx = idx,
        name = name,
        owner = owner == nil and -1 or owner,
        team = team or DOTA_TEAM_GOODGUYS,
        alive = opts.alive ~= false,
        flying = opts.flying == true,
        attackImmune = opts.attackImmune == true,
        ranged = opts.ranged == true,
        hp = 100,
        mods = {},
        abilities = {},
        contexts = {},
        ownerCalls = 0,
        teamCalls = 0,
        nameCalls = 0,
        flyCalls = 0,
    }
    function u:entindex() return self.idx end
    function u:GetUnitName() self.nameCalls = self.nameCalls + 1; return self.name end
    function u:GetPlayerOwnerID() self.ownerCalls = self.ownerCalls + 1; return self.owner end
    function u:GetTeamNumber() self.teamCalls = self.teamCalls + 1; return self.team end
    function u:GetAbsOrigin() return self.origin or Vector(0, 0, 0) end
    function u:GetOrigin() return self.origin or Vector(0, 0, 0) end
    function u:IsAlive() return self.alive and not self.removed end
    function u:IsNull() return self.removed == true end
    function u:IsAttackImmune() return self.attackImmune end
    function u:IsRangedAttacker() return self.ranged end
    function u:HasFlyMovementCapability() self.flyCalls = self.flyCalls + 1; return self.flying end
    function u:SetOwner(h) self.ownerHero = h end
    function u:GetContext(k) return self.contexts[k] end
    function u:SetContextNum(k, v) self.contexts[k] = v end
    function u:GetHealthPercent() return 50 end
    function u:Heal(amt) self.healed = (self.healed or 0) + amt end
    function u:SetContextThink(name, fn, delay)
        scheduledThinks[#scheduledThinks + 1] = { name = name, fn = fn, delay = delay }
    end
    function u:HasModifier(modName) return self.mods[modName] ~= nil end
    function u:FindModifierByName(modName) return self.mods[modName] end
    function u:RemoveModifierByName(modName) self.mods[modName] = nil end
    function u:AddNewModifier(caster, ab, modName)
        self.mods[modName] = { GetCaster = function() return caster end, GetAbility = function() return ab end }
        return self.mods[modName]
    end
    function u:AddAbility(abName)
        local ab = {
            name = abName,
            level = 0,
            SetLevel = function(self, lv) self.level = lv end,
            GetLevel = function(self) return self.level end,
            ApplyDataDrivenModifier = function(self, caster, target, modName)
                target.mods[modName] = { GetCaster = function() return caster end, GetAbility = function() return self end }
            end,
        }
        self.abilities[abName] = ab
        if abName == "kexuanmajia" then
            self.mods.modifier_kexuanmajia = { GetCaster = function() return self end, GetAbility = function() return ab end }
        end
        return ab
    end
    function u:RemoveAbility(abName) self.abilities[abName] = nil end
    function u:FindAbilityByName(abName) return self.abilities[abName] end
    function u:HasAbility(abName) return self.abilities[abName] ~= nil end
    function u:GetModifierCount() return 0 end
    function u:GetModifierNameByIndex() return nil end
    return u
end

local function readFile(relPath)
    local f = assert(io.open(relPath, "rb"))
    local s = f:read("*a")
    f:close()
    return s
end

-- Part 1: Root engine-level non-combat isolation
local function testFacilityIsolation()
    assert(modifier_facility_invulnerable:IsHidden() == true)
    assert(modifier_facility_invulnerable:IsPurgable() == false)
    assert(modifier_facility_invulnerable:IsDebuff() == false)
    assert(modifier_facility_invulnerable:RemoveOnDeath() == false)
    assert(modifier_facility_invulnerable:CheckState()[MODIFIER_STATE_INVULNERABLE] == true)

    -- Server/client LinkLuaModifier parity for modifier_facility_invulnerable
    local srv = readFile(vscripts .. "addon_game_mode.lua")
    local cli = readFile(vscripts .. "addon_game_mode_client.lua")
    local linkLine = 'LinkLuaModifier("modifier_facility_invulnerable", "modifiers/modifier_facility_invulnerable", LUA_MODIFIER_MOTION_NONE)'
    assert(srv:find(linkLine, 1, true) and cli:find(linkLine, 1, true))

    -- UnitManager:CreateUnitByName attaches modifier_facility_invulnerable ONLY to facilityUnits
    local prevCreate = CreateUnitByName
    local ok, err = pcall(function()
        local hero0 = makeUnit(1, "hero0", 0, DOTA_TEAM_GOODGUYS)
        PlayerS = { [1] = { Hero = hero0, NewHire = {} } }
        local nextId = 10
        CreateUnitByName = function(name)
            nextId = nextId + 1
            return makeUnit(nextId, name, 0, DOTA_TEAM_GOODGUYS)
        end

        local facilities = {
            "npc_dummy_build_base", "npc_dummy_lib", "npc_dummy_pig", "npc_dummy_gushoubei",
            "npc_dummy_banner", "npc_unit_R8_00_RT", "npc_unit_R8_10_RT", "npc_unit_Q3_2z",
        }
        for _, name in ipairs(facilities) do
            local u = assert(UnitManager:CreateUnitByName(name, Vector(0, 0, 0), false, 0, DOTA_TEAM_GOODGUYS))
            assert(u:HasModifier("modifier_facility_invulnerable"), name .. " missing modifier_facility_invulnerable")
        end

        local nonFacilities = {
            "npc_unit_Q1_10_BZ", "npc_dummy_portal", "npc_dummy_farmer",
            "npc_unit_G2_1b_MC", "npc_unit_F3_11a_BB",
        }
        for _, name in ipairs(nonFacilities) do
            local u = assert(UnitManager:CreateUnitByName(name, Vector(0, 0, 0), false, 0, DOTA_TEAM_GOODGUYS))
            assert(not u:HasModifier("modifier_facility_invulnerable"), name .. " must NOT get modifier_facility_invulnerable")
        end

        -- HireUnit attaches modifier_facility_invulnerable while waiting; deployHires strips it
        local hired = assert(UnitManager:HireUnit(0, "item_hire_1", 1))
        assert(hired:HasModifier("modifier_kexuanmajia") and hired:HasModifier("modifier_facility_invulnerable"))
        scheduledThinks = {}
        Deployment.forPlayer(1, 0, Vector(-4000, 0, 0))
        PlayerS[1].NewHire = { hired }
        simTime = simTime + 1
        assert(scheduledThinks[1] and scheduledThinks[1].fn() == nil)
        assert(not hired:HasModifier("modifier_kexuanmajia") and not hired:HasModifier("modifier_facility_invulnerable"))
    end)
    CreateUnitByName = prevCreate
    if not ok then error(err, 0) end

    -- KV contracts: build_base & modifier_hero_hidden have INVULNERABLE; majia & kexuanmajia do NOT
    -- Building modifiers applied onto invulnerable bases/statues must IGNORE_INVULNERABLE
    local miscKv = readFile(root .. "npc/kv/abilities/misc.kv"):gsub("//[^\n]*", "")
    local buildBase = assert(miscKv:match('"build_base"%s*(%b{})'))
    local buildBasePartic = assert(buildBase:match('"modifier_buildbase_partic"%s*(%b{})'))
    local majia = assert(miscKv:match('"majia"%s*(%b{})'))
    local kexuan = assert(miscKv:match('"kexuanmajia"%s*(%b{})'))
    assert(buildBase:find('"MODIFIER_STATE_INVULNERABLE"%s+"MODIFIER_STATE_VALUE_ENABLED"'))
    assert(buildBasePartic:find("MODIFIER_ATTRIBUTE_IGNORE_INVULNERABLE", 1, true))
    assert(not majia:find('"MODIFIER_STATE_INVULNERABLE"', 1, true))
    assert(not kexuan:find('"MODIFIER_STATE_INVULNERABLE"', 1, true))

    local kcKv = readFile(root .. "npc/kv/abilities/king_and_commander.kv"):gsub("//[^\n]*", "")
    local heroHidden = assert(kcKv:match('"modifier_hero_hidden"%s*(%b{})'))
    local nice = assert(kcKv:match('"legion_nice"%s*(%b{})'))
    local niceBuff = assert(nice:match('"modifier_nice_buff"%s*(%b{})'))
    local reroll = assert(kcKv:match('"legion_rerollbuilds"%s*(%b{})'))
    local rerollBuff = assert(reroll:match('"modifier_rerollbuilds"%s*(%b{})'))
    local gushou = assert(kcKv:match('"legion_gushou"%s*(%b{})'))
    assert(heroHidden:find('"MODIFIER_STATE_INVULNERABLE"%s+"MODIFIER_STATE_VALUE_ENABLED"'))
    assert(nice:find('"AbilityUnitTargetFlags"%s+"DOTA_UNIT_TARGET_FLAG_INVULNERABLE"'))
    assert(niceBuff:find("MODIFIER_ATTRIBUTE_IGNORE_INVULNERABLE", 1, true))
    assert(rerollBuff:find("MODIFIER_ATTRIBUTE_IGNORE_INVULNERABLE", 1, true))
    assert(gushou:find('"AbilityUnitTargetFlags"%s+"DOTA_UNIT_TARGET_FLAG_INVULNERABLE"'))

    -- Reload() scans live npc_dota_creature entities against facilityUnits (covers gushoubei, Q3_2z, restored base)
    local prevFindAll = Entities.FindAllByClassname
    local prevPrecache = Precache
    local prevLink = LinkLuaModifier
    local prevListen = ListenToGameEvent
    local prevGameMode = GameRules.GetGameModeEntity
    local prevBt = GameRules.btf
    local reloadOk, reloadErr = pcall(function()
        local gushoubei = makeUnit(51, "npc_dummy_gushoubei", 0, DOTA_TEAM_GOODGUYS)
        local q3Hex = makeUnit(52, "npc_unit_Q3_2z", 0, DOTA_TEAM_GOODGUYS)
        local restoredBase = makeUnit(53, "npc_dummy_build_base", 0, DOTA_TEAM_GOODGUYS)
        local combatUnit = makeUnit(54, "npc_unit_Q1_10_BZ", 0, DOTA_TEAM_GOODGUYS)
        local waitingHire = makeUnit(55, "npc_unit_Q1_10_BZ", 0, DOTA_TEAM_GOODGUYS)
        waitingHire:AddAbility("kexuanmajia")
        local allCreatures = { gushoubei, q3Hex, restoredBase, combatUnit, waitingHire }
        Entities.FindAllByClassname = function(_, cls)
            return cls == "npc_dota_creature" and allCreatures or {}
        end
        LinkLuaModifier = function() end
        ListenToGameEvent = function() end
        LUA_MODIFIER_MOTION_NONE = 0
        local savedDofile = dofile
        local modeStub = {
            SetThink = function() end,
            SetContextThink = function() end,
            SetDamageFilter = function() end,
            SetModifyGoldFilter = function() end,
            SetExecuteOrderFilter = function() end,
        }
        GameRules.GetGameModeEntity = function() return modeStub end
        PlayerS = { [1] = { NewHire = { waitingHire } } }
        -- Exercise Reload() directly by loading its body from addon_game_mode.lua
        local reloadSrc = readFile(vscripts .. "addon_game_mode.lua")
        local fnBody = assert(reloadSrc:match("(function CbtfGameMode:Reload%(%).-\nend)\r?\n\r?\nfunction CbtfGameMode:InitGameMode"))
        local reloadEnv = setmetatable({
            facilityUnits = require("config/round").facilityUnits,
            PlayerS = PlayerS,
            Entities = Entities,
            GameRules = GameRules,
            IsValidEntity = IsValidEntity,
            DOTA_GAMERULES_STATE_GAME_IN_PROGRESS = 10,
            RoundThinker_Last_time1 = 0.03,
            EventRegistry = {
                Cleanup = function() end,
                ListenGameEvent = function() end,
                RegisterCustomEvent = function() end,
                SetGameThink = function() end,
            },
            Dynamic_Wrap = function(t, name) return t[name] end,
            CbtfGameMode = {},
            MissAlert = nil,
            CombatSystem = nil,
            KingLevelupAura = nil,
            OwnerArmaments = nil,
            GlobalUnitAuras = nil,
            type = type,
            pairs = pairs,
        }, { __index = _G })
        local chunk = assert(load("return function(self)\n" .. fnBody:gsub("^function CbtfGameMode:Reload%(%)", ""), "Reload", "t", reloadEnv))
        local reloadFn = chunk()
        reloadFn({ StartGlobalThink = function() end })
        assert(gushoubei:HasModifier("modifier_facility_invulnerable"), "Reload must heal gushoubei")
        assert(q3Hex:HasModifier("modifier_facility_invulnerable"), "Reload must heal Q3_2z")
        assert(restoredBase:HasModifier("modifier_facility_invulnerable"), "Reload must heal restored build_base")
        assert(waitingHire:HasModifier("modifier_facility_invulnerable"), "Reload must heal waiting hire")
        assert(not combatUnit:HasModifier("modifier_facility_invulnerable"), "Reload must NOT mark combat unit")
    end)
    Entities.FindAllByClassname = prevFindAll
    Precache = prevPrecache
    LinkLuaModifier = prevLink
    ListenToGameEvent = prevListen
    GameRules.GetGameModeEntity = prevGameMode
    GameRules.btf = prevBt
    if not reloadOk then error(reloadErr, 0) end
end

-- Part 2: Event-driven jn_Q2_20b & jn_R7_10 auras
local function testGlobalUnitAuras()
    AandDSystemTable = {}
    GlobalUnitAuras:Reset()

    -- Fast exit: 0 C++ calls when inactive
    local idle = makeUnit(100, "npc_unit_Q2_10_BZ", 0, DOTA_TEAM_GOODGUYS, { flying = true })
    GlobalUnitAuras:ApplyToUnit(idle)
    assert(idle.nameCalls == 0 and idle.teamCalls == 0 and idle.ownerCalls == 0 and idle.flyCalls == 0)

    -- Q2_20b: all 5 wolf names, team-scoped, excludes build_base/kexuanmajia, INCLUDES attack-immune illusions
    local qSrc1 = makeUnit(101, "npc_unit_Q2_20_BZ", 0, DOTA_TEAM_GOODGUYS)
    local qAb1 = qSrc1:AddAbility("jn_Q2_20b"); qAb1:SetLevel(1)
    local qSrc2 = makeUnit(102, "npc_unit_Q2_20_BZ", 1, DOTA_TEAM_GOODGUYS)
    local qAb2 = qSrc2:AddAbility("jn_Q2_20b"); qAb2:SetLevel(1)
    local w1 = makeUnit(103, "npc_unit_Q2_1a_BZ", 1, DOTA_TEAM_GOODGUYS)
    local w2 = makeUnit(104, "npc_unit_Q2_00_BZ", 1, DOTA_TEAM_GOODGUYS)
    local w3 = makeUnit(105, "npc_unit_Q2_2a_BZ", 1, DOTA_TEAM_GOODGUYS)
    local w4 = makeUnit(106, "npc_unit_Q2_10_BZ", 1, DOTA_TEAM_GOODGUYS)
    local w4Imm = makeUnit(107, "npc_unit_Q2_10_BZ", 1, DOTA_TEAM_GOODGUYS, { attackImmune = true })
    local wEnemy = makeUnit(108, "npc_unit_Q2_10_BZ", 5, DOTA_TEAM_BADGUYS)
    local wStatue = makeUnit(109, "npc_unit_Q2_10_BZ", 0, DOTA_TEAM_GOODGUYS)
    wStatue:AddAbility("build_base")
    local wWait = makeUnit(110, "npc_unit_Q2_10_BZ", 0, DOTA_TEAM_GOODGUYS)
    wWait:AddAbility("kexuanmajia")
    for _, u in ipairs({ qSrc1, qSrc2, w1, w2, w3, w4, w4Imm, wEnemy, wStatue, wWait }) do
        AandDSystemTable[u.idx] = { Unit = u }
    end

    raceQ.jn_Q2_20b({ Mode = 3, caster = qSrc1, ability = qAb1 })
    assert(qSrc1.mods.modifier_jn_Q2_20b_buff5:GetCaster() == qSrc1)
    assert(w1.mods.modifier_jn_Q2_20b_buff1 and w2.mods.modifier_jn_Q2_20b_buff2
        and w3.mods.modifier_jn_Q2_20b_buff3 and w4.mods.modifier_jn_Q2_20b_buff4)
    assert(w4Imm.mods.modifier_jn_Q2_20b_buff4, "attack-immune Q2 illusion must still receive buff4")
    assert(not wEnemy.mods.modifier_jn_Q2_20b_buff4 and not wStatue.mods.modifier_jn_Q2_20b_buff4 and not wWait.mods.modifier_jn_Q2_20b_buff4)

    -- New unit spawned while Q2 active gets buff immediately via ApplyToUnit
    local wLate = makeUnit(111, "npc_unit_Q2_2a_BZ", 1, DOTA_TEAM_GOODGUYS, { attackImmune = true })
    GlobalUnitAuras:ApplyToUnit(wLate, wLate.name)
    assert(wLate.mods.modifier_jn_Q2_20b_buff3:GetCaster() == qSrc1)

    -- Stale ability handle / nil while live ability still attached must NOT unregister Q2
    local oldQAb = { removed = false, GetLevel = function() return 1 end, ApplyDataDrivenModifier = function() end }
    raceQ.jn_Q2_20b({ Mode = 4, caster = qSrc1, ability = oldQAb })
    assert(GlobalUnitAuras._q2ByTeam[DOTA_TEAM_GOODGUYS][qSrc1] == qAb1 and w4.mods.modifier_jn_Q2_20b_buff4)
    raceQ.jn_Q2_20b({ Mode = 4, caster = qSrc1, ability = nil })
    assert(GlobalUnitAuras._q2ByTeam[DOTA_TEAM_GOODGUYS][qSrc1] == qAb1 and w4.mods.modifier_jn_Q2_20b_buff4)

    -- Nil ability DOES unregister when registered ability was removed
    local qSrcTemp = makeUnit(112, "npc_unit_Q2_20_BZ", 0, DOTA_TEAM_GOODGUYS)
    local qAbTemp = qSrcTemp:AddAbility("jn_Q2_20b"); qAbTemp:SetLevel(1)
    AandDSystemTable[qSrcTemp.idx] = { Unit = qSrcTemp }
    raceQ.jn_Q2_20b({ Mode = 3, caster = qSrcTemp, ability = qAbTemp })
    qSrcTemp:RemoveAbility("jn_Q2_20b")
    raceQ.jn_Q2_20b({ Mode = 4, caster = qSrcTemp, ability = nil })
    assert(GlobalUnitAuras._q2ByTeam[DOTA_TEAM_GOODGUYS][qSrcTemp] == nil)

    -- Multi-source handoff: register qSrc2, kill qSrc1 -> buffs rebind to qSrc2 (including nil / dead-but-valid casters)
    raceQ.jn_Q2_20b({ Mode = 3, caster = qSrc2, ability = qAb2 })
    w1.mods.modifier_jn_Q2_20b_buff1 = { GetCaster = function() return nil end }
    local corpse = makeUnit(113, "npc_unit_Q2_20_BZ", 0, DOTA_TEAM_GOODGUYS, { alive = false })
    w2.mods.modifier_jn_Q2_20b_buff2 = { GetCaster = function() return corpse end }
    qSrc1.alive = false
    raceQ.jn_Q2_20b({ Mode = 4, caster = qSrc1, ability = qAb1 })
    raceQ.jn_Q2_20b({ Mode = 4, caster = qSrc1, ability = qAb1 })
    assert(w1.mods.modifier_jn_Q2_20b_buff1:GetCaster() == qSrc2, "nil-caster Q2 buff must rebind")
    assert(w2.mods.modifier_jn_Q2_20b_buff2:GetCaster() == qSrc2, "dead-caster Q2 buff must rebind")
    assert(w4.mods.modifier_jn_Q2_20b_buff4:GetCaster() == qSrc2)
    assert(w4Imm.mods.modifier_jn_Q2_20b_buff4:GetCaster() == qSrc2)

    -- Kill last source -> all buffs cleared & _q2Count == 0
    qSrc2.alive = false
    raceQ.jn_Q2_20b({ Mode = 4, caster = qSrc2, ability = qAb2 })
    assert(GlobalUnitAuras._q2Count == 0)
    assert(not w1.mods.modifier_jn_Q2_20b_buff1 and not w4.mods.modifier_jn_Q2_20b_buff4 and not w4Imm.mods.modifier_jn_Q2_20b_buff4)

    -- R7_10: owner-scoped flying-only, excludes ground & teammates, INCLUDES flying attack-immune illusion
    local rSrc1 = makeUnit(201, "npc_unit_R7_10_BZ", 0, DOTA_TEAM_GOODGUYS, { flying = true })
    local rAb1 = rSrc1:AddAbility("jn_R7_10"); rAb1:SetLevel(1)
    local rSrc2 = makeUnit(202, "npc_unit_R7_10_BZ", 0, DOTA_TEAM_GOODGUYS, { flying = true })
    local rAb2 = rSrc2:AddAbility("jn_R7_10"); rAb2:SetLevel(1)
    local rFly = makeUnit(203, "npc_unit_R7_00_BZ", 0, DOTA_TEAM_GOODGUYS, { flying = true })
    local rFlyImm = makeUnit(204, "npc_unit_R7_00_BZ", 0, DOTA_TEAM_GOODGUYS, { flying = true, attackImmune = true })
    local rGround = makeUnit(205, "npc_unit_Q1_10_BZ", 0, DOTA_TEAM_GOODGUYS, { flying = false })
    local rMateFly = makeUnit(206, "npc_unit_R7_00_BZ", 1, DOTA_TEAM_GOODGUYS, { flying = true })
    for _, u in ipairs({ rSrc1, rSrc2, rFly, rFlyImm, rGround, rMateFly }) do
        AandDSystemTable[u.idx] = { Unit = u }
    end

    raceR.jn_R7_10({ Mode = 3, caster = rSrc1, ability = rAb1 })
    assert(rSrc1.mods.modifier_jn_R7_10_buff:GetCaster() == rSrc1)
    assert(rFly.mods.modifier_jn_R7_10_buff and rFlyImm.mods.modifier_jn_R7_10_buff)
    assert(not rGround.mods.modifier_jn_R7_10_buff and not rMateFly.mods.modifier_jn_R7_10_buff)

    -- Stale ability handle / nil while live ability still attached must NOT unregister R7
    local oldRAb = { removed = false, GetLevel = function() return 1 end, ApplyDataDrivenModifier = function() end }
    raceR.jn_R7_10({ Mode = 4, caster = rSrc1, ability = oldRAb })
    assert(GlobalUnitAuras._r7ByOwner[0][rSrc1] == rAb1 and rFly.mods.modifier_jn_R7_10_buff)
    raceR.jn_R7_10({ Mode = 4, caster = rSrc1, ability = nil })
    assert(GlobalUnitAuras._r7ByOwner[0][rSrc1] == rAb1 and rFly.mods.modifier_jn_R7_10_buff)

    -- Nil ability DOES unregister R7 when registered ability was removed
    local rSrcTemp = makeUnit(207, "npc_unit_R7_10_BZ", 0, DOTA_TEAM_GOODGUYS, { flying = true })
    local rAbTemp = rSrcTemp:AddAbility("jn_R7_10"); rAbTemp:SetLevel(1)
    AandDSystemTable[rSrcTemp.idx] = { Unit = rSrcTemp }
    raceR.jn_R7_10({ Mode = 3, caster = rSrcTemp, ability = rAbTemp })
    rSrcTemp:RemoveAbility("jn_R7_10")
    raceR.jn_R7_10({ Mode = 4, caster = rSrcTemp, ability = nil })
    assert(GlobalUnitAuras._r7ByOwner[0][rSrcTemp] == nil)

    -- deployHires applies active GlobalUnitAuras to newly deployed flying hire
    local hiredFly = makeUnit(208, "npc_unit_R7_00_BZ", 0, DOTA_TEAM_GOODGUYS, { flying = true })
    hiredFly:AddAbility("kexuanmajia")
    hiredFly:AddNewModifier(hiredFly, nil, "modifier_facility_invulnerable")
    scheduledThinks = {}
    PlayerS = { [1] = { Hero = makeUnit(209, "hero0", 0, DOTA_TEAM_GOODGUYS), NewHire = { hiredFly } } }
    Deployment.forPlayer(1, 0, Vector(-4000, 0, 0))
    simTime = simTime + 1
    assert(scheduledThinks[1] and scheduledThinks[1].fn() == nil)
    assert(not hiredFly:HasModifier("modifier_kexuanmajia") and not hiredFly:HasModifier("modifier_facility_invulnerable"))
    assert(hiredFly.mods.modifier_jn_R7_10_buff and hiredFly.mods.modifier_jn_R7_10_buff:GetCaster() == rSrc1)

    raceR.jn_R7_10({ Mode = 3, caster = rSrc2, ability = rAb2 })
    rSrc1.alive = false
    raceR.jn_R7_10({ Mode = 4, caster = rSrc1, ability = rAb1 })
    assert(rFly.mods.modifier_jn_R7_10_buff:GetCaster() == rSrc2 and rFlyImm.mods.modifier_jn_R7_10_buff:GetCaster() == rSrc2)
    rSrc2.alive = false
    raceR.jn_R7_10({ Mode = 4, caster = rSrc2, ability = rAb2 })
    assert(GlobalUnitAuras._r7Count == 0 and not rFly.mods.modifier_jn_R7_10_buff and not rFlyImm.mods.modifier_jn_R7_10_buff)

    -- RebuildFromField strips legacy hidden aura modifiers and re-registers live sources, rebinding dead-caster buffs
    qSrc1.alive = true; rSrc1.alive = true
    qSrc1:AddNewModifier(qSrc1, qAb1, "modifier_jn_Q2_20b_aura")
    rSrc1:AddNewModifier(rSrc1, rAb1, "modifier_jn_R7_10_buff_hiden")
    w4.mods.modifier_jn_Q2_20b_buff4 = { GetCaster = function() return corpse end }
    rFly.mods.modifier_jn_R7_10_buff = { GetCaster = function() return nil end }
    GlobalUnitAuras:RebuildFromField()
    assert(not qSrc1.mods.modifier_jn_Q2_20b_aura and not rSrc1.mods.modifier_jn_R7_10_buff_hiden)
    assert(w4.mods.modifier_jn_Q2_20b_buff4:GetCaster() == qSrc1)
    assert(rFly.mods.modifier_jn_R7_10_buff:GetCaster() == rSrc1)
    assert(w4Imm.mods.modifier_jn_Q2_20b_buff4 and rFlyImm.mods.modifier_jn_R7_10_buff)

    -- RebuildFromField strips orphaned Q2/R7 buffs when zero live sources remain
    qSrc1.alive = false; rSrc1.alive = false
    GlobalUnitAuras:RebuildFromField()
    assert(GlobalUnitAuras._q2Count == 0 and GlobalUnitAuras._r7Count == 0)
    assert(not w4.mods.modifier_jn_Q2_20b_buff4 and not w4Imm.mods.modifier_jn_Q2_20b_buff4)
    assert(not rFly.mods.modifier_jn_R7_10_buff and not rFlyImm.mods.modifier_jn_R7_10_buff)

    -- KV contracts for event-driven Q2_20b and R7_10
    local kvQ = readFile(root .. "npc/kv/abilities/race_q.kv")
    local q2 = assert(kvQ:match('"jn_Q2_20b"%s*(%b{})'))
    assert(not q2:find('"Aura"', 1, true) and not q2:find('"modifier_jn_Q2_20b_aura"', 1, true))
    local q2m = assert(q2:match('"modifier_jn_Q2_20b"%s*(%b{})'))
    assert(assert(q2m:match('"OnCreated"%s*(%b{})')):find('"Mode"%s+"3"'))
    assert(assert(q2m:match('"OnDeath"%s*(%b{})')):find('"Mode"%s+"4"'))
    assert(assert(q2m:match('"OnDestroy"%s*(%b{})')):find('"Mode"%s+"4"'))

    local kvR = readFile(root .. "npc/kv/abilities/race_r.kv")
    local r7 = assert(kvR:match('"jn_R7_10"%s*(%b{})'))
    assert(not r7:find('"Aura"', 1, true) and not r7:find('"modifier_jn_R7_10_buff_hiden"', 1, true))
    local r7m = assert(r7:match('"modifier_jn_R7_10"%s*(%b{})'))
    assert(assert(r7m:match('"OnCreated"%s*(%b{})')):find('"Mode"%s+"3"'))
    assert(assert(r7m:match('"OnDeath"%s*(%b{})')):find('"Mode"%s+"4"'))
    assert(assert(r7m:match('"OnDestroy"%s*(%b{})')):find('"Mode"%s+"4"'))
end

-- Part 3: SpellDamage / CustomDamage / CombatSystem hot-path optimizations
local function testSpellDamageHotPath()
    local prevApply = ApplyDamage
    local prevEnt = EntIndexToHScript
    local prevPM = ParticleManager
    local ok, err = pcall(function()
        local entities = {}
        EntIndexToHScript = function(idx) return entities[idx] end
        ParticleManager = {
            CreateParticle = function() error("must not spawn FX when pureDamage == 0") end,
            SetParticleControlEnt = function() end,
            SetParticleControl = function() end,
            ReleaseParticleIndex = function() end,
        }
        combat:ResetCaches()
        AandDSystemTable = {}

        local caster = makeUnit(301, "npc_unit_Q1_10_BZ", 0, DOTA_TEAM_GOODGUYS)
        local dead = makeUnit(302, "npc_unit_Q1_10_BZ", 5, DOTA_TEAM_BADGUYS, { alive = false })
        local mid = makeUnit(303, "npc_unit_Q1_10_BZ", 5, DOTA_TEAM_BADGUYS)
        local inner = makeUnit(304, "npc_unit_Q1_10_BZ", 5, DOTA_TEAM_BADGUYS)
        entities[301], entities[302], entities[303], entities[304] = caster, dead, mid, inner

        local seen = {}
        local rawTables = {}
        local nestedDone = false
        ApplyDamage = function(tbl)
            seen[#seen + 1] = { victim = tbl.victim, attacker = tbl.attacker, damage = tbl.damage, t = tbl.damage_type }
            rawTables[#rawTables + 1] = tbl
            if not nestedDone and tbl.victim == mid then
                nestedDone = true
                DamageManager:SpellDamage(caster, inner, 7)
                -- Outer payload must remain intact and distinct from inner table after reentrant call
                assert(tbl.victim == mid and tbl.attacker == caster and tbl.damage == 19 and tbl.damage_type == DAMAGE_TYPE_MAGICAL)
                assert(rawTables[1] ~= rawTables[2], "ApplyDamage must receive fresh unpooled tables")
            end
        end

        -- Dead target skipped for both SpellDamage and CustomDamage
        DamageManager:SpellDamage(caster, dead, 50)
        DamageManager:CustomDamage(caster, dead, "B", 50, true)
        assert(#seen == 0)

        -- Reentrant SpellDamage preserves pooled table slots
        DamageManager:SpellDamage(caster, mid, 19)
        assert(#seen == 2 and seen[1].victim == mid and seen[2].victim == inner)

        -- common.SpellDamage fast paths (TARGET, ATTACKER, CASTER, 0 damage)
        common.SpellDamage({ caster = caster, target = mid, attacker = inner, Target = "TARGET", Damage = 0 })
        assert(#seen == 2)
        common.SpellDamage({ caster = caster, target = mid, attacker = inner, Target = "TARGET", Damage = 11 })
        common.SpellDamage({ caster = caster, target = mid, attacker = inner, Target = "ATTACKER", Damage = 13 })
        common.SpellDamage({ caster = caster, target = mid, attacker = inner, Target = "CASTER", Damage = 17 })
        assert(#seen == 5 and seen[3].victim == mid and seen[4].victim == inner and seen[5].victim == caster)

        -- CombatSystem:AbsorbX5Shields fast exit when tracked & no X5 active
        combat:ArmMatchTracking()
        local checkedMod = false
        mid.HasModifier = function() checkedMod = true; return false end
        assert(combat:AbsorbX5Shields(mid, 40) == 40 and not checkedMod)

        -- DamageFilter skips lifesteal & reflect FX/SpellDamage when pureDamage == 0 (full X5 shield absorb)
        mid.HasModifier = function(self, name) return self.mods[name] ~= nil end
        CreateAandDSystem(caster, "M", "Z", caster.name)
        CreateAandDSystem(mid, "B", "Z", mid.name)
        caster.mods.modifier_jn_king_50_buff = true
        caster._hasKing50 = true
        mid.mods.modifier_jn_G2_10a_buff = true
        mid.mods.modifier_jn_X5_00c_buff = true
        mid._x5Shield00 = 100
        mid.contexts.jn_X5_00c_absorb = 100
        combat:NoteAbility(mid, "jn_G2_10a")
        combat:NoteX5Shield(mid, "jn_X5_00c", 100)
        local beforeSeen = #seen
        local ev = { entindex_attacker_const = 301, entindex_victim_const = 303, damagetype_const = DAMAGE_TYPE_PHYSICAL, damage = 50 }
        assert(combat:DamageFilter(ev))
        assert(ev.damage == 0 and #seen == beforeSeen and (caster.healed or 0) == 0)
    end)
    ApplyDamage = prevApply
    EntIndexToHScript = prevEnt
    ParticleManager = prevPM
    if not ok then error(err, 0) end
end

local failures = {}
for _, fn in ipairs({ testFacilityIsolation, testGlobalUnitAuras, testSpellDamageHotPath }) do
    local ok, err = pcall(fn)
    if not ok then failures[#failures + 1] = err end
end
assert(#failures == 0, table.concat(failures, "\n"))
print("PASS phase5 isolation & auras: facility invulnerable, event-driven Q2/R7 handoff and attack-immune parity, SpellDamage pool & guards")
