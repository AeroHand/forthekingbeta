local targeting = require("abilities/targeting")
local M = {}

function M.jn_Q1_20(keys)
	local caster = keys.caster
	local ab = keys.ability
	if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(ab:GetLevel()) then
		if caster:GetHealthPercent() <= 35 then
			caster:CastAbilityImmediately(ab, caster:GetPlayerOwnerID())
		end
	end
end

function M.jn_Q1_21a(keys)
	local caster = keys.caster
	local ab = keys.ability
	local radius = ab:GetSpecialValueFor("radius")
	local chance = ab:GetSpecialValueFor("chance")
	local damage = ab:GetSpecialValueFor("damage")
	if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(ab:GetLevel()) then
		if RandomInt(0, 100) <= chance and caster:GetHealthPercent() <= 35 then
			local particleId = ParticleManager:CreateParticle("particles/econ/items/earthshaker/egteam_set/hero_earthshaker_egset/earthshaker_aftershock_egset.vpcf", PATTACH_WORLDORIGIN, caster)
			ParticleManager:SetParticleControl(particleId, 0, caster:GetOrigin())
			ParticleManager:SetParticleControl(particleId, 1, Vector(radius,radius,radius))
			ParticleManager:ReleaseParticleIndex(particleId)
			caster:EmitSound("Hero_EarthShaker.Totem")
			local targets = FindUnitsInRadius(caster:GetTeamNumber(), caster:GetOrigin(), nil, radius, DOTA_UNIT_TARGET_TEAM_ENEMY, DOTA_UNIT_TARGET_HERO+DOTA_UNIT_TARGET_BASIC, 0, 0, true)
			for i,target in pairs(targets) do
				DamageManager:SpellDamage(caster,target,damage)
			end
			ab:StartCooldown(ab:GetCooldown(ab:GetLevel()))
		end
	end
end

function M.jn_Q2_10(keys)
	local caster = keys.caster
	local ab = keys.ability
	if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(ab:GetLevel()) then
		caster:CastAbilityImmediately(ab, caster:GetPlayerOwnerID())
		ab:StartCooldown(99999)
	end
end

function M.jn_Q2_20a(keys)
	local caster = keys.caster
	local ab = keys.ability
	if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(ab:GetLevel()) then
		caster:CastAbilityImmediately(ab, caster:GetPlayerOwnerID())
		ab:StartCooldown(99999)
	end
end

function M.jn_Q2_20b(keys)
	local caster = keys.caster
	local target = keys.target
	local ab = caster:FindAbilityByName("jn_Q2_20b")
	if target:GetUnitName() == keys.Name1 and not target:HasAbility("build_base") then
		ab:ApplyDataDrivenModifier(caster, target, "modifier_jn_Q2_20b_buff1", nil)
	end
	if target:GetUnitName() == keys.Name2 and not target:HasAbility("build_base") then
		ab:ApplyDataDrivenModifier(caster, target, "modifier_jn_Q2_20b_buff2", nil)
	end
	if target:GetUnitName() == keys.Name3 and not target:HasAbility("build_base") then
		ab:ApplyDataDrivenModifier(caster, target, "modifier_jn_Q2_20b_buff3", nil)
	end
	if target:GetUnitName() == keys.Name4 and not target:HasAbility("build_base") then
		ab:ApplyDataDrivenModifier(caster, target, "modifier_jn_Q2_20b_buff4", nil)
	end
	if target:GetUnitName() == keys.Name5 and not target:HasAbility("build_base") then
		ab:ApplyDataDrivenModifier(caster, target, "modifier_jn_Q2_20b_buff5", nil)
	end
end

function M.jn_Q2_21b_1(keys)
	local caster = keys.caster
	local ab = keys.ability
	local perattackdamage = ab:GetSpecialValueFor("perattackdamage")
	local maxattackdamage = ab:GetSpecialValueFor("maxattackdamage")
	local count = math.min(caster:GetModifierStackCount("modifier_jn_Q2_21b",caster)+perattackdamage,maxattackdamage)
	caster:SetModifierStackCount("modifier_jn_Q2_21b",caster,count)
	local targets = FindUnitsInRadius(caster:GetTeamNumber(), caster:GetOrigin(), nil, ab:GetSpecialValueFor("radius"), DOTA_UNIT_TARGET_TEAM_FRIENDLY, DOTA_UNIT_TARGET_HERO+DOTA_UNIT_TARGET_BASIC, 0, 0, true)
	for i,target in pairs(targets) do
		if target:HasModifier("modifier_jn_Q2_21b_aura") and not target:HasAbility("build_base") then
			if not target:HasModifier("modifier_jn_Q2_21b_buff") then
				ab:ApplyDataDrivenModifier(caster,target, "modifier_jn_Q2_21b_buff",nil)
			end
			target:SetModifierStackCount("modifier_jn_Q2_21b_buff",caster,count)
		end
	end
