local targeting = require("abilities/targeting")
local removeAuraChild = require("abilities/aura_child")
local common = require("abilities/common")
local scheduleGameTime = require("core/schedule_game_time")
local goldLedger = require("core/gold")
local M = {}

local supportSpells = {
	jn_F1_00 = { preferInjured = true, fallbackSelf = true },
	jn_F2_00 = { preferInjured = true, meleeOnly = true },
	jn_F3_00 = { fallbackSelf = true },
	jn_F5_00 = { meleeOnly = true },
	jn_F6_00 = { preferInjured = true, meleeOnly = true },
}

local function castSupport(keys, label)
	local caster = keys.attacker
	local ab = keys.ability
	if not IsValidEntity(caster) or not IsValidEntity(ab) then return end
	if not ab:IsCooldownReady() or caster:GetMana() < ab:GetManaCost(-1) then
		return
	end

	local options = supportSpells[label]
	local flags = options.meleeOnly and DOTA_UNIT_TARGET_FLAG_MELEE_ONLY or 0
	local targets = FindUnitsInRadius(
		caster:GetTeamNumber(), caster:GetOrigin(), nil, ab:GetCastRange(),
		DOTA_UNIT_TARGET_TEAM_FRIENDLY, DOTA_UNIT_TARGET_BASIC + DOTA_UNIT_TARGET_HERO,
		flags, FIND_CLOSEST, true)
	local target
	local lowest = 100
	-- 倒序保留同血量时的优先级。把候选者按原顺序收拢到末尾，随机回退仍用原上下界。
	local first = #targets + 1
	for i = #targets, 1, -1 do
		local unit = targets[i]
		if IsValidEntity(unit) and unit ~= caster and not IsCommander(unit)
			and not HasLabel(unit, label) and not HasLabel(unit, "SummonUnit")
			and not unit:HasModifier(keys.ModifierName) and not unit:HasAbility("build_base")
			and not unit:HasAbility("kexuanmajia") and not unit:HasAbility("majia") and GetAandDSystem and GetAandDSystem(unit) then
			first = first - 1
			targets[first] = unit
			if options.preferInjured then
				local health = unit:GetHealthPercent()
				if health < lowest and health > 5 then
					target = unit
					lowest = health
				end
			end
		end
	end

	if not target then
		local count = #targets - first + 1
		if count > 0 then
			target = targets[first - 1 + RandomInt(1, count)]
		elseif options.fallbackSelf and not HasLabel(caster, label) and not caster:HasModifier(keys.ModifierName) then
			target = caster
		end
	end
	if target and AddLabel(target, label) then
		caster:CastAbilityOnTarget(target, ab, caster:GetPlayerOwnerID())
	end
end

function M.jn_F1_00(keys)
	castSupport(keys, "jn_F1_00")
end

function M.jn_F1_00_removelabel(keys)
	local target = keys.target
	RemoveLabel(target,"jn_F1_00")
end

function M.jn_F2_00(keys)
	castSupport(keys, "jn_F2_00")
end

local function releaseFrostArmor(target)
	local id = target.jn_F2_00_particle
	if not id then return end
	target.jn_F2_00_particle = nil
	ParticleManager:DestroyParticle(id, true)
	ParticleManager:ReleaseParticleIndex(id)
end

function M.jn_F2_00_removelabel(keys)
	local target = keys.target
	if not IsValidEntity(target) then return end
	releaseFrostArmor(target)
	RemoveLabel(target,"jn_F2_00")
end

function M.jn_F2_00_particle(keys)
	local target = keys.target
	if not IsValidEntity(target) then return end
	releaseFrostArmor(target)
	target.jn_F2_00_particle = ParticleManager:CreateParticle("particles/units/heroes/hero_lich/lich_frost_armor.vpcf", PATTACH_OVERHEAD_FOLLOW, target)
	ParticleManager:SetParticleControl(target.jn_F2_00_particle, 1, Vector(target:GetHullRadius(),0,0))
	ParticleManager:SetParticleControlEnt(target.jn_F2_00_particle, 2, target, PATTACH_CUSTOMORIGIN_FOLLOW, "attach_hitloc", target:GetOrigin(), true)
end

