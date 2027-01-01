-- Lua 5.3+. From the repository root: lua scripts/tests/phase4-auras.lua
local root = "game/dota_addons/wangzhetest/scripts/"
package.path = root .. "vscripts/?.lua;" .. package.path

function class(t) return t or {} end
function IsServer() return true end
function IsValidEntity(e) return e ~= nil and not e.removed end

DOTA_TEAM_GOODGUYS, DOTA_TEAM_BADGUYS = 2, 3
DOTA_GAMERULES_STATE_POST_GAME = 11
GameRules = { State_Get = function() return 10 end }
AandDSystemTable = {}
PlayerS = {}

require("systems/unit_abilities")
require("systems/armor_resistance")
local OwnerArmaments = require("systems/owner_armaments")
local armaments = require("abilities/armaments")
require("modifiers/modifier_boss_levelup_aura")
local raceQ = require("abilities/race_q")

local function makeUnit(idx, name, owner, team, ranged)
    local u = {
        idx = idx,
        name = name,
        owner = owner == nil and -1 or owner,
        team = team or DOTA_TEAM_GOODGUYS,
        ranged = ranged == true,
        alive = true,
        mods = {},
        abilities = {},
        modCalls = 0,
        ownerCalls = 0,
        added = {},
    }
    function u:entindex() return self.idx end
    function u:GetUnitName() return self.name end
    function u:GetPlayerOwnerID() self.ownerCalls = self.ownerCalls + 1; return self.owner end
    function u:GetTeamNumber() return self.team end
    function u:IsAlive() return self.alive and not self.removed end
    function u:IsRangedAttacker() return self.ranged end
    function u:HasModifier(modName) self.modCalls = self.modCalls + 1; return self.mods[modName] ~= nil end
    function u:FindModifierByName(modName) return self.mods[modName] end
    function u:RemoveModifierByName(modName) self.mods[modName] = nil end
    function u:AddNewModifier(caster, ab, modName)
        self.mods[modName] = {
            GetCaster = function() return caster end,
            GetAbility = function() return ab end,
        }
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
        return ab
    end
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

-- 1. Event-driven KingLevelupAura
local function testKingLevelupAura()
    AandDSystemTable = {}
    OwnerArmaments:Reset()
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

    -- Hot-reload EnsureAll removes legacy modifier_boss_levelup_aura and restores buffs
    king_left:AddNewModifier(king_left, nil, "modifier_boss_levelup_aura", {})
    king_left.mods.modifier_boss_levelup_aura_buff = nil
    guardL.mods.modifier_boss_levelup_aura_buff = nil
    AandDSystemTable[4] = { Unit = guardL }
    AandDSystemTable[3] = { Unit = plain }
    KingLevelupAura:EnsureAll()
    assert(not king_left.mods.modifier_boss_levelup_aura)
    assert(king_left.mods.modifier_boss_levelup_aura_buff:GetCaster() == king_left)
    assert(king_right.mods.modifier_boss_levelup_aura_buff:GetCaster() == king_right)
    assert(guardL.mods.modifier_boss_levelup_aura_buff:GetCaster() == king_left)
    assert(not plain.mods.modifier_boss_levelup_aura_buff)
end

