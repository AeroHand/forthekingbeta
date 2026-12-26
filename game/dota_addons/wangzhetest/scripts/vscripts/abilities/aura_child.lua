-- 同名子增益可能已经换了来源。装备升级只允许旧物品撤销自己的加成。
-- 多个同名单位共享一个原生光环时，最后离开的施法者未必是首次施加增益的单位。
return function(keys, buff, sharedAura)
	local target = keys.target
	local active = target:FindModifierByName(buff)
	if not active then return end
	local owner, ability = active:GetCaster(), active:GetAbility()
	if (IsValidEntity(owner) and owner ~= keys.caster)
		or (IsValidEntity(ability) and ability ~= keys.ability) then
		if not sharedAura or target:HasModifier(sharedAura) then return end
	end
	target:RemoveModifierByName(buff)
end
