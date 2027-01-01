local bounce = require("abilities/bounce")
local common = require("abilities/common")
local createSummon = require("systems/create_summon")
local scheduleGameTime = require("core/schedule_game_time")
local targeting = require("abilities/targeting")
local GlobalUnitAuras = require("systems/global_unit_auras")
local M = {}

function M.jn_Q1_20(keys)
	local caster = keys.caster
	local ab = keys.ability
	if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(-1) then
		if caster:GetHealthPercent() <= 35 then
			caster:CastAbilityImmediately(ab, caster:GetPlayerOwnerID())
		end
	end
end

function M.jn_Q1_21a(keys)
	local caster = keys.caster
	local ab = keys.ability
	if not (ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(-1)) then
		return
	end
	local chance = ab._q121Chance
	if chance == nil then
		chance = ab:GetSpecialValueFor("chance")
		ab._q121Chance = chance
	end
	-- Keep RandomInt before the HP check so the shared server PRNG draw order stays identical.
	if RandomInt(0, 100) <= chance and caster:GetHealthPercent() <= 35 then
		local radius = ab._q121Radius
		if radius == nil then
			radius = ab:GetSpecialValueFor("radius")
			ab._q121Radius = radius
		end
		local damage = ab._q121Damage
		if damage == nil then
			damage = ab:GetSpecialValueFor("damage")
			ab._q121Damage = damage
		end
		local casterOrigin = caster:GetOrigin()
		local particleId = ParticleManager:CreateParticle("particles/econ/items/earthshaker/egteam_set/hero_earthshaker_egset/earthshaker_aftershock_egset.vpcf", PATTACH_WORLDORIGIN, caster)
		ParticleManager:SetParticleControl(particleId, 0, casterOrigin)
		ParticleManager:SetParticleControl(particleId, 1, Vector(radius,radius,radius))
		ParticleManager:ReleaseParticleIndex(particleId)
		caster:EmitSound("Hero_EarthShaker.Totem")
		local targets = FindUnitsInRadius(caster:GetTeamNumber(), casterOrigin, nil, radius, DOTA_UNIT_TARGET_TEAM_ENEMY, DOTA_UNIT_TARGET_HERO+DOTA_UNIT_TARGET_BASIC, 0, 0, true)
		for i,target in pairs(targets) do
			DamageManager:SpellDamage(caster,target,damage)
		end
		ab:StartCooldown(ab:GetCooldown(-1))
	end
end

M.jn_Q2_10 = common.castOnce

M.jn_Q2_20a = common.castOnce

function M.jn_Q2_20b(keys)
	if keys.Mode == 3 then
		GlobalUnitAuras:RegisterQ2(keys.caster, keys.ability)
		return
	elseif keys.Mode == 4 then
		GlobalUnitAuras:UnregisterQ2(keys.caster, keys.ability)
		return
	end
	local caster = keys.caster
	local target = keys.target
	if not IsValidEntity(caster) or not IsValidEntity(target) then return end
	local ab = keys.ability or caster:FindAbilityByName("jn_Q2_20b")
	if not IsValidEntity(ab) then return end
	if target:HasAbility("build_base") then return end
	local targetName = target:GetUnitName()
	if targetName == keys.Name1 then
		ab:ApplyDataDrivenModifier(caster, target, "modifier_jn_Q2_20b_buff1", nil)
	elseif targetName == keys.Name2 then
		ab:ApplyDataDrivenModifier(caster, target, "modifier_jn_Q2_20b_buff2", nil)
	elseif targetName == keys.Name3 then
		ab:ApplyDataDrivenModifier(caster, target, "modifier_jn_Q2_20b_buff3", nil)
	elseif targetName == keys.Name4 then
		ab:ApplyDataDrivenModifier(caster, target, "modifier_jn_Q2_20b_buff4", nil)
	elseif targetName == keys.Name5 then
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
	if not IsValidEntity(caster) or not IsValidEntity(target) then return end
	local ab = caster:FindAbilityByName("jn_Q2_21b")
	if not IsValidEntity(ab) then return end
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
	if not IsValidEntity(caster) or not IsValidEntity(target) then return end
	local ab = caster:FindAbilityByName("jn_Q3_00")
	if not IsValidEntity(ab) then return end
	local mode = tonumber(keys.Mode)
	local attackspeed1 = ab:GetSpecialValueFor("attackspeed1")
	local attackspeed2 = ab:GetSpecialValueFor("attackspeed2")
	local maxattackspeed = ab:GetSpecialValueFor("maxattackspeed")
	if caster.jn_Q3_00_count == nil then
		caster.jn_Q3_00_count = 0
	end
	if not target:HasAbility("build_base") then
		local targetName = target:GetUnitName()
		if mode == 1 then
			if targetName == keys.Name1 then
				caster.jn_Q3_00_count = caster.jn_Q3_00_count + attackspeed1
			end
			if targetName == keys.Name2 then
				caster.jn_Q3_00_count = caster.jn_Q3_00_count + attackspeed2
			end
		elseif mode == 2 then
			if targetName == keys.Name1 then
				caster.jn_Q3_00_count = caster.jn_Q3_00_count - attackspeed1
			end
			if targetName == keys.Name2 then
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
	if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(-1) and not caster:HasModifier("modifier_jn_Q3_20b_buff") then
		caster:CastAbilityImmediately(ab, caster:GetPlayerOwnerID())
		ab:StartCooldown(ab:GetCooldown(-1))
	end
