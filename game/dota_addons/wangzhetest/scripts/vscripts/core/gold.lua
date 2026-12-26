-- GetGold 返回两个账户的总额，SetGold 只写指定账户。回合、奖励和退款
-- 仍进不可靠金币，消费先扣不可靠金币，不把已有的可靠金币重复计入余额。
local Gold = { STARTING_GOLD = 700 }

function Gold.credit(pid, amount)
    local balance = PlayerResource:GetUnreliableGold(pid)
    PlayerResource:SetGold(pid, balance + amount, false)
end

function Gold.spend(pid, amount)
    local balance = PlayerResource:GetUnreliableGold(pid)
    if balance >= amount then
        PlayerResource:SetGold(pid, balance - amount, false)
    else
        local reliable = PlayerResource:GetReliableGold(pid)
        local rest = amount - balance
        if reliable < rest then return false end
        PlayerResource:SetGold(pid, 0, false)
        PlayerResource:SetGold(pid, reliable - rest, true)
    end
    return true
end

return Gold
