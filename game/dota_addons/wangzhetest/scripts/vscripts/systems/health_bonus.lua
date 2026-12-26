-- 生物的常驻生命加成按进入事件时的实际血量等比换算。
-- GetHealthPercent 会丢失小数；SetBaseMaxHealth 也可能在当前帧同步上限。
return function(unit, delta)
	if delta == 0 then return end
	local base, maximum, hp = unit:GetBaseMaxHealth(), unit:GetMaxHealth(), unit:GetHealth()
	local nextMax = math.max(1, maximum + delta)
	unit:SetBaseMaxHealth(math.max(1, base + delta))
	unit:SetMaxHealth(nextMax)
	if hp > 0 and maximum > 0 and unit:IsAlive() then
		local scaled = math.floor(hp * nextMax / maximum + 0.5)
		unit:SetHealth(math.min(nextMax, math.max(1, scaled)))
	end
end
