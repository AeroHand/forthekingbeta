if DamageManager == nil then
	DamageManager = {}
end

local function absorbSpell(target, damage, modifier, context)
	if not target:HasModifier(modifier) then return damage end
	local absorb = target:GetContext(context) or 0
	if absorb <= 0 then return damage end
	absorb = absorb - damage
	target:SetContextNum(context, absorb, 0)
	if absorb <= 0 then target:RemoveModifierByName(modifier) end
	return math.max(0, -absorb)
end

local _dmgPool = {}
local _dmgDepth = 0

local function applyPooledDamage(target, caster, amount, damageType)
	_dmgDepth = _dmgDepth + 1
	local tbl = _dmgPool[_dmgDepth]
	if not tbl then
		tbl = {}
		_dmgPool[_dmgDepth] = tbl
	end
	tbl.victim = target
	tbl.attacker = caster
	tbl.damage = amount
	tbl.damage_type = damageType
	local ok, err = pcall(ApplyDamage, tbl)
	tbl.victim = nil
	tbl.attacker = nil
	_dmgDepth = _dmgDepth - 1
	if not ok then
		error(err, 0)
	end
end

function DamageManager:SpellDamage(caster, target, damage)
	if damage == nil or damage <= 0 or not IsValidEntity(caster) or not IsValidEntity(target)
		or (target.IsAlive and not target:IsAlive()) then
		return
	end
	if CombatSystem and CombatSystem.AbsorbX5Shields then
		damage = CombatSystem:AbsorbX5Shields(target, damage)
	else
		damage = absorbSpell(target, damage, "modifier_jn_X5_00c_buff", "jn_X5_00c_absorb")
		if damage > 0 then
			damage = absorbSpell(target, damage, "modifier_jn_X5_10c_buff", "jn_X5_10c_absorb")
		end
	end
	if damage > 0 then
		applyPooledDamage(target, caster, damage, DAMAGE_TYPE_MAGICAL)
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

local function getValidAandD(unit)
	if GetAandDSystemUnchecked then
		return GetAandDSystemUnchecked(unit)
	end
	return GetAandDSystem and GetAandDSystem(unit) or nil
end

function DamageManager:CustomDamage(caster, target, a_type, base_damage, isattack)
	if base_damage == nil or not IsValidEntity(caster) or not IsValidEntity(target)
		or (target.IsAlive and not target:IsAlive()) then
		return
	end
	local damageType = DAMAGE_TYPE_PHYSICAL
	if not isattack then
		local defense = getValidAandD(target)
		local offense = getValidAandD(caster)
		if defense and offense then
			-- 双方都有攻防记录时，溅射按既有公式一次结算，避免再次触发普攻效果。
			local attackType = offense.AttackType or offense:GetAttackType()
			local resistance = defense.Resistance and defense.Resistance[attackType]
			if resistance == nil then
				resistance = defense:GetAttacktypeResistance(attackType)
			end
			base_damage = base_damage * (1 - CalculateArmorResistance(target)) * (1 - resistance)
			damageType = DAMAGE_TYPE_PURE
		else
			-- 非战斗实体没有攻防记录。先验证敌我和免疫，再交由引擎计算物理护甲。
			if UnitFilter(target, DOTA_UNIT_TARGET_TEAM_ENEMY,
				DOTA_UNIT_TARGET_HERO + DOTA_UNIT_TARGET_BASIC + DOTA_UNIT_TARGET_BUILDING,
				DOTA_UNIT_TARGET_FLAG_NOT_ATTACK_IMMUNE, caster:GetTeamNumber()) ~= UF_SUCCESS then
				return
			end
			if defense then
				local resistance = defense:GetAttacktypeResistance(defense:TransAttackType(a_type)) or 0
				base_damage = base_damage * (1 - resistance)
			end
		end
	end
	applyPooledDamage(target, caster, base_damage, damageType)
end
