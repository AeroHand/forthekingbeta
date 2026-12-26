local common = require("abilities/common")
local M = {}

function M.jn_G2_11(keys)
	local caster = keys.attacker
	local target = keys.unit
	if not IsValidEntity(target) or HasLabel(target, "SummonUnit") then return end
	local player = PlayerS[PlayerCalc:GetPlayerPositionByID(caster:GetPlayerOwnerID())]
	local hero = player and player.Hero
	if not IsValidEntity(hero) then return end
	local egg = CreateUnitByName("npc_unit_G2_1b_MC", caster:GetOrigin(), true, caster, caster, caster:GetTeamNumber())
	if not IsValidEntity(egg) then return end
	egg:AddNewModifier(nil, nil, "modifier_phased", {})
	-- 母体可能在孵化前被清理，保留产卵时的概率与玩家归属。
	local chance = keys.ability:GetSpecialValueFor("chance")
	common.scheduleGameTime(egg, "jn_G2_11", 5, function()
		if not egg:IsAlive() then return nil end
		if IsValidEntity(hero) then
			local owner = IsValidEntity(caster) and caster or hero
			common.createSummon(owner, "npc_unit_G2_1a_MC", egg:GetOrigin(), hero)
			if RandomInt(0, 100) <= chance then
				common.createSummon(owner, "npc_unit_G2_1a_MC", egg:GetOrigin(), hero)
			end
		end
		egg:RemoveSelf()
	end)
end

function M.jn_G3_11(keys)
	local caster = keys.attacker
	local ab = keys.ability
	local target = keys.unit
	local duration = keys.Duration
	if not IsValidEntity(target) or HasLabel(target, "SummonUnit") then return end
	local spawnunit = common.createSummon(caster, target:GetUnitName(), target:GetOrigin())
	if not spawnunit then return end
	ab:ApplyDataDrivenModifier(caster, spawnunit, "modifier_jn_G3_11_buff", nil)
	common.scheduleGameTime(spawnunit, "jn_G3_11", duration, function()
		spawnunit:RemoveSelf()
	end)
end

function M.jn_G4_00(keys)
	local caster = keys.caster
	local ab = keys.ability
	if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(ab:GetLevel()) then
		caster:CastAbilityNoTarget(ab, caster:GetPlayerOwnerID())
	end
end

function M.jn_G4_11(keys)
	local caster = keys.attacker
	local ab = keys.ability
	if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(ab:GetLevel()) then
		local targets = FindUnitsInRadius(caster:GetTeamNumber(), caster:GetOrigin(), nil, ab:GetCastRange(), DOTA_UNIT_TARGET_TEAM_FRIENDLY, DOTA_UNIT_TARGET_BASIC+DOTA_UNIT_TARGET_HERO, 0, FIND_CLOSEST, true)
		local target
		local hppercent = 100
		for i = #targets, 1, -1 do
			local unit = targets[i]
			if not IsCommander(unit) and not HasLabel(unit, "jn_G4_11") and not HasLabel(unit, "SummonUnit")
				and not unit:HasModifier(keys.ModifierName) and not unit:HasAbility("build_base") and not unit:HasAbility("kexuanmajia") then
				local health = unit:GetHealthPercent()
				if hppercent > health and health > 5 and health <= 80 then
					target = unit
					hppercent = health
				end
			end
		end
		if target then
			AddLabel(target,"jn_G4_11")
			caster:CastAbilityOnTarget(target, ab, caster:GetPlayerOwnerID())
		end
	end
end

function M.jn_G4_11_removelabel(keys)
	local target = keys.target
	RemoveLabel(target,"jn_G4_11")
end

function M.jn_G5_00(keys)
	local caster = keys.caster
	local ab = keys.ability
	if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(ab:GetLevel()) then
		caster:CastAbilityImmediately(ab, caster:GetPlayerOwnerID())
		ab:StartCooldown(99999)
	end
end

