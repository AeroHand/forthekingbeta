local targeting = require("abilities/targeting")
local M = {}

function M.jn_W1_11(keys)
	local caster = keys.caster
	local target = keys.target
	local damage = keys.Damage
	local ab = keys.ability
	local particleId = ParticleManager:CreateParticle("particles/units/heroes/hero_techies/techies_land_mine_explode.vpcf", PATTACH_ABSORIGIN, target)
	ParticleManager:SetParticleControlEnt(particleId,0,target,PATTACH_POINT,"attach_hitloc",target:GetOrigin(),true)
	ParticleManager:ReleaseParticleIndex(particleId)
	local targets = FindUnitsInRadius(caster:GetTeamNumber(), target:GetOrigin(), nil, ab:GetSpecialValueFor("radius"), DOTA_UNIT_TARGET_TEAM_ENEMY, DOTA_UNIT_TARGET_BASIC+DOTA_UNIT_TARGET_HERO, DOTA_UNIT_TARGET_FLAG_NOT_ATTACK_IMMUNE, 0, true)
	for i,unit in pairs(targets) do
		if unit ~= target then
			DamageManager:CustonDamage(caster,unit,UnitManager:GetAttackTypeFromName(caster:GetUnitName()),damage*ab:GetSpecialValueFor("damagepercent")*0.01,false)
		end
	end
end

function M.jn_W2_10a_1(keys)
	local caster = keys.caster
	local ab = keys.ability
	if caster:GetHealthPercent() >= 50 then
		ab:ApplyDataDrivenModifier(caster, caster, keys.ModiferName, nil)
		caster:SetRangedProjectileName("particles/units/heroes/hero_huskar/huskar_burning_spear.vpcf")
	else
		caster:SetRangedProjectileName("particles/units/heroes/hero_huskar/huskar_base_attack.vpcf")
	end
end

function M.jn_W2_10a_2(keys)
	local caster = keys.caster
	local target = keys.target
	local ab = keys.ability
	caster:SetHealth(math.max(caster:GetHealth()-ab:GetSpecialValueFor("damage"),1))
	local damageTable={
		victim=target,
		attacker=caster,
		damage=ab:GetSpecialValueFor("damage"),
		damage_type=DAMAGE_TYPE_PURE
		}
	ApplyDamage(damageTable)
end

function M.jn_W2_10b(keys)
	local caster = keys.caster
	local ab = keys.ability
	if keys.Mode == 1 then
		GetAandDSystem(caster):AddAttacktypeResistance("magic",ab:GetSpecialValueFor("resistance")*0.01,ab:GetAbilityName())
	end
	if keys.Mode == 2 then
		GetAandDSystem(caster):RemoveAttacktypeResistance("magic",ab:GetAbilityName())
	end
end

function M.jn_W3_10(keys)
	local caster = keys.caster
	local ab = keys.ability
	if keys.Mode == 1 then
		ab:ToggleAutoCast()
	end
	if keys.Mode == 2 then
		local target = keys.target
		local damage = keys.Damage
		DamageManager:CustonDamage(caster,target,UnitManager:GetAttackTypeFromName(caster:GetUnitName()),damage,true)
	end
end

