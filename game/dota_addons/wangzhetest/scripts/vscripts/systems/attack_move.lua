local AttackMove = {}

-- 命令可能在下一帧才执行，每个单位必须持有独立的指令和向量。
function AttackMove.order(index, point)
	return {
		UnitIndex = index,
		OrderType = DOTA_UNIT_ORDER_ATTACK_MOVE,
		AbilityIndex = 0,
		Position = point,
		Queue = 0,
	}
end

function AttackMove.alongLane(unit, origin, offset, limit)
	local point = Vector(offset, 0, 0) + origin
	point.x = math.max(-limit, math.min(point.x, limit))
	return AttackMove.order(unit:entindex(), point)
end

return AttackMove
