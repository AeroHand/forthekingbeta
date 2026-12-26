if DamageManager == nil then
	DamageManager = {}
end
--技能伤害，即技能的伤害
function DamageManager:SpellDamage( caster, target, damage)
	if caster == nil or target == nil or damage == nil then
		return
	end
	if target:HasModifier("modifier_jn_X5_00c_buff") then
		local absorb = target:GetContext("jn_X5_00c_absorb")
		if absorb > 0 then
			absorb = absorb - damage
			target:SetContextNum("jn_X5_00c_absorb", absorb, 0)
			damage = math.max(0,-absorb)
			if absorb <= 0 then
				target:RemoveModifierByName("modifier_jn_X5_00c_buff")
			end
		end
	end
	if target:HasModifier("modifier_jn_X5_10c_buff") then
		local absorb = target:GetContext("jn_X5_10c_absorb")
		if absorb > 0 then
			absorb = absorb - damage
			target:SetContextNum("jn_X5_10c_absorb", absorb, 0)
			damage = math.max(0,-absorb)
			if absorb <= 0 then
				target:RemoveModifierByName("modifier_jn_X5_10c_buff")
			end
		end
	end
	if damage > 0 then
		local damageTable =
		{
			victim = target,
			attacker = caster,
			damage = damage,
			damage_type = DAMAGE_TYPE_MAGICAL,
		}
		ApplyDamage(damageTable)
	end
end
function CalculateArmorResistance(target)
	local armor = target:GetPhysicalArmorValue(false)
	if armor >= 0 then
		return (armor*0.06)/(1+armor*0.06)
	else
		return (armor*0.06)/(1-armor*0.06)
	end
end
function DamageManager:CustonDamage( caster, target, a_type, base_damage, isattack )

	local pure_damage = base_damage
	local damageTable
	if isattack then
		damageTable =
		{
			victim = target,
			attacker = caster,
			damage = pure_damage,
			damage_type = DAMAGE_TYPE_PHYSICAL,
		}
	else
		local damaged_unit_AandD = GetAandDSystem(target)
		local source_unit_AandD = GetAandDSystem(caster)
		local resistance = damaged_unit_AandD:GetAttacktypeResistance(source_unit_AandD:GetAttackType())
		damageTable =
		{
			victim = target,
			attacker = caster,
			damage = pure_damage*(1-CalculateArmorResistance(target))*(1-resistance),
			damage_type = DAMAGE_TYPE_PURE,
		}
	end
	ApplyDamage(damageTable)
end