end

function M.jn_Q3_20z(keys)
	local caster = keys.caster
	if not IsValidEntity(caster) then return end
	local duration = keys.Duration
	local PlayerPosition = PlayerCalc:GetPlayerPositionByID(caster:GetPlayerOwnerID())
	if PlayerS[PlayerPosition] and PlayerS[PlayerPosition].hex_Q3 == true then
		local crazy = createSummon(caster, caster:GetUnitName(), caster:GetOrigin())
		if not crazy then return end
		crazy:RemoveModifierByName("modifier_jn_Q3_20z")
		local ability = crazy:FindAbilityByName("jn_Q3_20z")
		if not IsValidEntity(ability) then crazy:RemoveSelf() return end
		ability:ApplyDataDrivenModifier(crazy, crazy, "modifier_jn_Q3_20b_buff", {duration=duration})
	end
end

function M.jn_Q5_10(keys)
	if IsValidEntity(keys.caster) and keys.caster:GetHealthPercent() <= 15 then common.castOnce(keys) end
end

-- 暗影之舞的基础烟雾由 KV 管理。吞噬和缝合不继承眼部挂点，第二层特效保留原来的跟随方式。
local shadowPoints = {"attach_hitloc", "attach_hitloc", "attach_hitloc", "attach_eyeL", "attach_eyeR"}

function M.jn_Q5_10_particle(keys)
	local unit, ability = keys.caster, keys.ability
	if not IsValidEntity(unit) or not IsValidEntity(ability) then return end
	local buff = unit:FindModifierByNameAndCaster("modifier_jn_Q5_10_buff", unit)
	if not buff or buff:GetAbility() ~= ability or buff.wzShadowDanceFX then return end

	local id = ParticleManager:CreateParticle("particles/units/heroes/hero_slark/slark_shadow_dance.vpcf", PATTACH_ABSORIGIN_FOLLOW, unit)
	buff.wzShadowDanceFX = id
	buff:AddParticle(id, false, false, -1, false, false)
	local origin = unit:GetOrigin()
	for i, point in ipairs(shadowPoints) do
		local attached = unit:ScriptLookupAttachment(point) > 0
		local mode = attached and PATTACH_POINT_FOLLOW or PATTACH_ABSORIGIN_FOLLOW
		ParticleManager:SetParticleControlEnt(id, i - 1, unit, mode, attached and point or "", origin, true)
	end
end