function M.jn_G5_10b(keys)
	local caster = keys.caster
	local ab = keys.ability
	if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(ab:GetLevel()) then
		caster:CastAbilityNoTarget(ab, caster:GetPlayerOwnerID())
	end
end

function M.jn_G6_11a(keys)
	local damage = keys.Damage
	local target = keys.target
	local number = math.floor(damage)
	local presymbol = 0
	local pidx = ParticleManager:CreateParticle("particles/msg_fx/msg_crit.vpcf", PATTACH_CUSTOMORIGIN_FOLLOW, target)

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

function M.jn_G6_11b(keys)
	local ab = keys.ability
	local target = keys.target
	if keys.Mode == 1 then
		local AandD = GetAandDSystem(target)
		if AandD then
			AandD:AddAttacktypeResistance("magic",ab:GetSpecialValueFor("resistance")*0.01,ab:GetAbilityName())
		end
	end
	if keys.Mode == 2 then
		local AandD = GetAandDSystem(target)
		if AandD then
			AandD:RemoveAttacktypeResistance("magic",ab:GetAbilityName())
		end
	end
end

function M.jn_G7_00(keys)
	local caster = keys.attacker
	local ab = keys.ability
	local target = keys.target
	if UnitFilter(target,DOTA_UNIT_TARGET_TEAM_ENEMY,DOTA_UNIT_TARGET_HERO+DOTA_UNIT_TARGET_BASIC,DOTA_UNIT_TARGET_FLAG_NOT_CREEP_HERO,caster:GetTeamNumber()) == UF_SUCCESS then
		EmitSoundOn("Hero_Antimage.ManaBreak", target)
		local particleId = ParticleManager:CreateParticle("particles/generic_gameplay/generic_manaburn.vpcf",PATTACH_ABSORIGIN_FOLLOW,target)
		ParticleManager:ReleaseParticleIndex(particleId)
		target:Script_ReduceMana(ab:GetSpecialValueFor("manaburn"), ab)
		DamageManager:CustonDamage(caster,target,UnitManager:GetAttackTypeFromName(caster:GetUnitName()),(target:GetMaxMana()-target:GetMana())*ab:GetSpecialValueFor("coefficient"),true)
	end
end

function M.jn_G7_11b(keys)
	local caster = keys.attacker
	local ab = keys.ability
	local unit = keys.unit
	local targets = FindUnitsInRadius(
		caster:GetTeamNumber(), unit:GetAbsOrigin(), nil, ab:GetSpecialValueFor("radius"),
		DOTA_UNIT_TARGET_TEAM_ENEMY, DOTA_UNIT_TARGET_HERO + DOTA_UNIT_TARGET_BASIC,
		DOTA_UNIT_TARGET_FLAG_NOT_ATTACK_IMMUNE + DOTA_UNIT_TARGET_FLAG_NOT_CREEP_HERO,
		FIND_ANY_ORDER, false)
	for n,target in pairs(targets) do
		target:Script_ReduceMana(ab:GetSpecialValueFor("manaburn"), ab)
		DamageManager:CustonDamage(caster,target,UnitManager:GetAttackTypeFromName(caster:GetUnitName()),(unit:GetMaxMana()-unit:GetMana())*ab:GetSpecialValueFor("coefficient"),true)
	end
	local particleId = ParticleManager:CreateParticle("particles/units/heroes/hero_antimage/antimage_manavoid.vpcf",PATTACH_ABSORIGIN_FOLLOW,unit)
	ParticleManager:SetParticleControl(particleId,1,Vector(ab:GetSpecialValueFor("radius"),0,0))
	ParticleManager:ReleaseParticleIndex(particleId)
end

