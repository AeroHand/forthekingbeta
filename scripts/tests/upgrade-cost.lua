-- Lua 5.3+，从仓库根运行 lua scripts/tests/upgrade-cost.lua。引擎在 OnSpellStart 前扣金币并启动冷却。
package.path = "game/dota_addons/wangzhetest/scripts/vscripts/?.lua;" .. package.path
local gold, player, caster, lastMessage, spawn, failSpawn
local upgrade = require("building/upgrades")
local banner = require("building/banner")
function IsValidEntity(e) return e ~= nil and not e.removed end
PlayerCalc = {GetPlayerPositionByID = function(_, pid) if pid == 0 then return 1 end end}
PlayerResource = {
    GetTeam = function() return 2 end,
    GetGold = function() return gold + 25 end,
    GetUnreliableGold = function() return gold end,
    GetReliableGold = function() return 25 end,
    SetGold = function(_, pid, balance, reliable)
        assert(pid == 0 and reliable == false)
        gold = balance
    end,
}
HudFeedback = {ShowMessage = function(_, _, reason) lastMessage = reason end}
AbilityManager = {AddAndSet = function(_, unit, name) unit:AddAbility(name) end}
Entities = {FindByName = function(_, _, name)
    assert(name == "player_1_farmer_" .. (player.FarmerNum + 1))
    return spawn
end}
UnitManager = {CreateUnitByName = function(_, name, point, _, pid, team)
    assert(name == "npc_dummy_farmer" and point == 42 and pid == 0 and team == 2)
    if not failSpawn then return {} end
end}

local function ability(name, price, crystal, level)
    local a = {name = name, price = price, mana = crystal, level = level or 1, resets = 0}
    function a:GetLevel() return self.level end
    function a:SetLevel(n) self.level = n end
    function a:GetGoldCost(index) assert(index == self.level - 1); return self.price end
    function a:GetManaCost(index) assert(index == self.level - 1); return self.mana end
    function a:GetAbilityName() return self.name end
    function a:IsCooldownReady() return not self.cooling end
    function a:EndCooldown() self.resets = self.resets + 1; self.cooling = false end
    return a
end
local function reset()
    gold, lastMessage, failSpawn = 5000, nil, false
    spawn = {GetAbsOrigin = function() return 42 end}
    player = {playerid = 0, Lumber = 2000, CurFood = 1, FullFood = 16, Tech = 0, TechLevel = 0,
        Score = 3000, FarmerNum = 1, Farmer = {}, ItemNum = 0}
    PlayerS = {player}
    caster = {mana = 40, stops = 0, pid = 0}
    function caster:GetPlayerOwnerID() return self.pid end
    function caster:Stop()
        self.stops = self.stops + 1
        if self.onStop then self.onStop() end
    end
    function caster:RemoveAbility(name) self.removedName = name end
    function caster:AddAbility(name) self.next = ability(name, 0, 0) end
    function caster:FindAbilityByName(name) assert(self.next.name == name); return self.next end
    function caster:GetManaPercent() return self.mana end
    function caster:GetMana() return self.mana end
    function caster:SetMana(amount) self.mana = amount end
    function caster:EmitSound() end
end
local function begin(start, a, syncCancel)
    local keys = {caster = caster, ability = a, cost = 30, upfoodcount = 8}
    caster.onStop = syncCancel and function() syncCancel(keys) end
    gold = gold - a.price
    a.cooling = true
    start(keys)
    caster.onStop = nil
    return keys
end

-- 拒绝必须在 Stop 返回时结清，即便 OnChannelInterrupted 延后或重复投递。
for _, sync in ipairs({false, true}) do
    reset()
    player.Lumber = 40
    local k = begin(upgrade.UpFoodStart, ability("Up_Food1", 30, 60), sync and upgrade.cancelUpgrade)
    assert(player.Lumber == 40 and gold == 5000, "rejected upgrade charged before interruption")
    upgrade.UpFoodStart(k)
    upgrade.UpFoodStart({caster = caster, ability = k.ability})
    assert(gold == 5000, "replayed rejected start produced gold")
    upgrade.cancelUpgrade(k)
    upgrade.UpFoodSuccess(k)
    assert(player.Lumber == 40 and gold == 5000 and player.FullFood == 16 and k.ability.resets == 1)
    assert(lastMessage == "#NoEnoughLumber" and caster.stops == 1)
    begin(upgrade.UpFoodStart, k.ability)
    assert(caster.stops == 2 and gold == 5000, "a new charge in the same tick needs its own refund")
    player.Lumber = 100
    local funded = begin(upgrade.UpFoodStart, k.ability)
    upgrade.UpFoodSuccess(funded)
    assert(player.FullFood == 24 and gold == 4970 and player.Lumber == 40)