function M.jn_F2_10b(keys)
	local caster = keys.attacker
	local ab = keys.ability
	if ab.count == nil then
		ab.count = 0
	end
	ab.count = ab.count + 1
	if ab.count == ab:GetSpecialValueFor("attackcount") then
		ab.count = 0
		local target = keys.target
		local particleId = ParticleManager:CreateParticle("particles/units/heroes/hero_lich/lich_frost_nova.vpcf",PATTACH_ABSORIGIN,caster)
		ParticleManager:SetParticleControlEnt(particleId,0,target,PATTACH_POINT_FOLLOW,"attach_hitloc",target:GetOrigin(),true)
		ParticleManager:ReleaseParticleIndex(particleId)
		target:EmitSound("Ability.FrostNova")
		DamageManager:CustomDamage(caster,target,UnitManager:GetAttackTypeFromName(caster:GetUnitName()),ab:GetSpecialValueFor("damage"),false)
	end
end

function M.jn_F3_00(keys)
	castSupport(keys, "jn_F3_00")
end

function M.jn_F3_00_removelabel(keys)
	local target = keys.target
	RemoveLabel(target,"jn_F3_00")
end

function M.jn_F3_11(keys)
	local caster = keys.attacker
	local ab = keys.ability
	local target = keys.target
	if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(-1) then
		local casterOrigin = caster:GetAbsOrigin()
		caster:CastAbilityOnPosition(casterOrigin+(target:GetAbsOrigin()-casterOrigin):Normalized()*300, ab, caster:GetPlayerOwnerID())
	end
end

local function wardPulse(keys, damage)
	local caster, target = keys.caster, keys.target
	if not IsValidEntity(caster) or not IsValidEntity(target) then return end
	if target:GetTeamNumber() ~= caster:GetTeamNumber() then
		if damage ~= nil then DamageManager:SpellDamage(caster, target, damage) end
	elseif target:GetUnitName() ~= "npc_unit_F3_11a_BB" then
		target:Heal(keys.HealAmount, caster)
	end
end

-- 热重载前的守卫仍可能调用旧 KV 的友方治疗入口。
function M.jn_F3_11_heal(keys)
	wardPulse(keys)
end

-- 同一事件的两个 ActOnTargets 会共用最后一份参数。由 KV 选择范围，每个目标只结算一次。
function M.jn_F3_11_pulse(keys)
	wardPulse(keys, keys.Damage)
end

local function notifyNearbyF4_11a(caster)
	if not IsValidEntity(caster) or caster:GetUnitName() ~= "npc_unit_F4_10_PZ" then return end
	local origin = caster:GetOrigin()
	local allies = FindUnitsInRadius(
		caster:GetTeamNumber(), origin, nil, 500,
		DOTA_UNIT_TARGET_TEAM_FRIENDLY, DOTA_UNIT_TARGET_HERO + DOTA_UNIT_TARGET_BASIC,
		DOTA_UNIT_TARGET_FLAG_INVULNERABLE or 0, FIND_ANY_ORDER, false
	)
	for i = 1, #allies do
		local ally = allies[i]
		if IsValidEntity(ally) and (not ally.IsAlive or ally:IsAlive()) and not (ally.HasAbility and ally:HasAbility("build_base")) then
			local ab = ally.FindAbilityByName and ally:FindAbilityByName("jn_F4_11a")
			if IsValidEntity(ab) and (not ab.GetLevel or ab:GetLevel() > 0) then
				local rawRadius = ab.GetSpecialValueFor and ab:GetSpecialValueFor("radius")
				local radius = (rawRadius and rawRadius > 0) and rawRadius or 500
				local inRange = true
				if radius < 500 and ally.GetOrigin and origin and origin.x ~= nil and origin.y ~= nil then
					local ao = ally:GetOrigin()
					if ao and ao.x ~= nil and ao.y ~= nil then
						local dx, dy = ao.x - origin.x, ao.y - origin.y
						inRange = (dx * dx + dy * dy) <= radius * radius
					end
				end
				if inRange then
					M.jn_F4_11a({caster = ally, unit = caster, ability = ab})
				end
			end
		end
	end
end

