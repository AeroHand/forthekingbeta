local common = require("abilities/common")
local createSummon = require("systems/create_summon")
local scheduleGameTime = require("core/schedule_game_time")
local resistance = require("abilities/resistance")
local fx = require("abilities/passive_particles")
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
	scheduleGameTime(egg, "jn_G2_11", 5, function()
		if not egg:IsAlive() then return nil end
		if IsValidEntity(hero) then
			local owner = IsValidEntity(caster) and caster or hero
			local eggOrigin = egg:GetOrigin()
			createSummon(owner, "npc_unit_G2_1a_MC", eggOrigin, hero)
			if RandomInt(0, 100) <= chance then
				createSummon(owner, "npc_unit_G2_1a_MC", eggOrigin, hero)
			end
		end
		egg:RemoveSelf()
	end)
end

function M.jn_G3_11(keys)
	local caster = keys.attacker
	local ab = keys.ability
	if not IsValidEntity(caster) or not IsValidEntity(ab) then return end
	local target = keys.unit
	local duration = keys.Duration
	if not IsValidEntity(target) or HasLabel(target, "SummonUnit") then return end
	local spawnunit = createSummon(caster, target:GetUnitName(), target:GetOrigin())
	if not spawnunit then return end
	ab:ApplyDataDrivenModifier(caster, spawnunit, "modifier_jn_G3_11_buff", nil)
	if OwnerArmaments and OwnerArmaments.RemoveFromUnit then
		OwnerArmaments:RemoveFromUnit(spawnunit)
	end
	scheduleGameTime(spawnunit, "jn_G3_11", duration, function()
		spawnunit:RemoveSelf()
	end)
end

function M.jn_G4_00(keys)
	local caster = keys.caster
	local ab = keys.ability
	if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(-1) then
		caster:CastAbilityNoTarget(ab, caster:GetPlayerOwnerID())
	end
end

function M.jn_G4_11(keys)
	local caster = keys.attacker
	local ab = keys.ability
	if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(-1) then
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

M.jn_G5_00 = common.castOnce

function M.jn_G5_10b(keys)
	local caster = keys.caster
	local ab = keys.ability
	if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(-1) then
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
	ParticleManager:ReleaseParticleIndex(pidx)
end

function M.jn_G6_11b(keys)
	resistance(keys.target, keys, "magic", "jn_G6_11b")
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
		DamageManager:CustomDamage(caster,target,UnitManager:GetAttackTypeFromName(caster:GetUnitName()),(target:GetMaxMana()-target:GetMana())*ab:GetSpecialValueFor("coefficient"),true)
	end
end

function M.jn_G7_11b(keys)
	local caster = keys.attacker
	local ab = keys.ability
	local unit = keys.unit
	local radius = ab:GetSpecialValueFor("radius")
	local targets = FindUnitsInRadius(
		caster:GetTeamNumber(), unit:GetAbsOrigin(), nil, radius,
		DOTA_UNIT_TARGET_TEAM_ENEMY, DOTA_UNIT_TARGET_HERO + DOTA_UNIT_TARGET_BASIC,
		DOTA_UNIT_TARGET_FLAG_NOT_ATTACK_IMMUNE + DOTA_UNIT_TARGET_FLAG_NOT_CREEP_HERO,
		FIND_ANY_ORDER, false)
	if #targets > 0 then
		local manaburn = ab:GetSpecialValueFor("manaburn")
		local attackType = UnitManager:GetAttackTypeFromName(caster:GetUnitName())
		local dmg = (unit:GetMaxMana() - unit:GetMana()) * ab:GetSpecialValueFor("coefficient")
		for _, target in pairs(targets) do
			target:Script_ReduceMana(manaburn, ab)
			DamageManager:CustomDamage(caster, target, attackType, dmg, true)
		end
	end
	local particleId = ParticleManager:CreateParticle("particles/units/heroes/hero_antimage/antimage_manavoid.vpcf",PATTACH_ABSORIGIN_FOLLOW,unit)
	ParticleManager:SetParticleControl(particleId,1,Vector(radius,0,0))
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

local facePoints = {"attach_eye_l", "attach_eye_r", "attach_mouth"}
local wingPoints = {
	"attach_hitloc", "attach_hitloc", "attach_wing_l1", "attach_wing_l2", "attach_wing_l3",
	"attach_wing_r1", "attach_wing_r2", "attach_wing_r3"
}

local function tintParticle(id, color)
	ParticleManager:SetParticleControl(id, 15, color)
	ParticleManager:SetParticleControl(id, 16, Vector(1,0,0))
end

function M.particle_G3(keys)
	local caster = keys.target
	local owner = fx.owner(caster, keys.ability)
	if not owner or owner.wzFaceFX or owner.wzWingFX then return end
	local color = Vector(keys.Red, keys.Green, keys.Blue)
	owner.wzFaceFX = fx.modelParticle(caster, owner,
		"particles/econ/items/terrorblade/terrorblade_horns_arcana/terrorblade_ambient_eyes_arcana_horns.vpcf",
		facePoints, 0)
	if owner.wzFaceFX then tintParticle(owner.wzFaceFX, color) end
	owner.wzWingFX = fx.modelParticle(caster, owner,
		"particles/units/heroes/hero_terrorblade/terrorblade_metamorphosis.vpcf", wingPoints, 1)
	if owner.wzWingFX then
		ParticleManager:SetParticleControlEnt(owner.wzWingFX, 0, caster, PATTACH_ABSORIGIN_FOLLOW, nil, caster:GetOrigin(), true)
		tintParticle(owner.wzWingFX, color)
		ParticleManager:SetParticleControl(owner.wzWingFX, 1, Vector(1,0,0))
	end
end

return M