function M.jn_G8_10b(keys)
	local caster = keys.attacker
	if caster:IsIllusion() then return end
	local ab = keys.ability
	local illusion = CreateIllusionByUnit(caster,ab,caster:GetAbsOrigin()+RandomVector(50),-100,ab:GetSpecialValueFor("illusion_damage")-100,ab:GetSpecialValueFor("illusion_duration"))
	if not illusion then return end
	ab:ApplyDataDrivenModifier(caster,illusion,"modifier_jn_G8_10b_illusion",{})
	local particleId = ParticleManager:CreateParticle("particles/units/heroes/hero_phantom_lancer/phantom_lancer_spawn.vpcf",PATTACH_ABSORIGIN_FOLLOW,illusion)
	ParticleManager:SetParticleControlEnt(particleId,1,illusion,PATTACH_ABSORIGIN_FOLLOW,nil,illusion:GetAbsOrigin(),true)
	ParticleManager:ReleaseParticleIndex(particleId)
end

function M.jn_G8_11a(keys)
	local caster = keys.attacker
	local ab = keys.ability
	local target = keys.target
	if HasLabel(target,"SummonUnit") or target:IsIllusion() then
		ab:ApplyDataDrivenModifier(caster,caster,"modifier_jn_G8_11a_crit",{})
	else
		caster:RemoveModifierByName("modifier_jn_G8_11a_crit")
	end
end

function M.particle_G3(keys)
	local caster = keys.target
	local color = Vector(keys.Red,keys.Green,keys.Blue)
	local particleId = ParticleManager:CreateParticle("particles/econ/items/terrorblade/terrorblade_horns_arcana/terrorblade_ambient_eyes_arcana_horns.vpcf", PATTACH_CUSTOMORIGIN, caster)
	ParticleManager:SetParticleControlEnt(particleId, 0, caster, PATTACH_POINT_FOLLOW, "attach_eye_l", caster:GetOrigin(), true)
	ParticleManager:SetParticleControlEnt(particleId, 1, caster, PATTACH_POINT_FOLLOW, "attach_eye_r", caster:GetOrigin(), true)
	ParticleManager:SetParticleControlEnt(particleId, 2, caster, PATTACH_POINT_FOLLOW, "attach_mouth", caster:GetOrigin(), true)
	ParticleManager:SetParticleControl(particleId, 15, color)
	ParticleManager:SetParticleControl(particleId, 16, Vector(1,0,0))
	particleId = ParticleManager:CreateParticle("particles/units/heroes/hero_terrorblade/terrorblade_metamorphosis.vpcf", PATTACH_CUSTOMORIGIN, caster)
	ParticleManager:SetParticleControlEnt(particleId, 0, caster, PATTACH_ABSORIGIN_FOLLOW, nil, caster:GetOrigin(), true)
	ParticleManager:SetParticleControlEnt(particleId, 1, caster, PATTACH_POINT_FOLLOW, "attach_hitloc", caster:GetOrigin(), true)
	ParticleManager:SetParticleControlEnt(particleId, 2, caster, PATTACH_POINT_FOLLOW, "attach_hitloc", caster:GetOrigin(), true)
	ParticleManager:SetParticleControlEnt(particleId, 3, caster, PATTACH_POINT_FOLLOW, "attach_wing_l1", caster:GetOrigin(), true)
	ParticleManager:SetParticleControlEnt(particleId, 4, caster, PATTACH_POINT_FOLLOW, "attach_wing_l2", caster:GetOrigin(), true)
	ParticleManager:SetParticleControlEnt(particleId, 5, caster, PATTACH_POINT_FOLLOW, "attach_wing_l3", caster:GetOrigin(), true)
	ParticleManager:SetParticleControlEnt(particleId, 6, caster, PATTACH_POINT_FOLLOW, "attach_wing_r1", caster:GetOrigin(), true)
	ParticleManager:SetParticleControlEnt(particleId, 7, caster, PATTACH_POINT_FOLLOW, "attach_wing_r2", caster:GetOrigin(), true)
	ParticleManager:SetParticleControlEnt(particleId, 8, caster, PATTACH_POINT_FOLLOW, "attach_wing_r3", caster:GetOrigin(), true)
	ParticleManager:SetParticleControl(particleId, 15, color)
	ParticleManager:SetParticleControl(particleId, 16, Vector(1,0,0))
	ParticleManager:SetParticleControl(particleId, 1, Vector(1,0,0))
end

return M