function M.npc_unit_F4_1a_BZ_spawn(keys) --召唤死灵战士
	local u_unit = targeting.resolve(keys, keys.TargetUnit, keys.caster)
	local amount = tonumber(keys.UnitCount)
	if not IsValidEntity(u_unit) or not amount or amount < 1 then return false end
	local shouldNotify = (keys.NotifyF4_11a == "1" or keys.NotifyF4_11a == 1)
	-- 兵种默认技能也负责标签。重复添加再移除会把已有实例降至 0 级。
	local ab = common.labelAbility(u_unit, true)
	if not ab then
		if shouldNotify then notifyNearbyF4_11a(u_unit) end
		return false
	end
	local modifiername = "npc_unit_F4_1a_BZ_spawn"
	local targets = FindUnitsInRadius(u_unit:GetTeamNumber(), u_unit:GetOrigin(), nil, 300, DOTA_UNIT_TARGET_TEAM_FRIENDLY, DOTA_UNIT_TARGET_BASIC+DOTA_UNIT_TARGET_HERO, 0, FIND_ANY_ORDER, false)
	local count = 0
	for i = #targets, 1, -1 do
		if targets[i]:HasAbility("jn_F4_11b") then
			count = count + 1
			if count == 4 then break end
		end
	end
	if count > 0 then
		modifiername = "npc_unit_F4_1a_BZ_spawn_"..count
	end
	for i = 1, amount do
		ab:ApplyDataDrivenModifier(u_unit, u_unit, modifiername, nil)
	end
	if shouldNotify then
		notifyNearbyF4_11a(u_unit)
	end
	return true
end

function M.npc_unit_F4_10_PZ_death(keys)
	local caster = keys.caster
	if IsValidEntity(caster) and (caster.jn_F4_11a_count or 0) > 0 then
		caster.jn_F4_11a_count = caster.jn_F4_11a_count - 1
	end
end

function M.jn_F4_00(keys)
	local caster = keys.caster
	local ab = keys.ability
	if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(-1) then
		caster:CastAbilityImmediately(ab, caster:GetPlayerOwnerID())
	end
end

function M.jn_F4_11a(keys)
	local caster = keys.caster
	local unit = keys.unit
	if not IsValidEntity(caster) or not IsValidEntity(unit) or unit:GetUnitName() ~= "npc_unit_F4_10_PZ" then return end
	local count = caster.jn_F4_11a_count or 0
	local rawMax = IsValidEntity(keys.ability) and keys.ability.GetSpecialValueFor and keys.ability:GetSpecialValueFor("maxcount")
	local maxCount = (rawMax and rawMax > 0) and rawMax or 3
	if count >= maxCount then return end
	caster.jn_F4_11a_count = count + 1
	if not M.npc_unit_F4_1a_BZ_spawn({caster = caster, UnitCount = 1}) then
		caster.jn_F4_11a_count = count
	end
end

function M.jn_F5_00(keys)
	castSupport(keys, "jn_F5_00")
end

function M.jn_F5_00_removelabel(keys)
	local target = keys.target
	RemoveLabel(target,"jn_F5_00")
end

function M.jn_F6_00(keys)
	castSupport(keys, "jn_F6_00")
end

function M.jn_F6_00_removelabel(keys)
	local target = keys.target
	if not IsValidEntity(target) then return end
	RemoveLabel(target,"jn_F6_00")
	target.jn_F6_00_absorb = 0
end

local baseShield = "modifier_jn_F6_00_buff"
local upgradedShield = "modifier_jn_F6_10_buff"

function M.jn_F6_00_buff(keys)
	local target = keys.unit
	local damage, limit = tonumber(keys.Damage), tonumber(keys.DamageAbsorb)
	if not IsValidEntity(target) or not damage or not limit then return end
	local absorb = (target.jn_F6_00_absorb or 0) + damage
	if absorb < limit then
		target.jn_F6_00_absorb = absorb
		return
	end
	-- 两级护盾共用互斥标签和回调。技能在护盾到期前卸载时按实际增益判定。
	local shield = keys.ModifierName
	if shield ~= baseShield and shield ~= upgradedShield then
		if IsValidEntity(keys.ability) then
			shield = keys.ability:GetAbilityName() == "jn_F6_10" and upgradedShield or baseShield
		else
			shield = target:HasModifier(upgradedShield) and upgradedShield or baseShield
		end
	end
	target.jn_F6_00_absorb = 0
	target:RemoveModifierByName(shield)