end

function M.jn_Q2_21b_2(keys)
	local caster = keys.caster
	local target = keys.target
	local ab = caster:FindAbilityByName("jn_Q2_21b")
	local count = caster:GetModifierStackCount("modifier_jn_Q2_21b",caster)
	if count > 0 and not target:HasAbility("build_base") then
		if not target:HasModifier("modifier_jn_Q2_21b_buff") then
			ab:ApplyDataDrivenModifier(caster,target, "modifier_jn_Q2_21b_buff",nil)
		end
		target:SetModifierStackCount("modifier_jn_Q2_21b_buff",caster,count)
	end
end

function M.jn_Q3_00(keys)
	local caster = keys.caster
	local target = keys.target
	local ab = caster:FindAbilityByName("jn_Q3_00")
	local attackspeed1 = ab:GetSpecialValueFor("attackspeed1")
	local attackspeed2 = ab:GetSpecialValueFor("attackspeed2")
	local maxattackspeed = ab:GetSpecialValueFor("maxattackspeed")
	if caster.jn_Q3_00_count == nil then
		caster.jn_Q3_00_count = 0
	end
	if not target:HasAbility("build_base") then
		if keys.Mode == 1 then
			if target:GetUnitName() == keys.Name1 then
				caster.jn_Q3_00_count = caster.jn_Q3_00_count + attackspeed1
			end
			if target:GetUnitName() == keys.Name2 then
				caster.jn_Q3_00_count = caster.jn_Q3_00_count + attackspeed2
			end
		end
		if keys.Mode == 2 then
			if target:GetUnitName() == keys.Name1 then
				caster.jn_Q3_00_count = caster.jn_Q3_00_count - attackspeed1
			end
			if target:GetUnitName() == keys.Name2 then
				caster.jn_Q3_00_count = caster.jn_Q3_00_count - attackspeed2
			end
		end
		if caster.jn_Q3_00_count > 0  then
			if not caster:HasModifier("modifier_jn_Q3_00_buff") then
				ab:ApplyDataDrivenModifier(caster,caster, "modifier_jn_Q3_00_buff",nil)
			end
			caster:SetModifierStackCount("modifier_jn_Q3_00_buff",caster,math.min(caster.jn_Q3_00_count,maxattackspeed))
		else
			if caster:HasModifier("modifier_jn_Q3_00_buff") then
				caster:RemoveModifierByName("modifier_jn_Q3_00_buff")
			end
		end
	end
end

function M.jn_Q3_20b(keys)
	local caster = keys.unit
	local ab = keys.ability
	if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(ab:GetLevel()) and not caster:HasModifier("modifier_jn_Q3_20b_buff") then
		caster:CastAbilityImmediately(ab, caster:GetPlayerOwnerID())
		ab:StartCooldown(ab:GetCooldown(ab:GetLevel()))
	end
end

function M.jn_Q3_20z(keys)
	local caster = keys.caster
	local duration = keys.Duration
	local PlayerPosition = PlayerCalc:GetPlayerPositionByID(caster:GetPlayerOwnerID())
	if PlayerS[PlayerPosition].hex_Q3 == true then
		local last_time = GameRules:GetGameTime()
		local crazy = CreateUnitByName(caster:GetUnitName(), caster:GetOrigin(), true, caster, caster, caster:GetTeamNumber())
		UnitManager:SummonUnit(caster,crazy)
		crazy:RemoveModifierByName("modifier_jn_Q3_20z")
		crazy:FindAbilityByName("jn_Q3_20z"):ApplyDataDrivenModifier(crazy, crazy, "modifier_jn_Q3_20b_buff", {Duration=duration})
	end
end

function M.jn_Q5_10(keys)
	local caster = keys.caster
	local ab = keys.ability
	if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(ab:GetLevel()) then
		if caster:GetHealthPercent() <= 15 then
			caster:CastAbilityImmediately(ab, caster:GetPlayerOwnerID())
			ab:StartCooldown(99999)
		end
	end
end