end
-- 同一帧的收入既可能让重放看似新扣款，也可能让真实预扣前后余额相同。
reset()
player.Lumber = 40
local short = begin(upgrade.UpFoodStart, ability("Up_Food1", 30, 60))
gold = gold + 1
upgrade.UpFoodStart(short)
upgrade.UpFoodStart({caster = caster, ability = short.ability})
assert(gold == 5001 and caster.stops == 1, "income made a rejected order pay twice")
gold, player.Lumber = gold + 29, 100
local paid = begin(upgrade.UpFoodStart, short.ability)
upgrade.UpFoodSuccess(paid)
assert(gold == 5000 and player.Lumber == 40 and player.FullFood == 24)
reset()
player.Score, player.Lumber = 500, 150
local denied = begin(upgrade.UpTechStart, ability("Up_Tech1", 100, 100))
gold = gold + 100
begin(upgrade.UpTechStart, denied.ability)
assert(gold == 5100 and caster.stops == 2 and not caster._upgradeCost, "100 gold wave income hid a fresh payment")

reset()
player.Lumber = 40
local old = ability("Up_Food1", 30, 60)
old._upgradeRefusal = {pid = 0, time = 99, balance = 5000}
upgrade.UpFoodStart({caster = caster, ability = old})
assert(gold == 5000 and caster.stops == 0, "replaying a pre-reload refusal credited another refund")
begin(upgrade.UpFoodStart, old)
assert(gold == 5000 and caster.stops == 1)

reset()
player.Lumber = 0
begin(upgrade.UpFoodStart, ability("Up_Food2", 65, 130), upgrade.cancelUpgrade)
assert(caster.stops == 1 and lastMessage == "#NeedTechLevel1" and gold == 5000)

-- 实际预扣值随实体保留，热载、等级变化、另一个技能的迟到回调都不能重算或重复退款。
reset()
local research = begin(upgrade.startResearch, ability("techlevel_1", 550, 550))
upgrade.startResearch(research)
assert(player.Lumber == 1450 and gold == 4450)
research.ability.price, research.ability.mana = 1700, 1700
package.loaded["building/upgrades"], package.loaded["building/channel_cost"] = nil, nil
upgrade = require("building/upgrades")
upgrade.cancelUpgrade(research)
upgrade.cancelUpgrade(research)
assert(player.Lumber == 2000 and gold == 5000 and research.ability.resets == 1)
local tech = begin(upgrade.UpTechStart, ability("Up_Tech1", 100, 100))
upgrade.cancelUpgrade(research)
upgrade.UpTechLevelSuccess1(research)
assert(player.Lumber == 1900 and gold == 4900)
upgrade.UpTechSuccess(tech)
upgrade.UpTechSuccess(tech)
upgrade.cancelUpgrade(tech)
assert(player.Tech == 1 and player.Lumber == 1900 and gold == 4900 and tech.ability.level == 2)

-- 切换引导时即使中断回调迟到，也应只保留新指令的消耗。换主后旧研究不能再生效。
reset()
research = begin(upgrade.startResearch, ability("techlevel_1", 550, 550))
tech = begin(upgrade.UpTechStart, ability("Up_Tech1", 100, 100))
upgrade.cancelUpgrade(research)
upgrade.UpTechLevelSuccess1(research)
assert(player.Lumber == 1900 and gold == 4900 and research.ability.resets == 1)
caster.pid = 1
upgrade.UpTechSuccess(tech)
upgrade.cancelUpgrade(tech)
assert(player.Lumber == 2000 and gold == 5000 and player.Tech == 0)

reset()
local stale = {caster = caster, ability = nil}
upgrade.startResearch(stale)
upgrade.cancelUpgrade(stale)
upgrade.UpTechLevelSuccess1(stale)
assert(player.TechLevel == 0 and player.Lumber == 2000 and gold == 5000)

