-- 只清理本次显式创建且未能登记的单位。KV 的 Spawn 回调接收引擎已有实体。
return function(caster, name, origin, summoner)
	local unit = CreateUnitByName(name, origin, true, caster, caster, caster:GetTeamNumber())
	if not IsValidEntity(unit) then return nil end
	if UnitManager:SummonUnit(summoner or caster, unit) then return unit end
	unit:RemoveSelf()
	return nil
end