-- 2. Event-driven OwnerArmaments (register/unregister/rangedOnly/upgrade races/arm24/RebuildFromHeroes)
local function testOwnerArmaments()
    AandDSystemTable = {}
    PlayerS = {}
    OwnerArmaments:Reset()
    local notedArm24 = 0
    local prevCombat = CombatSystem
    CombatSystem = { NoteArmament24 = function() notedArm24 = notedArm24 + 1 end }
    local ok, err = pcall(function()
        local hero0 = makeUnit(10, "hero0", 0, DOTA_TEAM_GOODGUYS)
        local hero1 = makeUnit(11, "hero1", 1, DOTA_TEAM_GOODGUYS)
        local ownMelee = makeUnit(12, "npc_unit_Q1_10_BZ", 0, DOTA_TEAM_GOODGUYS, false)
        local ownRanged = makeUnit(13, "npc_unit_W1_10_PS", 0, DOTA_TEAM_GOODGUYS, true)
        local mateUnit = makeUnit(14, "npc_unit_Q1_10_BZ", 1, DOTA_TEAM_GOODGUYS, false)
        AandDSystemTable = {
            [12] = { Unit = ownMelee },
            [13] = { Unit = ownRanged },
            [14] = { Unit = mateUnit },
        }

        -- Fast exit when _activeCount == 0 (0 GetPlayerOwnerID calls)
        OwnerArmaments:ApplyToUnit(ownMelee)
        assert(ownMelee.ownerCalls == 0)

        -- item_armament_4 registers via Mode 3 and buffs only owner's units
        local item4v1 = makeItem("item_armament_4")
        armaments.item_armament_4({ Mode = 3, caster = hero0, ability = item4v1 })
        assert(ownMelee.mods.modifier_armament_4_buff:GetAbility() == item4v1)
        assert(ownRanged.mods.modifier_armament_4_buff:GetAbility() == item4v1)
        assert(not mateUnit.mods.modifier_armament_4_buff)

        -- Newly spawned unit receives active owner buffs via ApplyToUnit
        local newOwn = makeUnit(15, "npc_unit_Q1_10_BZ", 0, DOTA_TEAM_GOODGUYS, false)
        OwnerArmaments:ApplyToUnit(newOwn)
        assert(newOwn.mods.modifier_armament_4_buff:GetAbility() == item4v1)

        -- Upgrade race A: level2 Create BEFORE level1 Destroy (and expired level1)
        local item4v2 = makeItem("item_armament_4_level2")
        armaments.item_armament_4({ Mode = 3, caster = hero0, ability = item4v2 })
        item4v1.removed = true
        armaments.item_armament_4({ Mode = 4, caster = hero0, ability = item4v1 })
        assert(ownMelee.mods.modifier_armament_4_buff:GetAbility() == item4v2)
        local postRace = makeUnit(16, "npc_unit_Q1_10_BZ", 0, DOTA_TEAM_GOODGUYS, false)
        OwnerArmaments:ApplyToUnit(postRace)
        assert(postRace.mods.modifier_armament_4_buff:GetAbility() == item4v2)

        -- Upgrade race B: level2 Destroy BEFORE level3 Create
        armaments.item_armament_4({ Mode = 4, caster = hero0, ability = item4v2 })
        assert(not ownMelee.mods.modifier_armament_4_buff and not ownRanged.mods.modifier_armament_4_buff)
        local item4v3 = makeItem("item_armament_4_level3")
        armaments.item_armament_4({ Mode = 3, caster = hero0, ability = item4v3 })
        assert(ownMelee.mods.modifier_armament_4_buff:GetAbility() == item4v3)

        -- Selling clears buff and registry
        armaments.item_armament_4({ Mode = 4, caster = hero0, ability = item4v3 })
        assert(not ownMelee.mods.modifier_armament_4_buff)
        local afterSell = makeUnit(17, "npc_unit_Q1_10_BZ", 0, DOTA_TEAM_GOODGUYS, false)
        OwnerArmaments:ApplyToUnit(afterSell)
        assert(afterSell.ownerCalls == 0 and not afterSell.mods.modifier_armament_4_buff)

        -- item_armament_19 respects rangedOnly
        local item19 = makeItem("item_armament_19")
        armaments.item_armament_19({ Mode = 3, caster = hero0, ability = item19 })
        assert(not ownMelee.mods.modifier_armament_19_buff)
        assert(ownRanged.mods.modifier_armament_19_buff:GetAbility() == item19)
        local newMelee = makeUnit(18, "npc_unit_Q1_10_BZ", 0, DOTA_TEAM_GOODGUYS, false)
        local newRanged = makeUnit(19, "npc_unit_W1_10_PS", 0, DOTA_TEAM_GOODGUYS, true)
        OwnerArmaments:ApplyToUnit(newMelee)
        OwnerArmaments:ApplyToUnit(newRanged)
        assert(not newMelee.mods.modifier_armament_19_buff and newRanged.mods.modifier_armament_19_buff:GetAbility() == item19)

        -- item_armament_24 notifies CombatSystem:NoteArmament24
        local item24 = makeItem("item_armament_24_level2")
        armaments.item_armament_24({ Mode = 3, caster = hero1, ability = item24 })
        assert(notedArm24 == 1 and mateUnit.mods.modifier_armament_24_buff:GetAbility() == item24)

        -- RebuildFromHeroes recovers equipped items across PlayerS[1..8].Hero slots 0..5
        ownMelee.mods, ownRanged.mods, mateUnit.mods = {}, {}, {}
        hero0.slots = { [2] = item19 }
        hero1.slots = { [5] = item24 }
        PlayerS = { [1] = { Hero = hero0 }, [2] = { Hero = hero1 } }
        OwnerArmaments:RebuildFromHeroes()
        assert(notedArm24 == 2)
        assert(not ownMelee.mods.modifier_armament_19_buff and ownRanged.mods.modifier_armament_19_buff:GetAbility() == item19)
        assert(mateUnit.mods.modifier_armament_24_buff:GetAbility() == item24)
    end)
    CombatSystem = prevCombat
    if not ok then error(err, 0) end
end

-- 3. Guard jn_hwd_shanbi dynamic assignment via CreateAandDSystem
local function testGuardEvasionAndUnitName()
    AandDSystemTable = {}
    OwnerArmaments:Reset()
    king_left = makeUnit(1, "npc_king_left_LC", -1, DOTA_TEAM_GOODGUYS)
    king_right = makeUnit(2, "npc_king_right_LC", -1, DOTA_TEAM_BADGUYS)
    local prevAddDefault = UnitManager.AddDefaultAbility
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
    UnitManager.AddDefaultAbility = prevAddDefault
end

-- 4. jn_Q2_20b elseif dispatch + armaments.kv event-driven contract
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
    local kv = f:read("*a")
    f:close()
    for _, id in ipairs({ 4, 16, 19, 23, 24, 25, 26, 33 }) do
        assert(not kv:find('"modifier_armament_' .. id .. '_aura"', 1, true),
            "leftover aura modifier for item_armament_" .. id)
    end
    local mode3 = select(2, kv:gsub('"Mode"%s+"3"', ""))
    local mode4 = select(2, kv:gsub('"Mode"%s+"4"', ""))
    assert(mode3 == 22 and mode4 == 22, "expected 22 Mode 3/4 pairs, got " .. mode3 .. "/" .. mode4)
end

local failures = {}
for _, fn in ipairs({ testKingLevelupAura, testOwnerArmaments, testGuardEvasionAndUnitName, testQ2AndArmamentsKVContract }) do
    local ok, err = pcall(fn)
    if not ok then failures[#failures + 1] = err end
end
assert(#failures == 0, table.concat(failures, "\n"))
print("PASS phase4 auras: event-driven king/owner buffs, upgrade races, guard evasion, Q2 elseif and armaments.kv contracts")
