-- Lua 5.3+，在仓库根运行 lua scripts/tests/armaments.lua。模拟订单和物品生命周期。
local root = "game/dota_addons/wangzhetest/scripts/"
package.path = root .. "vscripts/?.lua;" .. package.path
DOTA_TEAM_GOODGUYS, DOTA_TEAM_BADGUYS = 2, 3
DOTA_UNIT_ORDER_PURCHASE_ITEM, DOTA_UNIT_ORDER_SELL_ITEM, DOTA_UNIT_ORDER_MOVE_ITEM = 16, 17, 19
DOTA_UNIT_ORDER_ATTACK_MOVE = 3
DOTA_ModifyGold_CreepKill, DOTA_ModifyGold_SellItem = 13, 6
-- 校验实际 KV 中全部物品及升级前置，而非只验证发生过错误的三项。
local file = assert(io.open(root .. "npc/kv/items/armaments.kv"))
local kv = file:read("*a"):gsub("//[^\n]*", "")
file:close()
local count, recipes = 0, 0
local items, definitions = {}, {}
kv = assert(kv:match('"DOTAAbilities"%s*(%b{})')):sub(2, -2)
for name, body in kv:gmatch('"([%w_]+)"%s*(%b{})') do
    local id = assert(tonumber(body:match('"ID"%s*"(%d+)"')), name)
    local result = body:match('"ItemResult"%s*"([%w_]+)"')
    local previous = body:match('"ItemRequirements"%s*{%s*"01"%s*"([%w_]+)"')
    definitions[name] = {ID = id, ItemResult = result, ItemRequirements = previous and {["01"] = previous}}
    items[name], count = id, count + 1
    if name == "item_armament_32" or name == "item_armament_32_level2" then
        local buff = assert(body:match('"modifier_armament_32_buff"%s*(%b{})'), name)
        local created = assert(buff:match('"OnCreated"%s*(%b{})'), name)
        assert(created:match('"RunScript"%s*%{.-"Function"%s*"item_armament_32"'), name)
        assert(not created:find('"AttachEffect"', 1, true), "duplicate armament 32 particle")
    end
end
function LoadKeyValues(path)
    assert(path == "scripts/npc/kv/items/armaments.kv")
    return definitions
end
local filters = require("mode/filters")
local spells = require("abilities/armaments")
for name, id in pairs(items) do
    local base = name:gsub("item_recipe_", "item_"):gsub("_level%d+$", "")
    if base == "item_armament_40" then base = "item_armament_39" end
    assert(LevelItemName[name] == base, name)
    if name == "item_armament_40" then
        assert(ItemName[id] == nil, "second stage cannot be bought")
    else
        assert(ItemName[id] == base, name .. " / " .. id)
    end
    local result = definitions[name].ItemResult
    if result then
        local previous = definitions[name].ItemRequirements["01"]
        assert(items[previous] and levelupitemtable[items[name]] == previous)
        assert(items[result] and levelupitemtable[items[result]] == previous)
        recipes = recipes + 1
    end
end
assert(count == 114 and recipes == 37)

local now, nextIndex, order, errors = 10, 500, nil, {}
local saleThink, paused
GameRules = {
    GetGameTime = function() return now end,
    IsGamePaused = function() return paused end,
    GetGameModeEntity = function(self) return self end,
    SetContextThink = function(_, _, fn) assert(not saleThink); saleThink = fn end,
}
function DoUniqueString(name) return name end
local function settleSale()
    assert(saleThink and not saleThink())
    saleThink = nil
end
function IsValidEntity(e) return e ~= nil and not e.removed end
function UTIL_Remove(e) e.removed = true end
function IsCommander(e) return e ~= nil and e.commander end
function ExecuteOrderFromTable(value) order = value end
function Vector(x, y, z)
    return setmetatable({x = x, y = y, z = z}, {
        __add = function(a, b) return Vector(a.x + b.x, a.y + b.y, a.z + b.z) end
    })
end
function CreateItem(name, _, purchaser)
    nextIndex = nextIndex + 1
    local item = {index = nextIndex, name = name, time = now, cooldown = 0}
    function item:GetName() return self.name end
    function item:entindex() return self.index end
    function item:GetItemSlot() return self.slot end
    function item:GetPurchaser() return purchaser end
    function item:GetPurchaseTime() return self.time end
    function item:SetPurchaseTime(t) self.time = t end
    function item:IsSellable() return not self.unsellable end
    function item:IsCombineLocked() return self.locked == true end
    function item:GetCooldownTimeRemaining() return self.cooldown end
    function item:StartCooldown(t) self.cooldown = t end
    function item:EndCooldown() self.cooldown = 0 end
    return item
