-- 7052 实机读到的两组血量。GetHealthPercent() 只返回整数，不能用它反算当前生命。
package.path = "game/dota_addons/wangzhetest/scripts/vscripts/?.lua;" .. package.path
function IsServer() return true end
function IsValidEntity(u) return u and not u.removed end
function class(t) return t end
local spells = require("abilities/armaments")
require("modifiers/modifier_boss_levelup_aura")

local function creature(base, maximum, hp, immediate)
    local u = {base = base, max = maximum, hp = hp, scale = 0.75, ctx = {}}
    function u:IsAlive() return self.hp > 0 end
    function u:GetHealth() return self.hp end
    function u:GetHealthPercent() return math.floor(self.hp * 100 / self.max) end
    function u:GetBaseMaxHealth() return self.base end
    function u:GetMaxHealth() return self.max end
    function u:SetBaseMaxHealth(n)
        if immediate then self.max = self.max + n - self.base end
        self.base = n
    end
    function u:SetMaxHealth(n)
        self.max, self.hp = n, math.min(self.hp, n)
    end
    function u:SetHealth(n)
        assert(self:IsAlive() and n > 0 and n <= self.max and math.floor(n) == n)
        self.hp = n
    end
    function u:GetModelScale() return self.scale end
    function u:SetModelScale(n) self.scale = n end
    function u:GetContext(k) return self.ctx[k] end
    function u:SetContextNum(k, v) self.ctx[k] = v end
    return u
end

for _, immediate in ipairs({false, true}) do
    local u = creature(4600, 4600, 3874, immediate)
    local function apply(bonus)
        local item = {GetSpecialValueFor = function(_, key) assert(key == "health") return bonus end}
        spells.item_armament_5({target = u, ability = item, Mode = 1})
    end
    local function remove() spells.item_armament_5({target = u, Mode = 2}) end
    apply(600)
    assert(u.hp == 4379 and u.max == 5200 and u.base == 5200 and u.scale == 1)
    apply(600)
    assert(u.max == 5200 and u.scale == 1)
    remove()
    remove()
    assert(u.hp == 3874 and u.max == 4600 and u.base == 4600 and u.scale == 0.75)
    apply(1200)
    u.hp = 2900
    remove()
    assert(u.hp == 2300)
    apply(2400)
    u.hp = 0
    remove()
    assert(u.hp == 0 and u.scale == 0.75 and u.max == 4600)
    u = creature(4900, 5000, 4877, immediate)
    local buff = setmetatable({GetParent = function() return u end}, {__index = modifier_boss_levelup_aura_buff})
    for i = 1, 30 do
        buff:_ApplyHealthBonus(70)
        buff:_ApplyHealthBonus(70)
        assert(u.hp == 4945 and u.max == 5070 and u.base == 4970)
        buff:_ApplyHealthBonus(0)
        assert(u.hp == 4877 and u.max == 5000 and u.base == 4900)
    end
    u.hp = 1
    buff:_ApplyHealthBonus(350)
    buff:_ApplyHealthBonus(0)
    assert(u.hp == 1)
    u.removed = true
    remove()
end

for _, id in ipairs({4, 5, 10, 16, 19, 20, 23, 24, 25, 26, 31, 33, 34, 35, 37}) do
    for mode = 0, 2 do
        spells["item_armament_" .. id]({Mode = mode})
    end
end

-- GetAuraEntityReject caches eligibility per unit handle and handles nil/null safely.
do
    local function makeProbe(name, isNull)
        local p = { calls = 0 }
        function p:IsNull() return isNull == true end
        function p:GetUnitName()
            assert(not isNull, "must not query unit name on null handle")
            self.calls = self.calls + 1
            return name
        end
        return p
    end
    local soldier = makeProbe("npc_unit_Q1_00_BZ")
    local guard = makeProbe("npc_unit_huweidui_left_BZ")
    local nullUnit = makeProbe("npc_unit_Q1_00_BZ", true)
    for _ = 1, 5 do
        assert(modifier_boss_levelup_aura:GetAuraEntityReject(soldier) == true)
        assert(modifier_boss_levelup_aura:GetAuraEntityReject(guard) == false)
        assert(modifier_boss_levelup_aura:GetAuraEntityReject(nil) == true)
        assert(modifier_boss_levelup_aura:GetAuraEntityReject(nullUnit) == true)
    end
    assert(soldier.calls == 1 and guard.calls == 1)
end

print("PASS creature health: armament tiers, aura refreshes, damage, removal, death, missing entities and cached aura reject")
