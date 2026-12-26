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
	if not ab:IsCooldownReady() or caster:GetMana() < ab:GetManaCost(ab:GetLevel()) then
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
		if not IsCommander(unit) and not HasLabel(unit, label) and not HasLabel(unit, "SummonUnit")
			and unit ~= caster and not unit:HasModifier(keys.ModifierName)
			and not unit:HasAbility("build_base") and not unit:HasAbility("kexuanmajia") then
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
	if target then
		AddLabel(target, label)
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

function M.jn_F2_00_removelabel(keys)
	local target = keys.target
	if target.jn_F2_00_particle then
		ParticleManager:DestroyParticle(target.jn_F2_00_particle, true)
	end
	RemoveLabel(target,"jn_F2_00")
end

function M.jn_F2_00_particle(keys)
	local caster = keys.caster
	local ab = keys.ability
	local target = keys.target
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
		DamageManager:CustonDamage(caster,target,UnitManager:GetAttackTypeFromName(caster:GetUnitName()),ab:GetSpecialValueFor("damage"),false)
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
	if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(ab:GetLevel()) then
		caster:CastAbilityOnPosition(caster:GetAbsOrigin()+(target:GetAbsOrigin()-caster:GetAbsOrigin()):Normalized()*300, ab, caster:GetPlayerOwnerID())
	end
end

function M.jn_F3_11_heal(keys)
	local caster = keys.caster
	local target = keys.target
	if target:GetUnitName() ~= "npc_unit_F3_11a_BB" then
		target:Heal(keys.HealAmount, caster)
	end
end

function M.npc_unit_F4_1a_BZ_spawn(keys) --召唤死灵战士
	local u_unit
	if keys.TargetUnit == "CASTER" then
		u_unit = keys.caster
	elseif keys.TargetUnit == "TARGET" then
		u_unit = keys.target
	elseif keys.TargetUnit == "UNIT" then
		u_unit = keys.unit
	elseif keys.TargetUnit == "ATTACKER" then
		u_unit = keys.attacker
	else
		u_unit = keys.caster
	end
	u_unit:AddAbility("ability_dummy")
	local ab = u_unit:FindAbilityByName("ability_dummy")
	local modifiername = "npc_unit_F4_1a_BZ_spawn"
	local targets = FindUnitsInRadius(u_unit:GetTeamNumber(), u_unit:GetOrigin(), nil, 300, DOTA_UNIT_TARGET_TEAM_FRIENDLY, DOTA_UNIT_TARGET_BASIC+DOTA_UNIT_TARGET_HERO, 0, FIND_CLOSEST, true)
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
	for i=1,keys.UnitCount do
		ab:ApplyDataDrivenModifier(u_unit, u_unit, modifiername, nil)
	end
	u_unit:RemoveAbility("ability_dummy")
end

function M.npc_unit_F4_10_PZ_death(keys)
	local caster = keys.caster
	if caster then
		if caster.jn_F4_11a_count ~= nil then
			caster.jn_F4_11a_count = caster.jn_F4_11a_count - 1
		end
	end
end

function M.jn_F4_00(keys)
	local caster = keys.caster
	local ab = keys.ability
	if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(ab:GetLevel()) then
		caster:CastAbilityImmediately(ab, caster:GetPlayerOwnerID())
	end
end

function M.jn_F4_11a(keys)
	local caster = keys.caster
	local unit = keys.unit
	if unit:GetUnitName() == "npc_unit_F4_10_PZ" then
		if caster.jn_F4_11a_count == nil then
			caster.jn_F4_11a_count = 0
		end
		if caster.jn_F4_11a_count < 3 then
			caster.jn_F4_11a_count = caster.jn_F4_11a_count + 1
			keys.TargetUnit=caster
			keys.UnitCount=1
			npc_unit_F4_1a_BZ_spawn(keys)
		end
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
	RemoveLabel(target,"jn_F6_00")
	target.jn_F6_00_absorb = 0
end

