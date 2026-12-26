-- 现版 PlayerResource 的 SetGold 写入单独的账户，不是将总余额设为该数。
package.path = "game/dota_addons/wangzhetest/scripts/vscripts/?.lua;" .. package.path
local gold = require("core/gold")
local unreliable, reliable
PlayerResource = {}
function PlayerResource:GetUnreliableGold(id) assert(id == 3) return unreliable end
function PlayerResource:GetReliableGold(id) assert(id == 3) return reliable end
function PlayerResource:SetGold(id, n, safe)
    assert(id == 3 and n >= 0)
    if safe then reliable = math.floor(n) else unreliable = math.floor(n) end
end

for _, first in ipairs({0, 1, 125, 700}) do
    for _, second in ipairs({0, 1, 125, 700}) do
        for _, delta in ipairs({0, 1, 3, 125, 700, 701, 1400, 2000}) do
            unreliable, reliable = first, second
            local ok = gold.spend(3, delta)
            if first + second < delta then
                assert(not ok and unreliable == first and reliable == second)
            else
                assert(ok and unreliable + reliable == first + second - delta)
                assert(unreliable == math.max(0, first - delta))
            end
            local before, safe = unreliable + reliable, reliable
            gold.credit(3, delta)
            assert(unreliable + reliable == before + delta and reliable == safe)
        end
    end
end
unreliable, reliable = 1312, 125
gold.credit(3, 10)
assert(unreliable + reliable == 1447)
gold.credit(3, 2.5)
assert(unreliable == 1324 and reliable == 125)
print("PASS gold: 128 mixed balances, no duplicate reliable gold, fractional bounties")
