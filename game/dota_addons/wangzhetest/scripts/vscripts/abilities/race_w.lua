local targeting = require("abilities/targeting")
local scheduleGameTime = require("core/schedule_game_time")
local resistance = require("abilities/resistance")
local M = {}

function M.jn_W1_11(keys)
	local caster = keys.caster
	local target = keys.target
	local damage = keys.Damage
	local ab = keys.ability
	local targetOrigin = target:GetOrigin()
	local particleId = ParticleManager:CreateParticle("particles/units/heroes/hero_techies/techies_land_mine_explode.vpcf", PATTACH_ABSORIGIN, target)
	ParticleManager:SetParticleControlEnt(particleId,0,target,PATTACH_POINT,"attach_hitloc",targetOrigin,true)
	ParticleManager:ReleaseParticleIndex(particleId)
	local targets = FindUnitsInRadius(caster:GetTeamNumber(), targetOrigin, nil, ab:GetSpecialValueFor("radius"), DOTA_UNIT_TARGET_TEAM_ENEMY, DOTA_UNIT_TARGET_BASIC+DOTA_UNIT_TARGET_HERO, DOTA_UNIT_TARGET_FLAG_NOT_ATTACK_IMMUNE, 0, true)
	local attackType, splashDamage
	for _, unit in pairs(targets) do
		if unit ~= target then
			if not attackType then
				attackType = UnitManager:GetAttackTypeFromName(caster:GetUnitName())
				splashDamage = damage * ab:GetSpecialValueFor("damagepercent") * 0.01
			end
			DamageManager:CustomDamage(caster, unit, attackType, splashDamage, false)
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
	local dmg = ab:GetSpecialValueFor("damage")
	caster:SetHealth(math.max(caster:GetHealth()-dmg,1))
	local damageTable={
		victim=target,
		attacker=caster,
		damage=dmg,
		damage_type=DAMAGE_TYPE_PURE
		}
	ApplyDamage(damageTable)
end

function M.jn_W2_10b(keys)
	-- 缝合、吞噬可同时携带两档。技能卸下时仍按各自增益的来源回收。
	resistance(keys.caster, keys, "magic", keys.ResistanceSource or "jn_W2_10b")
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
		DamageManager:CustomDamage(caster,target,UnitManager:GetAttackTypeFromName(caster:GetUnitName()),damage,true)
	end
end

