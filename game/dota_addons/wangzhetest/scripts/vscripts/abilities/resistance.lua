-- 短效抗性必须由创建者和移除者使用同一个来源键。单位回收时 OnDestroy
-- 可能晚于攻防记录，技能卸载也可能早于效果移除。
local function modify(unit, keys, damageType, name, fixed)
	local record = GetAandDSystem(unit)
	if not record then return end
	if keys.Mode == 2 then
		record:RemoveAttacktypeResistance(damageType, name)
	elseif IsValidEntity(keys.ability) then
		local ratio = fixed or keys.ability:GetSpecialValueFor("resistance") * 0.01
		record:AddAttacktypeResistance(damageType, ratio, name)
	end
end

return modify