function M.jn_Q5_20(keys)
	local caster = keys.caster
	local ab = keys.ability
	local health = ab:GetSpecialValueFor("health")
	if not caster:HasModifier("modifier_jn_Q5_20_buff") then
		ab:ApplyDataDrivenModifier(caster,caster, "modifier_jn_Q5_20_buff",nil)
	end
	caster:SetModifierStackCount("modifier_jn_Q5_20_buff",caster,caster:GetModifierStackCount("modifier_jn_Q5_20_buff",caster)+1)
	caster:SetBaseMaxHealth(caster:GetBaseMaxHealth()+ab:GetSpecialValueFor("health"))
	caster:SetMaxHealth(caster:GetMaxHealth()+ab:GetSpecialValueFor("health"))
	caster:Heal(ab:GetSpecialValueFor("heal"), caster)
	caster:SetContextThink(DoUniqueString("jn_Q5_20"),
		function()
			local count = caster:GetModifierStackCount("modifier_jn_Q5_20_buff",caster)-1
			caster:SetModifierStackCount("modifier_jn_Q5_20_buff",caster,count)
			if count == 0 then
				caster:RemoveModifierByName("modifier_jn_Q5_20_buff")
			end
			caster:SetBaseMaxHealth(caster:GetBaseMaxHealth()-ab:GetSpecialValueFor("health"))
			caster:SetMaxHealth(caster:GetMaxHealth()-ab:GetSpecialValueFor("health"))
		end
	, ab:GetSpecialValueFor("duration"))
end

function M.jn_Q5_21a(keys)
	local caster = keys.caster
	local ab = keys.ability
	if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(ab:GetLevel()) then
		if caster:GetHealthPercent() <= 15 then
			caster:CastAbilityImmediately(ab, caster:GetPlayerOwnerID())
		end
	end
end

function M.jn_Q6_00_1(caster,ab,target,damage,reducedamage,count,maxcount,group,effectname)
	count = count + 1
	table.insert(group,target)
	local target_other = targeting.nextBounce(caster, ab, target, group)
	if target_other then
		local projectile_info =
		{
			Ability = ab,
			Source = target,
			Target = target_other,
			EffectName = effectname,
			iMoveSpeed = 900,
			vSourceLoc = target:GetAbsOrigin(),
			iSourceAttachment = DOTA_PROJECTILE_ATTACHMENT_ATTACK_HITLOCATION,
			bProvidesVision = false,
			bDodgeable = true,
			bIsAttack = true,
			bReplaceExisting = false,
		}
		ProjectileManager:CreateTrackingProjectile(projectile_info)

		local last_time = GameRules:GetGameTime()
		local time = (target_other:GetAbsOrigin()-target:GetAbsOrigin()):Length2D() / 900
		target_other:SetContextThink(DoUniqueString("jn_Q6_00"),
			function()
				local now = GameRules:GetGameTime()
				if now - last_time >= time then
					damage = damage * (1-reducedamage)
					DamageManager:CustonDamage(caster,target_other,UnitManager:GetAttackTypeFromName(caster:GetUnitName()),damage,false)
					target_other:EmitSound("Hero_Luna.MoonGlaive.Impact")
					if count < maxcount then
						jn_Q6_00_1(caster,ab,target_other,damage,reducedamage,count,maxcount,group,effectname)
					end
					return nil
				end
				return 0
			end
		,0)
	end
end

function M.jn_Q6_00(keys)
	local caster = keys.attacker
	local ab = keys.ability
	local target = keys.target
	local damage = keys.Damage
	jn_Q6_00_1(caster,ab,target,damage,ab:GetSpecialValueFor("reducedamage")*0.01,0,ab:GetSpecialValueFor("count"),{},keys.EffectName)
end

function M.jn_Q6_20b(keys)
	local caster = keys.caster
	local ab = keys.ability
	local count = targeting.countOwnedBases(caster)
	if count >= ab:GetSpecialValueFor("count") then
		if not caster:HasModifier("modifier_jn_Q6_20b_buff") then
			ab:ApplyDataDrivenModifier(caster, caster, "modifier_jn_Q6_20b_buff", nil)
		end
		local extracount = math.min(count - ab:GetSpecialValueFor("count"),ab:GetSpecialValueFor("extracount"))
		if extracount > 0 then
			if not caster:HasModifier("modifier_jn_Q6_20b_buff_hidden") then
				ab:ApplyDataDrivenModifier(caster, caster, "modifier_jn_Q6_20b_buff_hidden", nil)
			end
			caster:SetModifierStackCount("modifier_jn_Q6_20b_buff_hidden", caster, extracount)
		end
	else
		caster:RemoveModifierByName("modifier_jn_Q6_20b_buff")
		caster:RemoveModifierByName("modifier_jn_Q6_20b_buff_hidden")
	end
end

function M.jn_Q6_21(keys)
	local caster = keys.caster
	local ab = keys.ability
	if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(ab:GetLevel()) then
		if caster:GetHealthPercent() <= 80 then
			caster:CastAbilityImmediately(ab, caster:GetPlayerOwnerID())
		end
	end
end

return M