function M.jn_W4_10(keys)
	local caster = keys.caster
	local target = keys.target
	local ab = keys.ability
	local damage = keys.Damage
	local targetOrigin = target:GetOrigin()
	local targets = FindUnitsInRadius(caster:GetTeamNumber(), targetOrigin, nil, ab:GetSpecialValueFor("radius"), DOTA_UNIT_TARGET_TEAM_ENEMY, DOTA_UNIT_TARGET_BASIC+DOTA_UNIT_TARGET_HERO, DOTA_UNIT_TARGET_FLAG_NO_INVIS+DOTA_UNIT_TARGET_FLAG_NOT_ATTACK_IMMUNE, 0, true)
	for i=#targets,1,-1 do
		local unit = targets[i]
		if unit == target then
			table.remove(targets,i)
		end
	end
	if #targets > 0 then
		local target_other = targets[RandomInt(1,#targets)]
		local particleId = ParticleManager:CreateParticle("particles/units/heroes/hero_templar_assassin/templar_assassin_psi_blade.vpcf",PATTACH_CUSTOMORIGIN,nil)
		ParticleManager:SetParticleControlEnt(particleId,0,target,PATTACH_POINT_FOLLOW,"attach_hitloc",targetOrigin,true)
		ParticleManager:SetParticleControlEnt(particleId,1,target_other,PATTACH_POINT_FOLLOW,"attach_hitloc",target_other:GetOrigin(),true)
		ParticleManager:ReleaseParticleIndex(particleId)
		target_other:EmitSound("Hero_TemplarAssassin.PsiBlade")
		DamageManager:CustomDamage(caster,target_other,UnitManager:GetAttackTypeFromName(caster:GetUnitName()),damage*ab:GetSpecialValueFor("damagepercent")*0.01,false)
	end
end

local function finishShackles(cast)
	if not cast or cast.done then return end
	cast.done = true
	local caster, ab, target = cast.caster, cast.ability, cast.target
	if IsValidEntity(ab) and ab._w5Cast == cast then ab._w5Cast = nil end
	if IsValidEntity(caster) and caster._w5Cast == cast then caster._w5Cast = nil end
	if IsValidEntity(target) and target._w5Target == cast then
		target._w5Target = nil
		if cast.started then
			if IsValidEntity(caster) then target:RemoveModifierByNameAndCaster(cast.modifier, caster) end
			target:StopSound("Hero_ShadowShaman.Shackles")
		end
		RemoveLabel(target, "jn_W5_10")
	end
	if cast.started and IsValidEntity(caster) and caster:IsAlive() then
		AttackOrder({caster = caster})
	end
end

local function reserveShackles(caster, ab, target, modifier)
	local cast = {caster = caster, ability = ab, target = target, modifier = modifier}
	caster._w5Cast, ab._w5Cast, target._w5Target = cast, cast, cast
	-- 只在抬手后及引导到期时兜底。即使技能或施法者提前移除，目标也能解锁。
	scheduleGameTime(GameRules:GetGameModeEntity(), "W5_cast", ab:GetCastPoint() + 0.2, function()
		if cast.done then return end
		if IsValidEntity(caster) and caster:IsAlive() and IsValidEntity(ab) and IsValidEntity(target) then
			if cast.started then
				local remaining = cast.expires - GameRules:GetGameTime()
				if remaining > 0 then return remaining end
			elseif ab:IsInAbilityPhase() and not cast.extended then
				cast.extended = true
				return ab:GetCastPoint() + 0.2
			end
		end
		finishShackles(cast)
	end)
	return cast
end

function M.jn_W5_10(keys)
	local caster, ab = targeting.intervalSource(keys)
	if not ab or not caster:IsAlive() or caster._w5Cast then return end
	if not ab:IsCooldownReady() or caster:GetMana() < ab:GetManaCost(-1) then return end
	local targets = FindUnitsInRadius(caster:GetTeamNumber(), caster:GetOrigin(), nil, ab:GetCastRange(),
		DOTA_UNIT_TARGET_TEAM_ENEMY, DOTA_UNIT_TARGET_BASIC + DOTA_UNIT_TARGET_HERO,
		DOTA_UNIT_TARGET_FLAG_NOT_CREEP_HERO + DOTA_UNIT_TARGET_FLAG_NO_INVIS, FIND_CLOSEST, true)
	for i = 1, #targets do
		local unit = targets[i]
		if IsValidEntity(unit) and unit:IsAlive() and not unit._w5Target and not HasLabel(unit, "jn_W5_10")
			and not unit:HasModifier(keys.ModifierName) and not HasLabel(unit, "SummonUnit")
			and AddLabel(unit, "jn_W5_10") then
			reserveShackles(caster, ab, unit, keys.ModifierName)
			caster:CastAbilityOnTarget(unit, ab, caster:GetPlayerOwnerID())
			return
		end
	end
end

function M.jn_W5_10_channelstart(keys)
	local caster, ab = targeting.intervalSource(keys)
	if not ab or not caster:IsAlive() then return end
	local cast = ab._w5Cast
	if not cast then
		-- 直接下达施法命令时不会经过被动的目标预留。
		local target = keys.target or ab:GetCursorTarget()
		if not IsValidEntity(target) or target._w5Target or caster._w5Cast then return end
		AddLabel(target, "jn_W5_10")
		cast = reserveShackles(caster, ab, target, keys.ModifierName)
	end
	if cast.started or not IsValidEntity(cast.target) then return end
	cast.started = true
	cast.expires = GameRules:GetGameTime() + ab:GetChannelTime() + 1/30
	caster:EmitSound("Hero_ShadowShaman.Shackles.Cast")
	cast.target:EmitSound("Hero_ShadowShaman.Shackles")
end

function M.jn_W5_10_channelfinish(keys)
	-- 引导结束时 keys.target 可能缺失，不能凭目标上的同名减益删除别人的控制。
	local ab, caster = keys.ability, keys.caster
	if IsValidEntity(ab) then
		finishShackles(ab._w5Cast)
	elseif IsValidEntity(caster) then
		local cast = caster._w5Cast
		if not cast or (ab and ab ~= cast.ability) then return end
		-- 旧技能卸载后可能迟到且不带句柄，不能借施法者清除新的引导。
		if not ab and IsValidEntity(cast.ability) and caster:IsAlive()
			and (not cast.started or caster:IsChanneling()) then return end
		finishShackles(cast)
	end
end

function M.jn_W6_10(keys)
	local caster = keys.caster
	local ab = keys.ability
	local target = keys.target
	if keys.Mode == 1 then
		if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(-1) then
			caster:CastAbilityOnTarget(target, ab, caster:GetPlayerOwnerID())
		end
	end
	if keys.Mode == 2 then
		local targetOrigin = target:GetOrigin()
		local particleId = ParticleManager:CreateParticle("particles/econ/items/phantom_assassin/phantom_assassin_arcana_elder_smith/phantom_assassin_crit_impact_dagger_arcana.vpcf", PATTACH_CUSTOMORIGIN, target)
		ParticleManager:SetParticleControlEnt(particleId, 0, target, PATTACH_POINT, nil, targetOrigin, true)
		ParticleManager:SetParticleControlEnt(particleId, 1, target, PATTACH_POINT, nil, targetOrigin, true)
		ParticleManager:SetParticleControlOrientation(particleId, 1, (targetOrigin-caster:GetAbsOrigin()):Normalized(), Vector(0,0,0), Vector(0,0,0))
		ParticleManager:ReleaseParticleIndex(particleId)
		local damage = ab:GetSpecialValueFor("crit")*0.01*caster:GetAttackDamage()
		PopupCriticalDamage(target,math.floor(damage))
		DamageManager:CustomDamage(caster,target,UnitManager:GetAttackTypeFromName(caster:GetUnitName()),damage,true)
	end
end

function M.jn_W6_21a(keys)
	local caster = keys.attacker
	local target = keys.target
	local targetOrigin = target:GetOrigin()
	local particleId = ParticleManager:CreateParticle("particles/econ/items/phantom_assassin/phantom_assassin_arcana_elder_smith/phantom_assassin_crit_arcana_swoop.vpcf", PATTACH_CUSTOMORIGIN, target)
	ParticleManager:SetParticleControlEnt(particleId, 0, target, PATTACH_POINT, nil, targetOrigin, true)
	ParticleManager:SetParticleControlEnt(particleId, 1, target, PATTACH_POINT, nil, targetOrigin, true)
	ParticleManager:SetParticleControlOrientation(particleId, 1, (targetOrigin-caster:GetAbsOrigin()):Normalized(), Vector(0,0,0), Vector(0,0,0))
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
		local stacks = caster:GetModifierStackCount("modifier_jn_W6_21b_buff", caster) - 1
		if stacks <= 0 then
			caster:RemoveModifierByName("modifier_jn_W6_21b_buff")
		else
			caster:SetModifierStackCount("modifier_jn_W6_21b_buff", caster, stacks)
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
			DamageManager:CustomDamage(caster,target,UnitManager:GetAttackTypeFromName(caster:GetUnitName()),damage,false)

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
			ParticleManager:ReleaseParticleIndex(pidx)
		end
	end
end

return M