function M.jn_F6_00_buff(keys)
	local caster = keys.unit
	local damage = keys.Damage
	local absorb = caster.jn_F6_00_absorb or 0
	absorb = absorb + damage
	if absorb >= keys.DamageAbsorb then
		caster:RemoveModifierByName("modifier_jn_F6_00_buff")
	else
		caster.jn_F6_00_absorb = absorb
	end
end

function M.jn_F7_00(keys)
	local caster = keys.attacker
	local target = keys.unit
	if target:GetUnitName() ~= "npc_unit_huweidui_left_BZ" and target:GetUnitName() ~= "npc_unit_huweidui_right_BZ" then
		local bounty = target:GetGoldBounty()*1.5
		if bounty ~= 0 then
			local PlayerPosition = PlayerCalc:GetPlayerPositionByID(caster:GetPlayerOwnerID())
			PlayerResource:SetGold(caster:GetPlayerOwnerID(), PlayerResource:GetGold(caster:GetPlayerOwnerID())+bounty, false)
			PlayerS[PlayerPosition].MVP_TotalGold = PlayerS[PlayerPosition].MVP_TotalGold + bounty
			local particleId = ParticleManager:CreateParticleForTeam("particles/units/heroes/hero_alchemist/alchemist_lasthit_msg_gold.vpcf", PATTACH_ABSORIGIN_FOLLOW, caster, caster:GetTeam())
			local presymbol = 0
			local digits = 0

			if bounty ~= nil then
				digits = #tostring(bounty)
			end
			if presymbol ~= nil then
				digits = digits + 1
			end

			ParticleManager:SetParticleControl(particleId, 1, Vector(presymbol, tonumber(bounty), 0))
			ParticleManager:SetParticleControl(particleId, 2, Vector(1, digits, 0))
			ParticleManager:SetParticleControl(particleId, 3, Vector(255,204,0))
		end
	end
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
	if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(ab:GetLevel()) then
		local targets = FindUnitsInRadius(
			caster:GetTeamNumber(), caster:GetOrigin(), nil, ab:GetCastRange(),
			DOTA_UNIT_TARGET_TEAM_ENEMY, DOTA_UNIT_TARGET_BASIC + DOTA_UNIT_TARGET_HERO, 0, FIND_CLOSEST, true)
		for i = 1, #targets do
			local unit = targets[i]
			if not HasLabel(unit, label) and not HasLabel(unit, "SummonUnit") and not unit:HasModifier(keys.ModifierName) then
				AddLabel(unit, label)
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
	if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(ab:GetLevel()) then
		local targets = FindUnitsInRadius(caster:GetTeamNumber(), caster:GetOrigin(), nil, ab:GetCastRange(), DOTA_UNIT_TARGET_TEAM_ENEMY, DOTA_UNIT_TARGET_BASIC+DOTA_UNIT_TARGET_HERO, 0, FIND_CLOSEST, true)
		if #targets > 0 then
			local target = targets[RandomInt(1, #targets)]
			caster:CastAbilityOnTarget(target, ab, caster:GetPlayerOwnerID())
		end
	end
end

function M.jn_F9_10_aura(keys)
	local caster = keys.caster
	local ab = keys.ability
	local target = keys.target
	if keys.Mode == 1 then
		if target:GetUnitName() == "npc_unit_F9_00_MW" then
			ab:ApplyDataDrivenModifier(caster, target, "modifier_jn_F9_10_buff", nil)
		end
	end
	if keys.Mode == 2 then
		target:RemoveModifierByNameAndCaster("modifier_jn_F9_10_buff", caster)
	end
end

function M.jn_F9_10(keys)
	if keys.Mode == 1 or keys.Mode == 2 then
		local caster = keys.unit
		local ab = keys.ability
		local event_ab = keys.event_ability
		local target = keys.target
		if event_ab and event_ab:GetAbilityName() == "jn_F9_00" then
			local multicast_2_times = ab:GetSpecialValueFor("multicast_2_times_extra")
			local multicast_3_times = ab:GetSpecialValueFor("multicast_3_times_extra")
			if keys.Mode == 2 then
				multicast_2_times = ab:GetSpecialValueFor("multicast_2_times")
				multicast_3_times = ab:GetSpecialValueFor("multicast_3_times")
			end
			local multicast_delay = event_ab:GetSpecialValueFor("multicast_delay")
			if RandomInt(0, 100) <= multicast_3_times then
				local times = 1
				local particleId = ParticleManager:CreateParticle("particles/units/heroes/hero_ogre_magi/ogre_magi_multicast.vpcf", PATTACH_OVERHEAD_FOLLOW, target)
				ParticleManager:SetParticleControl(particleId, 1, Vector(times,2,0))
				EmitSoundOn("Hero_OgreMagi.Fireblast.x2", caster)
				local last_time = GameRules:GetGameTime()
				GameRules:GetGameModeEntity():SetContextThink(DoUniqueString("jn_F9_10"),
					function()
						local now = GameRules:GetGameTime()
						if now - last_time >= multicast_delay then
							last_time = now
							times = times + 1
							local duration = event_ab:GetSpecialValueFor("stuntime")
							if target:IsConsideredHero() then
								duration = event_ab:GetSpecialValueFor("stuntime_to_king")
							end
							target:RemoveModifierByName("modifier_jn_F9_00_buff")
							event_ab:ApplyDataDrivenModifier(caster, target, "modifier_jn_F9_00_buff", {Duration=duration})
							ParticleManager:DestroyParticle(particleId, true)
							particleId = ParticleManager:CreateParticle("particles/units/heroes/hero_ogre_magi/ogre_magi_multicast.vpcf", PATTACH_OVERHEAD_FOLLOW, target)
							if times == 3 then
								ParticleManager:SetParticleControl(particleId, 1, Vector(times,1,multicast_delay*times))
								return nil
							else
								ParticleManager:SetParticleControl(particleId, 1, Vector(times,2,0))
							end
						end
						return 1/30
					end
				,1/30)
			elseif RandomInt(0, 100) <= multicast_2_times then
				local times = 1
				local particleId = ParticleManager:CreateParticle("particles/units/heroes/hero_ogre_magi/ogre_magi_multicast.vpcf", PATTACH_OVERHEAD_FOLLOW, target)
				ParticleManager:SetParticleControl(particleId, 1, Vector(times,2,0))
				EmitSoundOn("Hero_OgreMagi.Fireblast.x1", caster)
				local last_time = GameRules:GetGameTime()
				GameRules:GetGameModeEntity():SetContextThink(DoUniqueString("jn_F9_10"),
					function()
						local now = GameRules:GetGameTime()
						if now - last_time >= multicast_delay then
							last_time = now
							times = times + 1
							local duration = event_ab:GetSpecialValueFor("stuntime")
							if target:IsConsideredHero() then
								duration = event_ab:GetSpecialValueFor("stuntime_to_king")
							end
							target:RemoveModifierByName("modifier_jn_F9_00_buff")
							event_ab:ApplyDataDrivenModifier(caster, target, "modifier_jn_F9_00_buff", {Duration=duration})
							ParticleManager:DestroyParticle(particleId, true)
							particleId = ParticleManager:CreateParticle("particles/units/heroes/hero_ogre_magi/ogre_magi_multicast.vpcf", PATTACH_OVERHEAD_FOLLOW, target)
							if times == 2 then
								ParticleManager:SetParticleControl(particleId, 1, Vector(times,1,multicast_delay*times))
								return nil
							else
								ParticleManager:SetParticleControl(particleId, 1, Vector(times,2,0))
							end
						end
						return 1/30
					end
				,1/30)
			end
		end
	end
	if keys.Mode == 3 then
		local caster = keys.attacker
		local ab = keys.ability
		caster:GiveMana(ab:GetSpecialValueFor("mana"))
	end
end

function M.jn_F9_11(keys)
	local caster = keys.attacker
	local ab = keys.ability
	local target = keys.target
	if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(ab:GetLevel()) then
		if UnitFilter(target,DOTA_UNIT_TARGET_TEAM_ENEMY,DOTA_UNIT_TARGET_BASIC,0,caster:GetTeamNumber()) == UF_SUCCESS then
			caster:CastAbilityOnTarget(target, ab, caster:GetPlayerOwnerID())
		end
	end
end

return M