local function changeTemporaryHealth(caster, delta)
	-- 有些单位写入基础上限时会同步更新总上限，先读取两者，确保每层只增减一次。
	local base, maximum = caster:GetBaseMaxHealth(), caster:GetMaxHealth()
	caster:SetBaseMaxHealth(base + delta)
	caster:SetMaxHealth(maximum + delta)
end

function M.jn_Q5_20(keys)
	local caster = keys.caster
	local ab = keys.ability
	if not IsValidEntity(caster) or not IsValidEntity(ab) then return end
	-- 每次命中独立计时，技能已被卸下时仍按该次实际增量回收。
	local health = ab:GetSpecialValueFor("health")
	local buff = "modifier_jn_Q5_20_buff"
	if not caster:HasModifier(buff) then
		ab:ApplyDataDrivenModifier(caster, caster, buff, nil)
	end
	caster:SetModifierStackCount(buff, caster, caster:GetModifierStackCount(buff, caster) + 1)
	changeTemporaryHealth(caster, health)
	caster:Heal(ab:GetSpecialValueFor("heal"), caster)
	scheduleGameTime(caster, "jn_Q5_20", ab:GetSpecialValueFor("duration"), function()
		if not IsValidEntity(caster) then return end
		local count = caster:GetModifierStackCount(buff, caster)
		if count > 1 then
			caster:SetModifierStackCount(buff, caster, count - 1)
		elseif count == 1 then
			caster:RemoveModifierByName(buff)
		end
		changeTemporaryHealth(caster, -health)
	end)
end

function M.jn_Q5_21a(keys)
	local caster = keys.caster
	local ab = keys.ability
	if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(-1) then
		if caster:GetHealthPercent() <= 15 then
			caster:CastAbilityImmediately(ab, caster:GetPlayerOwnerID())
		end
	end
end

local moonGlaive = {
	thinkName = "jn_Q6_00",
	sound = "Hero_Luna.MoonGlaive.Impact",
	followUp = function(...) jn_Q6_00_1(...) end,
}

function M.jn_Q6_00_1(caster, ab, target, damage, reducedamage, count, maxcount, group, effectname)
	bounce(moonGlaive, caster, ab, target, damage, reducedamage, count, maxcount, group, effectname)
end

function M.jn_Q6_00(keys)
	local caster = keys.attacker
	local ab = keys.ability
	local target = keys.target
	local damage = keys.Damage
	jn_Q6_00_1(caster,ab,target,damage,ab:GetSpecialValueFor("reducedamage")*0.01,0,ab:GetSpecialValueFor("count"),{},keys.EffectName)
end

function M.jn_Q6_20b(keys)
	local caster, ab = targeting.intervalSource(keys)
	if not ab then return end
	local count = targeting.countOwnedBases(caster)
	local threshold = ab:GetSpecialValueFor("count")
	if count >= threshold then
		if not caster:HasModifier("modifier_jn_Q6_20b_buff") then
			ab:ApplyDataDrivenModifier(caster, caster, "modifier_jn_Q6_20b_buff", nil)
		end
		local extracount = math.min(count - threshold, ab:GetSpecialValueFor("extracount"))
		if extracount > 0 then
			if not caster:HasModifier("modifier_jn_Q6_20b_buff_hidden") then
				ab:ApplyDataDrivenModifier(caster, caster, "modifier_jn_Q6_20b_buff_hidden", nil)
			end
			caster:SetModifierStackCount("modifier_jn_Q6_20b_buff_hidden", caster, extracount)
		elseif caster:HasModifier("modifier_jn_Q6_20b_buff_hidden") then
			caster:RemoveModifierByName("modifier_jn_Q6_20b_buff_hidden")
		end
	else
		caster:RemoveModifierByName("modifier_jn_Q6_20b_buff")
		caster:RemoveModifierByName("modifier_jn_Q6_20b_buff_hidden")
	end
end

function M.jn_Q6_21(keys)
	local caster = keys.caster
	local ab = keys.ability
	if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(-1) then
		if caster:GetHealthPercent() <= 80 then
			caster:CastAbilityImmediately(ab, caster:GetPlayerOwnerID())
		end
	end
end

return M