function M.jn_W4_10(keys)
	local caster = keys.caster
	local target = keys.target
	local ab = keys.ability
	local damage = keys.Damage
	local targets = FindUnitsInRadius(caster:GetTeamNumber(), target:GetOrigin(), nil, ab:GetSpecialValueFor("radius"), DOTA_UNIT_TARGET_TEAM_ENEMY, DOTA_UNIT_TARGET_BASIC+DOTA_UNIT_TARGET_HERO, DOTA_UNIT_TARGET_FLAG_NO_INVIS+DOTA_UNIT_TARGET_FLAG_NOT_ATTACK_IMMUNE, 0, true)
	for i=#targets,1,-1 do
		local unit = targets[i]
		if unit == target then
			table.remove(targets,i)
		end
	end
	if #targets > 0 then
		local target_other = targets[RandomInt(1,#targets)]
		local particleId = ParticleManager:CreateParticle("particles/units/heroes/hero_templar_assassin/templar_assassin_psi_blade.vpcf",PATTACH_CUSTOMORIGIN,nil)
		ParticleManager:SetParticleControlEnt(particleId,0,target,PATTACH_POINT_FOLLOW,"attach_hitloc",target:GetOrigin(),true)
		ParticleManager:SetParticleControlEnt(particleId,1,target_other,PATTACH_POINT_FOLLOW,"attach_hitloc",target_other:GetOrigin(),true)
		ParticleManager:ReleaseParticleIndex(particleId)
		target_other:EmitSound("Hero_TemplarAssassin.PsiBlade")
		DamageManager:CustonDamage(caster,target_other,UnitManager:GetAttackTypeFromName(caster:GetUnitName()),damage*ab:GetSpecialValueFor("damagepercent")*0.01,false)
	end
end

function M.jn_W5_10(keys)
	local caster, ab = targeting.intervalSource(keys)
	if not ab then return end
	if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(ab:GetLevel()) then
		local targets = FindUnitsInRadius(caster:GetTeamNumber(), caster:GetOrigin(), nil, ab:GetCastRange(), DOTA_UNIT_TARGET_TEAM_ENEMY, DOTA_UNIT_TARGET_BASIC+DOTA_UNIT_TARGET_HERO, DOTA_UNIT_TARGET_FLAG_NOT_CREEP_HERO+DOTA_UNIT_TARGET_FLAG_NO_INVIS, FIND_CLOSEST, true)
		for i = 1, #targets do
			local unit = targets[i]
			if not HasLabel(unit, "jn_W5_10") and not unit:HasModifier(keys.ModifierName) and not HasLabel(unit, "SummonUnit") then
				AddLabel(unit, "jn_W5_10")
				caster:CastAbilityOnTarget(unit, ab, caster:GetPlayerOwnerID())
				return
			end
		end
	end
end

function M.jn_W5_10_channelfinish(keys)
	local target = keys.target
	target:StopSound("Hero_ShadowShaman.Shackles")
	RemoveLabel(target,"jn_W5_10")
end

function M.jn_W6_10(keys)
	local caster = keys.caster
	local ab = keys.ability
	local target = keys.target
	if keys.Mode == 1 then
		if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(ab:GetLevel()) then
			caster:CastAbilityOnTarget(target, ab, caster:GetPlayerOwnerID())
		end
	end
	if keys.Mode == 2 then
		local particleId = ParticleManager:CreateParticle("particles/econ/items/phantom_assassin/phantom_assassin_arcana_elder_smith/phantom_assassin_crit_impact_dagger_arcana.vpcf", PATTACH_CUSTOMORIGIN, target)
		ParticleManager:SetParticleControlEnt(particleId, 0, target, PATTACH_POINT, nil, target:GetOrigin(), true)
		ParticleManager:SetParticleControlEnt(particleId, 1, target, PATTACH_POINT, nil, target:GetOrigin(), true)
		ParticleManager:SetParticleControlOrientation(particleId, 1, (target:GetAbsOrigin()-caster:GetAbsOrigin()):Normalized(), Vector(0,0,0), Vector(0,0,0))
		ParticleManager:ReleaseParticleIndex(particleId)
		local damage = ab:GetSpecialValueFor("crit")*0.01*caster:GetAttackDamage()
		PopupCriticalDamage(target,math.floor(damage))
		DamageManager:CustonDamage(caster,target,UnitManager:GetAttackTypeFromName(caster:GetUnitName()),damage,true)
	end
end

function M.jn_W6_21a(keys)
	local caster = keys.attacker
	local target = keys.target
	local particleId = ParticleManager:CreateParticle("particles/econ/items/phantom_assassin/phantom_assassin_arcana_elder_smith/phantom_assassin_crit_arcana_swoop.vpcf", PATTACH_CUSTOMORIGIN, target)
	ParticleManager:SetParticleControlEnt(particleId, 0, target, PATTACH_POINT, nil, target:GetOrigin(), true)
	ParticleManager:SetParticleControlEnt(particleId, 1, target, PATTACH_POINT, nil, target:GetOrigin(), true)
	ParticleManager:SetParticleControlOrientation(particleId, 1, (target:GetAbsOrigin()-caster:GetAbsOrigin()):Normalized(), Vector(0,0,0), Vector(0,0,0))
	ParticleManager:ReleaseParticleIndex(particleId)
end

function M.jn_W6_21b(keys)
	local caster = keys.caster
	local ab = keys.ability
	if keys.Mode == 1 then
		if not caster:HasModifier("modifier_jn_W6_21b_buff") then
			ab:ApplyDataDrivenModifier(caster, caster, "modifier_jn_W6_21b_buff", nil)
		end
		caster:SetModifierStackCount("modifier_jn_W6_21b_buff", caster, keys.Count)
	end
	if keys.Mode == 2 then
		caster:SetModifierStackCount("modifier_jn_W6_21b_buff", caster, caster:GetModifierStackCount("modifier_jn_W6_21b_buff", caster)-1)
		if caster:GetModifierStackCount("modifier_jn_W6_21b_buff", caster) == 0 then
			caster:RemoveModifierByName("modifier_jn_W6_21b_buff")
		end
	end
end

function M.jn_W7_10(keys)
	local caster = keys.attacker
	local ab = keys.ability
	local target = keys.target
	if UnitFilter(target,DOTA_UNIT_TARGET_TEAM_ENEMY,DOTA_UNIT_TARGET_HERO+DOTA_UNIT_TARGET_BASIC,DOTA_UNIT_TARGET_FLAG_NOT_CREEP_HERO,caster:GetTeamNumber()) == UF_SUCCESS then
		local damagepercent = ab:GetSpecialValueFor("damagepercent")*0.01
		local maxdamage = ab:GetSpecialValueFor("maxdamage")
		local damage = math.min((target:GetMaxHealth() - target:GetHealth())*damagepercent,maxdamage)
		if damage > 0 then
			DamageManager:CustonDamage(caster,target,UnitManager:GetAttackTypeFromName(caster:GetUnitName()),damage,false)

			local number = math.floor(damage)
			local presymbol = 0
			local pidx = ParticleManager:CreateParticle("particles/msg_fx/msg_crit.vpcf", PATTACH_ABSORIGIN_FOLLOW, target)

			local digits = 0
			if number ~= nil then
				digits = #tostring(number)
			end
			if presymbol ~= nil then
				digits = digits + 1
			end

			ParticleManager:SetParticleControl(pidx, 1, Vector(presymbol, tonumber(number), 0))
			ParticleManager:SetParticleControl(pidx, 2, Vector(1, digits, 0))
			ParticleManager:SetParticleControl(pidx, 3, Vector(191,0,191))
		end
	end
end

return M