reset()
local lock = {GetName = function() return "item_score_5" end}
player.Hero = {GetItemInSlot = function(_, i) if i == 3 then return lock end end,
    RemoveItem = function(_, item) assert(item == lock); lock = nil end}
research = begin(upgrade.startResearch, ability("techlevel_1", 550, 550))
upgrade.UpTechLevelSuccess1(research)
upgrade.UpTechLevelSuccess1(research)
upgrade.cancelUpgrade(research)
assert(player.TechLevel == 1 and player.ItemNum == 1 and caster.next.name == "techlevel_2")
assert(gold == 4450 and player.Lumber == 1450)

-- 保持原来的科技链、人口升级幅度及拒绝阈值。
for _, level in ipairs({3, 7}) do
    reset()
    player.Tech, player.TechLevel = level, 2
    tech = begin(upgrade.UpTechStart, ability(level == 3 and "Up_Tech1" or "Up_Tech3", 250, 130))
    upgrade.UpTechSuccess(tech)
    assert(caster.next.name == "Up_Tech3" and player.Tech == level + 1)
end
reset()
player.FullFood, player.TechLevel = 280, 2
local food = begin(upgrade.UpFoodStart, ability("Up_Food3", 120, 240, 5))
food.upfoodcount = 24
upgrade.UpFoodSuccess(food)
upgrade.UpFoodSuccess(food)
begin(upgrade.UpFoodStart, food.ability, upgrade.cancelUpgrade)
assert(player.FullFood == 304 and lastMessage == "#MaxFullFood" and player.Lumber == 1760 and gold == 4880)

reset()
player.FullFood = 1
local worker = begin(upgrade.UpFarmerStart, ability("Up_Farmer", 70, 0))
upgrade.UpFarmerCancel(worker)
assert(player.CurFood == 1 and player.FarmerNum == 1 and gold == 5000)
player.FullFood = 16
worker = begin(upgrade.UpFarmerStart, worker.ability)
assert(player.CurFood == 2 and gold == 4930)
upgrade.UpFarmerCancel(worker)
upgrade.UpFarmerCancel(worker)
upgrade.UpFarmerSuccess(worker)
assert(player.CurFood == 1 and gold == 5000 and #player.Farmer == 0)
for _, missing in ipairs({"entity", "unit", "none"}) do
    reset()
    if missing == "entity" then spawn = nil end
    failSpawn = missing == "unit"
    worker = begin(upgrade.UpFarmerStart, ability("Up_Farmer", 70, 0))
    upgrade.UpFarmerSuccess(worker)
    upgrade.UpFarmerSuccess(worker)
    upgrade.UpFarmerCancel(worker)
    local billed = missing == "none" and 1 or 0
    assert(#player.Farmer == billed and player.FarmerNum == 1 + billed and player.CurFood == 1 + billed)
    assert(gold == 5000 - billed * 70)
end

reset()
local mana = begin(banner.bannaer_remanaStart, ability("banner_remana", 0, 0))
mana.cost = 999
banner.bannaer_remanaCancel(mana)
banner.bannaer_remanaCancel(mana)
banner.bannaer_remanaSuccess(mana)
assert(player.Lumber == 2000 and caster.mana == 40)
mana = begin(banner.bannaer_remanaStart, mana.ability)
banner.bannaer_remanaSuccess(mana)
banner.bannaer_remanaSuccess(mana)
banner.bannaer_remanaCancel(mana)
assert(player.Lumber == 1970 and caster.mana == 50)
caster.mana = 100
begin(banner.bannaer_remanaStart, mana.ability, banner.bannaer_remanaCancel)
assert(player.Lumber == 1970 and lastMessage == "#BannerManaMax")
local flag = begin(banner.banner_lvlupStart, ability("banner_lvlup", 200, 0))
banner.banner_lvlupCancel(flag)
banner.banner_lvlupCancel(flag)
assert(gold == 5000)
flag = begin(banner.banner_lvlupStart, flag.ability)
banner.banner_lvlupSuccess(flag)
banner.banner_lvlupCancel(flag)
assert(caster.next.name == "banner_slow" and gold == 4800)
print("PASS upgrade costs: rejected, interrupted, stale, reloaded and successful research, food, tech, worker and banner")
