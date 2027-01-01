local bounce = require("abilities/bounce")
local fx = require("abilities/passive_particles")
local targeting = require("abilities/targeting")
local scheduleGameTime = require("core/schedule_game_time")
local M = {}

function M.jn_X1_00a(keys)
	local caster = keys.caster
	local ab = keys.ability
	if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(-1) then
		caster:CastAbilityNoTarget(ab, caster:GetPlayerOwnerID())
	end
end

local function phantasm(keys, upgraded)
	local caster, ab = keys.caster or keys.target, keys.ability
	if not IsValidEntity(caster) or not IsValidEntity(ab) or not caster:IsAlive() or caster:IsIllusion() then return end
	local mode = tonumber(keys.Mode)
	if mode == 1 then
		if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(-1) then
			caster:CastAbilityNoTarget(ab, caster:GetPlayerOwnerID())
		end
		return
	end
	if mode == 3 then
		-- 每次短暂无敌开始时重置，重复的 OnDestroy 只能生成一个幻象。
		ab._x3Resolved = nil
		return
	end
	if mode ~= 2 or ab._x3Resolved then return end
	ab._x3Resolved = true
	local origin, yaw = caster:GetAbsOrigin(), caster:GetAngles().y
	local selfPosition, illusionPosition
	if upgraded then
		local angle = math.rad(yaw)
		selfPosition = Vector(origin.x - math.cos(angle) * 100, origin.y - math.sin(angle) * 100, origin.z)
		illusionPosition = Vector(origin.x, origin.y, origin.z)
	else
		local angle = math.rad(yaw + 90)
		local dx, dy = math.cos(angle) * 75, math.sin(angle) * 75
		local positions = {
			Vector(origin.x + dx, origin.y + dy, origin.z),
			Vector(origin.x - dx, origin.y - dy, origin.z),
		}
		selfPosition = table.remove(positions, RandomInt(1, #positions))
		illusionPosition = table.remove(positions, RandomInt(1, #positions))
	end
	FindClearSpaceForUnit(caster, selfPosition, true)
	CreateIllusionByUnit(caster, ab, illusionPosition, ab:GetSpecialValueFor("incoming_damage"),
		ab:GetSpecialValueFor("outgoing_damage"), ab:GetSpecialValueFor("duration"))
	-- CreateIllusionByUnit 只处理幻象的攻击指令，本体在位移后恢复进攻。
	AttackOrder({caster = caster})
end

function M.jn_X3_00c(keys)
	phantasm(keys, false)
end

function M.jn_X3_10c(keys)
	phantasm(keys, true)
end

function M.jn_X4_00a(keys)
	local caster = keys.attacker
	local ab = keys.ability
	if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(-1) then
		local targets = FindUnitsInRadius(caster:GetTeamNumber(), caster:GetOrigin(), nil, ab:GetCastRange(), DOTA_UNIT_TARGET_TEAM_FRIENDLY, DOTA_UNIT_TARGET_BASIC+DOTA_UNIT_TARGET_HERO, 0, FIND_CLOSEST, true)
		local target
		local hppercent = 100
		for i = #targets, 1, -1 do
			local unit = targets[i]
			if not IsCommander(unit) and not unit:HasAbility("build_base") and not unit:HasAbility("kexuanmajia") then
				local health = unit:GetHealthPercent()
				if health > 5 and health <= 70 and hppercent > health then
					target = unit
					hppercent = health
				end
			end
		end
		if target then
			caster:CastAbilityOnTarget(target, ab, caster:GetPlayerOwnerID())
		end
	end
end

local function healEffect(source, target, attachment)
	local particleId = ParticleManager:CreateParticle("particles/units/heroes/hero_furion/furion_wrath_of_nature_old.vpcf", PATTACH_CUSTOMORIGIN, target)
	-- 传送门等友方实体也能成为中继。只修正两端的显示，不改变弹射目标和衰减。
	fx.bind(particleId, 0, source, attachment, true)
	fx.bind(particleId, 1, target, "attach_hitloc", true)
	ParticleManager:ReleaseParticleIndex(particleId)
	target:EmitSound("Hero_Enchantress.EnchantCast")
end

function M.jn_X4_00a_heal(keys)
	local caster = keys.caster
	local ab = keys.ability
	local target = keys.target
	local heal = ab:GetSpecialValueFor("heal")
	local healreduce = ab:GetSpecialValueFor("healreduce")*0.01
	local maxcount = ab:GetSpecialValueFor("count")
	local count = 0
	local group = {}
	local period = 0.2
	healEffect(caster, target, "attach_attack1")
	scheduleGameTime(GameRules:GetGameModeEntity(), "jn_X4_00a", period, function()
		if not IsValidEntity(caster) or not IsValidEntity(target) or not IsValidEntity(ab) then return end
		target:Heal(heal, caster)
		if count >= maxcount then return end
		table.insert(group, target)
		local targets = FindUnitsInRadius(caster:GetTeamNumber(), target:GetOrigin(), nil, ab:GetSpecialValueFor("radius"),
			DOTA_UNIT_TARGET_TEAM_FRIENDLY, DOTA_UNIT_TARGET_BASIC + DOTA_UNIT_TARGET_HERO, 0, FIND_CLOSEST, true)
		local newtarget
		local hppercent = 100
		for i = #targets, 1, -1 do
			local unit = targets[i]
			if not targeting.wasHit(group, unit) and not IsCommander(unit)
				and not unit:HasAbility("build_base") and not unit:HasAbility("kexuanmajia") then
				local health = unit:GetHealthPercent()
				if hppercent >= health then
					newtarget = unit
					hppercent = health
				end
			end
		end
		if not newtarget then return end
		healEffect(target, newtarget, "attach_hitloc")
		target = newtarget
		heal = heal * (1 - healreduce)
		count = count + 1
		return period
	end)
end

local rangedBounce = {
	thinkName = "jn_X4_00b",
	sound = "n_creep_Ranged.ProjectileImpact",
	followUp = function(...) jn_X4_00b_1(...) end,
}

function M.jn_X4_00b_1(caster, ab, target, damage, reducedamage, count, maxcount, group, effectname)
	bounce(rangedBounce, caster, ab, target, damage, reducedamage, count, maxcount, group, effectname)
end

function M.jn_X4_00b(keys)
	local caster = keys.attacker
	local ab = keys.ability
	local target = keys.target
	local damage = keys.Damage
	jn_X4_00b_1(caster,ab,target,damage,ab:GetSpecialValueFor("reducedamage")*0.01,0,ab:GetSpecialValueFor("count"),{},keys.EffectName)
end

function M.jn_X5_00a(keys)
	local ab = keys.ability
	if keys.Mode == 1 then
		local caster = keys.attacker
		local target = keys.target
		local cost = ab._manaCost
		if cost == nil then
			cost = ab:GetManaCost(-1)
			ab._manaCost = cost
		end
		if ab:IsCooldownReady() and caster:GetMana() >= cost then
			caster:CastAbilityOnTarget(target, ab, caster:GetPlayerOwnerID())
		end
	end
	if keys.Mode == 2 then
		local caster = keys.caster
		local target = keys.target
		local radius = ab._x5aRadius
		if radius == nil then
			radius = ab:GetSpecialValueFor("radius")
			ab._x5aRadius = radius
		end
		local damage = ab._x5aDamage
		if damage == nil then
			damage = ab:GetSpecialValueFor("damage")
			ab._x5aDamage = damage
		end
		local maxcount = ab._x5aCount
		if maxcount == nil then
			maxcount = ab:GetSpecialValueFor("count")
			ab._x5aCount = maxcount
		end
		local targets = FindUnitsInRadius(caster:GetTeamNumber(), target:GetOrigin(), nil, radius, DOTA_UNIT_TARGET_TEAM_ENEMY, DOTA_UNIT_TARGET_BASIC+DOTA_UNIT_TARGET_HERO, 0, FIND_CLOSEST, true)
		local count = 0
		local casterOrigin = caster:GetOrigin()
		for i,unit in pairs(targets) do
			if count >= maxcount then break end
			count = count + 1
			local unitOrigin = unit:GetOrigin()
			local particleId = ParticleManager:CreateParticle("particles/units/heroes/hero_lion/lion_spell_finger_of_death.vpcf", PATTACH_CUSTOMORIGIN, target)
			ParticleManager:SetParticleControlEnt(particleId, 0, caster, PATTACH_POINT_FOLLOW, "attach_attack1", casterOrigin, true)
			ParticleManager:SetParticleControlEnt(particleId, 1, unit, PATTACH_POINT_FOLLOW, "attach_hitloc", unitOrigin, true)
			ParticleManager:SetParticleControlEnt(particleId, 2, unit, PATTACH_POINT_FOLLOW, "attach_hitloc", unitOrigin, true)
			ParticleManager:ReleaseParticleIndex(particleId)
			DamageManager:SpellDamage(caster,unit,damage)
		end
	end
end

function M.jn_X5_00b(keys)
	local caster = keys.caster
	local ab = keys.ability
	local target = keys.target
	target:Purge(true, false, false, false, false)
	if HasLabel(target,"SummonUnit") then
		DamageManager:SpellDamage(caster,target,ab:GetSpecialValueFor("damage"))
	end
end

function M.jn_X5_00c(keys)
	local caster = keys.caster
	local ab = keys.ability
	local target = keys.target
	local absorb = ab._x5Absorb
	if absorb == nil then
		absorb = ab:GetSpecialValueFor("absorb")
		ab._x5Absorb = absorb
	end
	ab:ApplyDataDrivenModifier(caster, target, keys.ModifierName, nil)
	target:SetContextNum("jn_X5_00c_absorb", absorb, 0)
	if CombatSystem and CombatSystem.NoteX5Shield then
		CombatSystem:NoteX5Shield(target, "jn_X5_00c", absorb)
	end
end

function M.jn_X5_10c(keys)
	local caster, ab = targeting.intervalSource(keys)
	local target = keys.target
	if not caster or not IsValidEntity(target) or not target:IsAlive() then return end
	local absorb = ab._x5Absorb
	if absorb == nil then
		absorb = ab:GetSpecialValueFor("absorb")
		ab._x5Absorb = absorb
	end
	ab:ApplyDataDrivenModifier(caster, target, keys.ModifierName, nil)
	target:SetContextNum("jn_X5_10c_absorb", absorb, 0)
	if CombatSystem and CombatSystem.NoteX5Shield then
		CombatSystem:NoteX5Shield(target, "jn_X5_10c", absorb)
	end
end

function M.jn_X6_00b(keys)
	local caster = keys.attacker
	local ab = keys.ability
	local cost = ab._manaCost
	if cost == nil then
		cost = ab:GetManaCost(-1)
		ab._manaCost = cost
	end
	if ab:IsCooldownReady() and caster:GetMana() >= cost then
		caster:CastAbilityNoTarget(ab, caster:GetPlayerOwnerID())
	end
end

function M.jn_X8_00b(keys)
	local caster = keys.attacker
	local ab = keys.ability
	local cost = ab._manaCost
	if cost == nil then
		cost = ab:GetManaCost(-1)
		ab._manaCost = cost
	end
	if ab:IsCooldownReady() and caster:GetMana() >= cost then
		caster:CastAbilityNoTarget(ab, caster:GetPlayerOwnerID())
	end
end

function M.Devour(keys)
	local caster = keys.caster
	local target = FindUnitsInRadius(
		caster:GetTeamNumber(),
		caster:GetAbsOrigin(),
		nil,
		500,
		DOTA_UNIT_TARGET_TEAM_ENEMY,
		DOTA_UNIT_TARGET_BASIC,
		DOTA_UNIT_TARGET_FLAG_NONE,
		FIND_ANY_ORDER,
		true)
	local ab = keys.ability
	if (target[1]) then
		for i=0,target[1]:GetAbilityCount()-1 do
			local target_ab=target[1]:GetAbilityByIndex(i)
			if (target_ab) then
				local abname=target_ab:GetAbilityName()
				if string.find(abname, "jn") and abname ~= "jn_E2_11" and not caster:HasAbility(abname) then
					AbilityManager:AddAndSet( caster, abname)
				end
			end
		end
		target[1]:Kill(ab,caster)
	end

end

function M.jn_X7_00b(keys)
	local caster = keys.attacker
	local ab = keys.ability
	local target = keys.attacker
	local damage = keys.Damage
	if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(-1) then
		caster:SpendMana(ab:GetManaCost(-1), ab)
		DoCleaveAttack(caster, target, ab, damage*ab:GetSpecialValueFor("cleave_damage")*0.01,150,400, 600,"particles/units/heroes/hero_sven/sven_spell_great_cleave.vpcf")
	end
end

return M