end

function M.jn_F7_00(keys)
	local caster = keys.attacker
	local target = keys.unit
	if not IsValidEntity(caster) or not IsValidEntity(target) then return end
	local name = target:GetUnitName()
	if name == "npc_unit_huweidui_left_BZ" or name == "npc_unit_huweidui_right_BZ" then return end
	-- SetGold 每笔只入账整数。统计和飘字必须使用同一笔实际金额。
	local bounty = math.floor(target:GetGoldBounty() * 1.5)
	if bounty <= 0 then return end
	local pid = caster:GetPlayerOwnerID()
	local player = PlayerS[PlayerCalc:GetPlayerPositionByID(pid)]
	if not player then return end
	goldLedger.credit(pid, bounty)
	player.MVP_TotalGold = player.MVP_TotalGold + bounty
	local particleId = ParticleManager:CreateParticleForTeam("particles/units/heroes/hero_alchemist/alchemist_lasthit_msg_gold.vpcf", PATTACH_ABSORIGIN_FOLLOW, caster, caster:GetTeam())
	ParticleManager:SetParticleControl(particleId, 1, Vector(0, bounty, 0))
	ParticleManager:SetParticleControl(particleId, 2, Vector(1, #tostring(bounty) + 1, 0))
	ParticleManager:SetParticleControl(particleId, 3, Vector(255,204,0))
	ParticleManager:ReleaseParticleIndex(particleId)
end

function M.jn_F7_10(keys)
	local caster = keys.attacker
	local ab = keys.ability
	local target = keys.target
	if target:GetHealthPercent() <= 30 then
		ab:ApplyDataDrivenModifier(caster, caster, "modifier_jn_F7_10_buff", {Duration=ab:GetSpecialValueFor("duration")})
	end
end

local function castEnemyDebuff(keys, label)
	local caster = keys.attacker
	local ab = keys.ability
	if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(-1) then
		local targets = FindUnitsInRadius(
			caster:GetTeamNumber(), caster:GetOrigin(), nil, ab:GetCastRange(),
			DOTA_UNIT_TARGET_TEAM_ENEMY, DOTA_UNIT_TARGET_BASIC + DOTA_UNIT_TARGET_HERO, 0, FIND_CLOSEST, true)
		for i = 1, #targets do
			local unit = targets[i]
			if IsValidEntity(unit) and not HasLabel(unit, label) and not HasLabel(unit, "SummonUnit")
				and not unit:HasModifier(keys.ModifierName) and AddLabel(unit, label) then
				caster:CastAbilityOnTarget(unit, ab, caster:GetPlayerOwnerID())
				return
			end
		end
	end
end

function M.jn_F8_00(keys)
	castEnemyDebuff(keys, "jn_F8_00")
end

function M.jn_F8_00_removelabel(keys)
	local target = keys.target
	RemoveLabel(target,"jn_F8_00")
end

function M.jn_F8_10a(keys)
	castEnemyDebuff(keys, "jn_F8_10a")
end

function M.jn_F8_10a_removelabel(keys)
	local target = keys.target
	RemoveLabel(target,"jn_F8_10a")
end

function M.jn_F9_00(keys)
	local caster = keys.attacker
	local ab = keys.ability
	local target = keys.target
	if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(-1) then
		local targets = FindUnitsInRadius(caster:GetTeamNumber(), caster:GetOrigin(), nil, ab:GetCastRange(), DOTA_UNIT_TARGET_TEAM_ENEMY, DOTA_UNIT_TARGET_BASIC+DOTA_UNIT_TARGET_HERO, 0, FIND_ANY_ORDER, false)
		if #targets > 0 then
			local target = targets[RandomInt(1, #targets)]
			caster:CastAbilityOnTarget(target, ab, caster:GetPlayerOwnerID())
		end
	end
end

local multicastAura = "modifier_jn_F9_10_aura"

function M.jn_F9_10_aura(keys)
	local caster, target = keys.caster, keys.target
	if not IsValidEntity(target) then return end
	local mode = tonumber(keys.Mode)
	local buff = "modifier_jn_F9_10_buff"
	if mode == 1 then
		if not IsValidEntity(caster) or not IsValidEntity(keys.ability) then return end
		if target:GetUnitName() == "npc_unit_F9_00_MW" then
			keys.ability:ApplyDataDrivenModifier(caster, target, buff, nil)
		end
	elseif mode == 2 then
		removeAuraChild(keys, buff, multicastAura)
	end
end

local function multicastParticle(target, count, final, delay)
	local particle = ParticleManager:CreateParticle("particles/units/heroes/hero_ogre_magi/ogre_magi_multicast.vpcf", PATTACH_OVERHEAD_FOLLOW, target)
	if final then
		ParticleManager:SetParticleControl(particle, 1, Vector(count, 1, delay * count))
		ParticleManager:ReleaseParticleIndex(particle)
	else
		ParticleManager:SetParticleControl(particle, 1, Vector(count, 2, 0))
		return particle
	end
end

function M.jn_F9_10(keys)
	local ab, mode = keys.ability, tonumber(keys.Mode)
	if not IsValidEntity(ab) then
		-- 两个光环重叠后首个来源被回收，原生光环会接替，子增益的技能句柄不会更新。
		local receiver = mode == 3 and keys.attacker or keys.unit
		if mode == 1 or not IsValidEntity(receiver) then return end
		local aura = receiver:FindModifierByName(multicastAura)
		if not aura then return end
		ab = aura:GetAbility()
		-- 交接的首帧，光环已有新施法者，技能句柄可能晚一帧才同步。
		if not IsValidEntity(ab) then
			local owner = aura:GetCaster()
			if IsValidEntity(owner) then ab = owner:FindAbilityByName("jn_F9_10") end
		end
		if not IsValidEntity(ab) then return end
	end
	if mode == 3 then
		if IsValidEntity(keys.attacker) then keys.attacker:GiveMana(ab:GetSpecialValueFor("mana")) end
		return
	end
	if mode ~= 1 and mode ~= 2 then return end
	local caster, target, fire = keys.unit, keys.target, keys.event_ability
	if not IsValidEntity(fire) or fire:GetAbilityName() ~= "jn_F9_00"
		or not IsValidEntity(caster) or not IsValidEntity(target) then return end

	-- 保留先判三重、未命中再独立判双重的随机序列。
	local suffix = mode == 1 and "_extra" or ""
	local total
	if RandomInt(0, 100) <= ab:GetSpecialValueFor("multicast_3_times" .. suffix) then
		total = 3
	elseif RandomInt(0, 100) <= ab:GetSpecialValueFor("multicast_2_times" .. suffix) then
		total = 2
	else
		return
	end
	local delay = fire:GetSpecialValueFor("multicast_delay")
	local count = 1
	local particle = multicastParticle(target, count, false, delay)
	EmitSoundOn("Hero_OgreMagi.Fireblast.x" .. (total - 1), caster)
	scheduleGameTime(GameRules:GetGameModeEntity(), "jn_F9_10", delay, function()
		ParticleManager:DestroyParticle(particle, true)
		ParticleManager:ReleaseParticleIndex(particle)
		if not IsValidEntity(caster) or not IsValidEntity(target) or not IsValidEntity(fire) then return end
		local duration = fire:GetSpecialValueFor(target:IsConsideredHero() and "stuntime_to_king" or "stuntime")
		target:RemoveModifierByName("modifier_jn_F9_00_buff")
		fire:ApplyDataDrivenModifier(caster, target, "modifier_jn_F9_00_buff", {Duration = duration})
		count = count + 1
		if not IsValidEntity(target) then return end
		particle = multicastParticle(target, count, count == total, delay)
		if count < total then return delay end
	end)
end

function M.jn_F9_11(keys)
	local caster = keys.attacker
	local ab = keys.ability
	local target = keys.target
	if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(-1) then
		if UnitFilter(target,DOTA_UNIT_TARGET_TEAM_ENEMY,DOTA_UNIT_TARGET_BASIC,0,caster:GetTeamNumber()) == UF_SUCCESS then
			caster:CastAbilityOnTarget(target, ab, caster:GetPlayerOwnerID())
		end
	end
end

return M
