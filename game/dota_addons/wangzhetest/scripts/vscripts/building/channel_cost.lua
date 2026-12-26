local goldLedger = require("core/gold")
local Channel = {}

-- 记录挂在施法单位上，脚本重载不丢失。结算前先取走，防止 Stop 或移除技能重入。
local function take(keys, kind)
	local caster = keys.caster
	if not IsValidEntity(caster) then return end
	local cost = caster._upgradeCost
	if not cost or cost.ability ~= keys.ability or (kind and cost.kind ~= kind) then return end
	caster._upgradeCost = nil
	return cost
end

function Channel.refund(cost)
	if not cost or cost.refunded then return end
	cost.refunded = true
	if IsValidEntity(cost.ability) then
		if cost.gold > 0 then cost.ability._upgradeRefunded = true end
		cost.ability:EndCooldown()
	end
	if cost.release then cost.release(cost) end
	if cost.gold > 0 then goldLedger.credit(cost.pid, cost.gold) end
	if cost.lumber then cost.player.Lumber = cost.player.Lumber + cost.lumber end
	if cost.food then cost.player.CurFood = cost.player.CurFood - cost.food end
end

function Channel.cancel(keys)
	Channel.refund(take(keys))
end

function Channel.start(keys, kind, validate)
	local caster, ability = keys.caster, keys.ability
	if not IsValidEntity(caster) or not IsValidEntity(ability) then return end
	local pid = caster:GetPlayerOwnerID()
	-- 这里的扣金升级在 OnSpellStart 前已进入冷却，退款会清除冷却。
	-- 重放不会重新启动冷却，同帧收入也不会影响真正的再次施法。
	if ability._upgradeRefunded or ability._upgradeRefusal then
		if ability:IsCooldownReady() then return end
		ability._upgradeRefunded = nil
		ability._upgradeRefusal = nil -- 热载前已结算的拒付记录
	end
	local pending = caster._upgradeCost
	if pending then
		if pending.ability == ability then return end
		-- 一个单位同时只能引导一个技能。新技能开始时旧的中断事件可能尚未到达。
		caster._upgradeCost = nil
		Channel.refund(pending)
	end
	if not pid or pid < 0 then
		caster:Stop()
		return
	end
	local position = PlayerCalc:GetPlayerPositionByID(pid)
	local player = position and PlayerS[position]
	local level = ability:GetLevel()
	local cost = {
		pid = pid, position = position, player = player, ability = ability,
		kind = kind or ability:GetAbilityName(), level = level, gold = ability:GetGoldCost(level - 1),
	}
	local reason, lumber, food
	if player and validate then reason, lumber, food = validate(cost, keys) end
	if not player or reason then
		-- OnSpellStart 前引擎已扣金币。未通过校验时只退金币，不预扣水晶或人口。
		Channel.refund(cost)
		if reason then HudFeedback:ShowMessage(pid, reason, "General.NoGold") end
		caster:Stop()
		return
	end
	cost.lumber, cost.food = lumber, food
	if lumber then player.Lumber = player.Lumber - lumber end
	if food then player.CurFood = player.CurFood + food end
	caster._upgradeCost = cost
	return cost
end

function Channel.finish(keys, kind)
	local cost = take(keys, kind)
	if not cost then return end
	if not IsValidEntity(cost.ability) or keys.caster:GetPlayerOwnerID() ~= cost.pid
		or PlayerS[cost.position] ~= cost.player then
		Channel.refund(cost)
		return
	end
	if cost.release then cost.release(cost) end
	return cost
end

return Channel
