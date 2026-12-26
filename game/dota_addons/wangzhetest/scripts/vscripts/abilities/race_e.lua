local targeting = require("abilities/targeting")
local resistance = require("abilities/resistance")
local fx = require("abilities/passive_particles")
local M = {}

function M.jn_E1_10a(keys)
	local caster = keys.target
	local ab = keys.ability
	local target = keys.attacker
	if not target:IsRangedAttacker() then
		if RandomInt(0, 100) <= ab:GetSpecialValueFor("chance") then
			local particleId = ParticleManager:CreateParticle("particles/units/heroes/hero_tiny/tiny_craggy_hit.vpcf",PATTACH_ABSORIGIN,caster)
			ParticleManager:SetParticleControlEnt(particleId,0,caster,PATTACH_POINT_FOLLOW,"attach_hitloc",caster:GetOrigin(),true)
			ParticleManager:SetParticleControlOrientation(particleId, 1, (target:GetAbsOrigin()-caster:GetAbsOrigin()):Normalized(), Vector(0,0,0), Vector(0,0,0))
			ParticleManager:ReleaseParticleIndex(particleId)
			ab:ApplyDataDrivenModifier(caster, target, "modifier_jn_E1_10a_buff", nil)
		end
	end
end

function M.jn_E2_10a(keys)
	local caster = keys.caster
	local ab = keys.ability
	if keys.Mode == 1 then
		local hero = PlayerS[PlayerCalc:GetPlayerPositionByID(caster:GetPlayerOwnerID())].Hero
		hero.jn_E2_10a_Vector=caster:GetOrigin()
		keys.ability:ApplyDataDrivenModifier(hero, hero, "modifier_jn_E2_10a", nil)
	end
	if keys.Mode == 2 then
		local hero = caster
		local target = keys.target
		if UnitManager:SummonUnit(hero,target) then
			FindClearSpaceForUnit(target, hero.jn_E2_10a_Vector, true)
		end
	end
end

function M.jn_E3_00(keys)
	resistance(keys.caster, keys, "pierce", "jn_E3_00")
end

function M.jn_E3_11a(keys)
	local caster = keys.attacker
	local ab = keys.ability
	local target = keys.target
	DamageManager:CustomDamage(caster,target,UnitManager:GetAttackTypeFromName(caster:GetUnitName()),ab:GetSpecialValueFor("damage"),false)
end

function M.jn_E3_11b(keys)
	local caster = keys.attacker
	local ab = keys.ability
	if not caster:HasModifier("modifier_jn_E3_11b_buff") then
		ab:ApplyDataDrivenModifier(caster, caster, "modifier_jn_E3_11b_buff", nil)
	end
	if caster:GetModifierStackCount("modifier_jn_E3_11b_buff", caster) < ab:GetSpecialValueFor("maxattackspeed") then
		caster:SetModifierStackCount("modifier_jn_E3_11b_buff", caster, caster:GetModifierStackCount("modifier_jn_E3_11b_buff", caster)+ab:GetSpecialValueFor("attackspeed"))
	end
end

function M.jn_E4_00(keys)
	resistance(keys.caster, keys, "magic", "jn_E4_00")
end

function M.jn_E4_10(keys)
	-- 旧的 DataDriven 被动可能晚于技能消失，不能累计这段时间的受击次数。
	local caster, ab = targeting.intervalSource(keys)
	if not ab then return end
	if keys.Mode == 1 then
		local owner = fx.owner(caster, ab)
		if not owner or owner.wzArmorFX then return end
		local id = ParticleManager:CreateParticle("particles/units/heroes/hero_shredder/shredder_armor_lyr.vpcf", PATTACH_ABSORIGIN, caster)
		owner:AddParticle(id, false, false, -1, false, false)
		owner.wzArmorFX = id
		fx.bind(id, 0, caster, "attach_armor", true)
		fx.bind(id, 4, caster, "attach_chimmney", true)
		ParticleManager:SetParticleControl(id, 2, Vector(0,0,0))
	end
	if keys.Mode == 2 then
		if caster.jn_E4_10_attackedcount == nil then
			caster.jn_E4_10_attackedcount = 0
		end
		caster.jn_E4_10_attackedcount = caster.jn_E4_10_attackedcount + 1
		if caster.jn_E4_10_attackedcount >= ab:GetSpecialValueFor("attackedcount") then
			if caster.jn_E4_10_count == nil then
				caster.jn_E4_10_count = 0
			end
			caster.jn_E4_10_attackedcount = 0
			local maxcount = ab:GetSpecialValueFor("maxcount")
			caster.jn_E4_10_count = math.min(caster.jn_E4_10_count + 1,maxcount)
			local owner = fx.owner(caster, ab)
			if owner and owner.wzArmorFX then
				ParticleManager:SetParticleControl(owner.wzArmorFX, 2, Vector(4/maxcount*caster.jn_E4_10_count,0,0))
			end
			if not caster:HasModifier("modifier_jn_E4_10_buff") then
				ab:ApplyDataDrivenModifier(caster, caster, "modifier_jn_E4_10_buff", nil)
			end
			caster:SetModifierStackCount("modifier_jn_E4_10_buff",caster,caster.jn_E4_10_count)
		end
	end