end
local function hero(pid, team)
    local h = {slots = {}, commander = true}
    function h:entindex() return 60 + pid end
    function h:GetPlayerOwnerID() return pid end
    function h:GetTeamNumber() return team end
    function h:CanSellItems() return not self.noShop end
    function h:GetItemInSlot(slot) return self.slots[slot] end
    function h:HasItemInInventory(name)
        for _, item in pairs(self.slots) do if item.name == name then return true end end
        return false
    end
    function h:give(slot, name)
        local item = CreateItem(name, self, self)
        item.slot, self.slots[slot] = slot, item
        return item
    end
    function h:TakeItem(item) self.slots[item.slot] = nil; return item end
    function h:RemoveItem(item) UTIL_Remove(self:TakeItem(item)) end
    function h:AddItem(item)
        if self.rejectAdd == item.name then return end
        for i = 0, 8 do
            if not self.slots[i] then
                self.slots[i], item.slot = item, i
                return item
            end
        end
    end
    function h:SwapItems(i, j)
        local a, b = self.slots[i], self.slots[j]
        self.slots[i], self.slots[j] = b, a
        if a then a.slot = j end
        if b then b.slot = i end
    end
    return h
end
local alice, ally, bob = hero(0, 2), hero(1, 2), hero(2, 3)
PlayerCalc = {GetPlayerPositionByID = function(_, id) return ({1, 2, 5})[id + 1] end}
PlayerResource = {GetPlayer = function(_, id) return id end}
HudFeedback = {ShowMessage = function(_, _, msg) errors[#errors + 1] = msg end}
PlayerS = {{Hero = alice, playerid = 0, Lumber = 300, MVP_TotalGold = 0},
    {Hero = ally, playerid = 1}, {Hero = {removed = true}}, {}, {Hero = bob, playerid = 2}}
local function issue(kind, ability, destination, pid, unit)
    return filters:ExecuteOrderFilter({units = unit == false and {} or {["0"] = unit or 60}, order_type = kind,
        entindex_ability = ability, entindex_target = destination or 0, issuer_player_id_const = pid or 0})
end
assert(issue(3, 0, nil, nil, 99), "non-inventory order")
-- 每条配方都测试先买卷轴、先买前置和原生整购。合成锁绝不能让物品挤入背包。
for recipe, def in pairs(definitions) do
    if def.ItemResult then
        local component, result = def.ItemRequirements["01"], def.ItemResult
        alice.slots, ally.slots = {}, {}
        for i = 0, 4 do alice:give(i, "item_score_" .. i) end
        local scroll = alice:give(6, recipe)
        local bought = {PlayerID = 0, itemname = recipe}
        filters:OnArmamentPurchased({PlayerID = 1, itemname = recipe})
        filters:OnArmamentPurchased({PlayerID = 0, itemname = component})
        local stop = alice:give(5, "item_score_5")
        filters:OnArmamentPurchased(bought)
        assert(alice.slots[5] == stop and alice.slots[6] == scroll)
        alice:RemoveItem(stop)
        filters:OnArmamentPurchased(bought)
        filters:OnArmamentPurchased(bought)
        assert(alice.slots[5] == scroll and not alice.slots[6] and issue(16, items[component]))
        for _, held in ipairs({component, recipe}) do
            local missing = held == recipe and component or recipe
            alice.slots, ally.slots = {}, {}
            assert(issue(16, items[result]), "buy complete " .. result)
            local part = alice:give(0, held)
            for i = 1, 5 do alice:give(i, "item_score_" .. i) end
            part.locked = true
            assert(not issue(16, items[missing]) and not issue(16, items[result]), "full locked " .. held)
            assert(errors[#errors] == "#WzArmamentLocked")
            part.locked = false
            assert(issue(16, items[missing]) and issue(16, items[result]), "combine " .. held)
            assert(not issue(16, items[held]), "duplicate " .. held)
            alice.slots[5] = nil
            part.locked = true
            assert(issue(16, items[missing]), "reserve spare slot " .. held)
            assert(not issue(16, items[result]), "locked whole purchase " .. held)
            alice:give(5, missing)
            assert(not issue(16, items[result]), "both components already present")
            alice.slots = {}
            ally:give(3, held)
            assert(not issue(16, items[missing]) and not issue(16, items[result]), "teammate " .. held)
            ally.slots = {}
            alice:give(7, held)
            assert(not issue(16, items[missing]), "inactive " .. held)
        end
    end
end
alice.slots, ally.slots = {}, {}
alice:give(0, "item_recipe_armament_19_level3")
assert(not issue(16, 23057) and not issue(16, 23058) and issue(16, 23059), "only exact tier is a component")
alice.slots = {}
assert(not issue(16, 23007, nil, nil, 99) and not issue(16, 23007, nil, 1))
for _, id in ipairs({1, 23000, 23006, 23120, 23999}) do assert(not issue(16, id)) end
assert(issue(16, 23007) and issue(16, 23119))
local lock = alice:give(0, "item_score_1")
assert(not issue(19, lock.index, 6) and not issue(19, lock.index, 9))
assert(not issue(17, lock.index))
local old = alice:give(6, "item_armament_2")
assert(not issue(19, old.index, 0) and issue(19, old.index, 1), "legacy backpack cannot swap out a lock")
assert(not issue(16, 23009), "cannot use inactive equipment to unlock an extra slot")
alice:RemoveItem(old)
local axe = alice:give(1, "item_armament_19")
assert(issue(19, axe.index, 3) and not issue(19, axe.index, 8))
ally:give(7, "item_armament_18")
assert(not issue(16, 23054) and errors[#errors] == "#TeamHasArmaments")
ally:SwapItems(7, 1)
ally:give(0, "item_armament_40")
assert(not issue(16, 23119) and issue(16, 23119, nil, 2, 62))
for i = 2, 5 do alice:give(i, "item_score_" .. i) end
assert(not issue(16, 23007) and issue(16, 23058) and issue(16, 23059), "full inventory upgrade")
assert(not issue(17, 123456) and not issue(17, axe.index, nil, 1))
assert(not issue(17, axe.index, nil, 1, false), "no unit field and foreign item")
assert(not issue(17, axe.index, nil, 0, 61), "wrong seller entity")
axe.unsellable = true
assert(not issue(17, axe.index))
axe.unsellable = false
PlayerS[1].Lumber = 299
assert(not issue(17, axe.index) and PlayerS[1].Lumber == 299 and not saleThink)
PlayerS[1].Lumber = 600
assert(issue(17, axe.index, nil, 0, false), "right-click sale has no unit in the live order")
assert(not issue(17, axe.index) and PlayerS[1].Lumber == 300, "only one reservation per item")
assert(not issue(16, 23058) and not issue(16, 23059), "cannot consume the reserved component in an upgrade")
local saved = alice.slots[4]
axe.locked, alice.slots[4] = true, nil
assert(issue(16, 23058) and not issue(16, 23059), "buy a separate scroll while combination is locked")
axe.locked, alice.slots[4] = false, saved
paused = true
assert(saleThink() and PlayerS[1].Lumber == 300)
paused = false
alice:SwapItems(1, 3)
settleSale()
assert(PlayerS[1].Lumber == 600, "engine declined the sale, release crystals even if the item moved")
assert(issue(16, 23058), "declined sale must release item for combination")
assert(issue(17, axe.index))
alice:RemoveItem(axe)
settleSale()
assert(PlayerS[1].Lumber == 300 and not issue(17, axe.index), "successful sale charges once")
assert(filters:ModifyGoldFilter({player_id_const = 0, gold = 30, reason_const = 13}))
assert(PlayerS[1].MVP_TotalGold == 30)

local function target(index, team)
    return {SetAbsOrigin = function(self, p) self.point = p end, IsAlive = function(self) return not self.dead end,
        GetTeamNumber = function() return team end, HasAbility = function() return false end,
        entindex = function() return index end}
end
local function selectTarget(h, unit)
    h.slots = {}
    local item = h:give(4, "item_armament_39")
    item.cooldown = 100
    spells.item_armament_39({caster = h, target = unit, ability = item})
    assert(h.slots[4].name == "item_armament_40" and not h.slots[0], "preserve slot")
end
local function release(h, x)
    order = nil
    spells.item_armament_40({caster = h, target_points = {Vector(x, 0, 0)}, ability = h.slots[4]})
    assert(h.slots[4].name == "item_armament_39")
end
local a, b = target(101, 2), target(202, 3)
alice.slots = {}
-- 引擎拒售后，复核时权杖可能已切换施法阶段并替换了实体。
PlayerS[1].Lumber = 600
local staff = alice:give(4, "item_armament_39")
-- 脚本重载前的布尔标记仍由旧回调释放。不能换走被它核验的原物品。
staff._salePending = true
staff:StartCooldown(100)
spells.item_armament_39({caster = alice, target = a, ability = staff})
assert(alice.slots[4] == staff and IsValidEntity(staff) and staff:GetCooldownTimeRemaining() == 0)
staff._salePending = nil
assert(issue(17, staff.index))
spells.item_armament_39({caster = alice, target = a, ability = staff})
assert(alice.slots[4].name == "item_armament_40" and not IsValidEntity(staff))
settleSale()
assert(PlayerS[1].Lumber == 600, "a staff changing stage is not a completed sale")
assert(issue(17, alice.slots[4].index))
release(alice, 5)
settleSale()
assert(PlayerS[1].Lumber == 600 and alice.slots[4].name == "item_armament_39")
assert(issue(17, alice.slots[4].index))
alice:RemoveItem(alice.slots[4])
settleSale()
assert(PlayerS[1].Lumber == 300)

local original = alice:give(4, "item_armament_39")
alice.rejectAdd = "item_armament_40"
spells.item_armament_39({caster = alice, target = a, ability = original})
assert(alice.slots[4] == original and IsValidEntity(original), "failed staff swap must return original to same slot")
alice.rejectAdd = nil
selectTarget(alice, a)
selectTarget(bob, b)
now = 15
release(alice, -99)
assert(a.point.x == -99 and not b.point and order.UnitIndex == 101 and order.Position.x == 6400)
assert(alice.slots[4].time == 10 and alice.slots[4].cooldown == 95)
release(bob, 99)
assert(b.point.x == 99 and order.UnitIndex == 202 and order.Position.x == -6400)
selectTarget(alice, a)
a.dead = true
release(alice, 40)
assert(not order and a.point.x == -99, "expired target")
selectTarget(bob, b)
b.removed = true
release(bob, 50)
assert(not order and b.point.x == 99, "removed target")
alice:give(4, "item_armament_40")
release(alice, 20)
assert(not order, "orphaned second stage")
local stopped
spells.item_armament_13({caster = bob, target = {}, Mode = 1})
spells.item_armament_13({caster = bob, target = {StopSound = function() stopped = true end}, Mode = 2})
assert(stopped, "stop the loop even if the item was sold")
print("PASS armaments: 114 KV definitions, 37 recipes, inventory orders, independent teleport targets")

-- 升级前的卸下和队友的光环消失都不能撤销当前装备。模拟物品先于目标销毁的路径。
for _, id in ipairs({4, 16, 19, 23, 24, 25, 26, 33}) do
    local effect = spells["item_armament_" .. id]
    local name = "modifier_armament_" .. id .. "_buff"
    local owner = {GetPlayerOwnerID = function() return 0 end}
    local partner = {GetPlayerOwnerID = function() return 1 end}
    local receiver = {GetPlayerOwnerID = owner.GetPlayerOwnerID}
    function receiver:FindModifierByName(key)
        assert(key == name)
        return self.effect
    end
    function receiver:RemoveModifierByName(key)
        assert(self:FindModifierByName(key))
        self.effect = nil
    end
    local function item()
        return {ApplyDataDrivenModifier = function(self, caster, target, key)
            assert(caster == owner and target == receiver and key == name)
            target.effect = {GetCaster = function() return caster end, GetAbility = function() return self end}
        end}
    end
    local first, nextItem = item(), item()
    local function send(mode, hero, ability)
        effect({Mode = mode, caster = hero, ability = ability, target = receiver})
    end
    send(1, partner, first)
    assert(not receiver.effect)
    send(1, owner, first)
    assert(receiver.effect:GetAbility() == first)
    send(1, owner, nextItem)
    send(2, owner, first)
    send(2, partner, nextItem)
    assert(receiver.effect:GetAbility() == nextItem)
    nextItem.removed = true
    send(2, owner, nil)
    send(2, owner, nil)
    assert(not receiver.effect)
end
print("PASS eight armament auras: owner, late upgrade expiry, teammate and removed item")

-- 稀疏 PlayerS 与已销毁英雄句柄不得中断出兵军备分发，有效队友的二级军备仍须生效。
do
    local applyArmaments = require("systems/spawn_armaments")
    local applied = {}
    local teamItem = {
        GetName = function() return "item_armament_7_level2" end,
        GetSpecialValueFor = function() return 100 end,
        ApplyDataDrivenModifier = function(_, caster, target, modifier)
            applied[#applied + 1] = {caster = caster, target = target, modifier = modifier}
        end,
    }
    local validMate = {
        HasItemInInventory = function(_, name) return name == "item_armament_7_level2" end,
        GetItemInSlot = function(_, slot) return slot == 0 and teamItem or nil end,
    }
    local removedOwner = {
        removed = true,
        HasItemInInventory = function() error("should not query invalid owner") end,
    }
    local oldPlayerS, oldRandomInt, oldIsValid = PlayerS, RandomInt, IsValidEntity
    local removedOwnerChecks = 0
    local ok, err = pcall(function()
        PlayerS = {
            [1] = {Hero = removedOwner},
            [3] = {Hero = validMate},
        }
        IsValidEntity = function(e)
            if e == removedOwner then removedOwnerChecks = removedOwnerChecks + 1 end
            return oldIsValid(e)
        end
        RandomInt = function() return 0 end
        local unit = {}
        applyArmaments(unit, 1, DOTA_TEAM_GOODGUYS)
        assert(removedOwnerChecks == 1, "invalid owner hero checked " .. tostring(removedOwnerChecks) .. " times")
        applyArmaments(unit, 2, DOTA_TEAM_GOODGUYS)
        assert(#applied == 2)
        for _, hit in ipairs(applied) do
            assert(hit.caster == validMate and hit.target == unit and hit.modifier == "modifier_armament_7_buff")
        end

        -- Out-of-team owner fallback applies base item only and ignores _level2.
        local fallbackApplied = {}
        local function makeFallbackItem(name)
            return {
                GetName = function() return name end,
                GetSpecialValueFor = function() return 100 end,
                ApplyDataDrivenModifier = function(_, caster, dst, modifier)
                    fallbackApplied[#fallbackApplied + 1] = { caster = caster, target = dst, modifier = modifier }
                end,
            }
        end
        local fb7 = makeFallbackItem("item_armament_7_level2")
        local fb8 = makeFallbackItem("item_armament_8")
        local fbOwner = {
            GetItemInSlot = function(_, slot)
                if slot == 0 then return fb7 end
                if slot == 1 then return fb8 end
                return nil
            end,
        }
        PlayerS = { [5] = { Hero = fbOwner } }
        local fbUnit = {}
        applyArmaments(fbUnit, 5, DOTA_TEAM_GOODGUYS)
        assert(#fallbackApplied == 1)
        assert(fallbackApplied[1].caster == fbOwner and fallbackApplied[1].target == fbUnit and fallbackApplied[1].modifier == "modifier_armament_8_buff")
    end)
    PlayerS, RandomInt, IsValidEntity = oldPlayerS, oldRandomInt, oldIsValid
    if not ok then error(err, 0) end

    -- Single-pass scan: never calls HasItemInInventory, teammate level2 overrides earlier owner base, last slot wins.
    local applied2 = {}
    local function makeItem(name, tag)
        return {
            tag = tag,
            GetName = function() return name end,
            GetSpecialValueFor = function() return 100 end,
            ApplyDataDrivenModifier = function(self, caster, dst, modifier)
                applied2[#applied2 + 1] = { item = self.tag, caster = caster, target = dst, modifier = modifier }
            end,
        }
    end
    local mate7 = makeItem("item_armament_7_level2", "mate7_l2")
    local owner7a, owner7b = makeItem("item_armament_7", "owner7_0"), makeItem("item_armament_7", "owner7_5")
    local owner8a, owner8b = makeItem("item_armament_8", "owner8_0"), makeItem("item_armament_8", "owner8_4")
    local mateHero = {
        HasItemInInventory = function() error("must not call HasItemInInventory during single-pass scan") end,
        GetItemInSlot = function(_, slot) return slot == 0 and mate7 or nil end,
    }
    local ownerSlots = { [0] = owner7a, [1] = owner8a, [4] = owner8b, [5] = owner7b }
    local ownerSlotReads = 0
    local ownerHero = {
        HasItemInInventory = function() error("must not call HasItemInInventory during single-pass scan") end,
        GetItemInSlot = function(_, slot) ownerSlotReads = ownerSlotReads + 1; return ownerSlots[slot] end,
    }
    oldPlayerS, oldRandomInt = PlayerS, RandomInt
    PlayerS = { [1] = { Hero = mateHero }, [2] = { Hero = ownerHero } }
    RandomInt = function() return 0 end
    local unit2 = {}
    applyArmaments(unit2, 2, DOTA_TEAM_GOODGUYS)
    PlayerS, RandomInt = oldPlayerS, oldRandomInt
    assert(ownerSlotReads == 6, "expected 6 GetItemInSlot calls on owner, got " .. tostring(ownerSlotReads))
    assert(#applied2 == 2)
    assert(applied2[1].item == "mate7_l2" and applied2[1].caster == mateHero and applied2[1].modifier == "modifier_armament_7_buff")
    assert(applied2[2].item == "owner8_4" and applied2[2].caster == ownerHero and applied2[2].modifier == "modifier_armament_8_buff")
end
print("PASS spawn armaments: sparse PlayerS, invalid hero handles and single-pass inventory scan")