end

function M.jn_E7_00(keys)
	local caster = keys.attacker
	local ab = keys.ability
	if ab.count == nil then
		ab.count = 0
	end
	ab.count = ab.count + 1
	if ab.count == ab:GetSpecialValueFor("attackcount") then
		ab.count = 0
		local particleId = ParticleManager:CreateParticle("particles/units/heroes/hero_oracle/oracle_false_promise_heal.vpcf", PATTACH_ABSORIGIN, caster)
		ParticleManager:ReleaseParticleIndex(particleId)
		caster:Heal(caster:GetMaxHealth()*ab:GetSpecialValueFor("healthregenpercent")*0.01, caster)
	end
end

function M.jn_E7_11b(keys)
	local caster, ab = targeting.intervalSource(keys)
	if not ab then return end
	local count = targeting.countOwnedBases(caster)
	count = math.min(count,ab:GetSpecialValueFor("maxcount"))
	if count > 0 then
		if not caster:HasModifier("modifier_jn_E7_11b_buff") then
			ab:ApplyDataDrivenModifier(caster, caster, "modifier_jn_E7_11b_buff", nil)
		end
		caster:SetModifierStackCount("modifier_jn_E7_11b_buff", caster, count)
	else
		caster:RemoveModifierByName("modifier_jn_E7_11b_buff")
	end
end

function M.jn_E2_11(keys)
	local caster, ab = targeting.intervalSource(keys)
	if not caster or not caster:IsAlive() then return end
	local target = FindUnitsInRadius(
		caster:GetTeamNumber(),
		caster:GetAbsOrigin(),
		nil,
		300,
		DOTA_UNIT_TARGET_TEAM_FRIENDLY,
		DOTA_UNIT_TARGET_BASIC,
		DOTA_UNIT_TARGET_FLAG_NOT_ATTACK_IMMUNE,
		FIND_ANY_ORDER,
		true)
	local stitch_count = 0
	for _, targetunit in pairs(target) do
		if stitch_count >= 2 or not IsValidEntity(caster) or not caster:IsAlive() or not IsValidEntity(ab) then break end
		if IsValidEntity(targetunit) and targetunit:IsAlive() and targetunit ~= caster
			and targetunit:HasGroundMovementCapability() then
			stitch_count=stitch_count+1
			for i=0,targetunit:GetAbilityCount()-1 do
				local target_ab=targetunit:GetAbilityByIndex(i)
				if IsValidEntity(target_ab) then
					local abname=target_ab:GetAbilityName()
					if string.find(abname, "jn") and not caster:HasAbility(abname) then
						AbilityManager:AddAndSet( caster, abname)
					end
				end
			end
			caster:SetBaseDamageMax(caster:GetBaseDamageMax()+targetunit:GetBaseDamageMax()*0.8)
			caster:SetBaseDamageMin(caster:GetBaseDamageMin()+targetunit:GetBaseDamageMin()*0.8)
			-- 缝合比出生晚 0.1 秒。先取三项旧值，再按每个目标实际取整后的增量写回。
			-- 即使引擎在 SetBaseMaxHealth 时同步了生命，也不会把同一份增量加两次。
			local base, maximum, health = caster:GetBaseMaxHealth(), caster:GetMaxHealth(), caster:GetHealth()
			caster:SetBaseMaxHealth(base + targetunit:GetBaseMaxHealth() * 0.8)
			local gain = caster:GetBaseMaxHealth() - base
			caster:SetMaxHealth(maximum + gain)
			caster:SetHealth(health + gain)
			targetunit:Kill(ab,caster)
		end
	end
end

return M
