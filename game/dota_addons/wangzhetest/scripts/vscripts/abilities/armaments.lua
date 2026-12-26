local M = {}

function M.FilterTarget(keys)
	local caster
	if keys.Caster == "CASTER" then
		caster = keys.caster
	elseif keys.Caster == "TARGET" then
		caster = keys.target
	elseif keys.Caster == "UNIT" then
		caster = keys.unit
	elseif keys.Caster == "ATTACKER" then
		caster = keys.attacker
	else
		caster = keys.caster
	end
	local target
	if keys.TargetUnit == "CASTER" then
		target = keys.caster
	elseif keys.TargetUnit == "TARGET" then
		target = keys.target
	elseif keys.TargetUnit == "UNIT" then
		target = keys.unit
	elseif keys.TargetUnit == "ATTACKER" then
		target = keys.attacker
	else
		target = keys.caster
	end
	if target then
		local ab = keys.ability
		if target:HasAbility("build_base") or target:HasAbility("kexuanmajia") then
			if caster then
				caster:Interrupt()
				BTFGeneral:ShowError(caster:GetPlayerOwnerID(),"#CantTarget","General.NoGold")
			end
		end
	end
end

local function applyOwnerAura(keys, aura, buff, rangedOnly)
	local caster = keys.caster
	local target = keys.target
	if keys.Mode == 0 then
		local flags = DOTA_UNIT_TARGET_FLAG_NOT_ATTACK_IMMUNE
		if rangedOnly then flags = flags + DOTA_UNIT_TARGET_FLAG_RANGED_ONLY end
		local targets = FindUnitsInRadius(
			caster:GetTeamNumber(), caster:GetOrigin(), nil, 99999, DOTA_UNIT_TARGET_TEAM_FRIENDLY,
			DOTA_UNIT_TARGET_HERO + DOTA_UNIT_TARGET_BASIC, flags, 0, true)
		for _, unit in pairs(targets) do
			if unit:GetPlayerOwnerID() == caster:GetPlayerOwnerID() and unit:HasModifier(aura) then
				unit:RemoveModifierByName(aura)
			end
		end
	elseif keys.Mode == 1 then
		local owner = target:GetPlayerOwnerID()
		if owner and caster:GetPlayerOwnerID() == owner then
			keys.ability:ApplyDataDrivenModifier(caster, target, buff, nil)
		end
	elseif keys.Mode == 2 and target:HasModifier(buff) then
		target:RemoveModifierByName(buff)
	end
end

function M.item_armament_4(keys)
	applyOwnerAura(keys, "modifier_armament_4_aura", "modifier_armament_4_buff")
end

function M.item_armament_5(keys)
	local caster = keys.caster
	local ab = keys.ability
	local target = keys.target
	if keys.Mode == 1 then
		target:SetModelScale(target:GetModelScale()+0.25)
		local healthpercent = target:GetHealthPercent()*0.01
		local health = ab:GetSpecialValueFor("health")
		target:SetBaseMaxHealth(target:GetBaseMaxHealth()+ab:GetSpecialValueFor("health"))
		target:SetMaxHealth(target:GetMaxHealth()+ab:GetSpecialValueFor("health"))
		target:SetHealth(target:GetMaxHealth()*healthpercent)
		target:SetContextNum("item_armament_5_health", health, 0)
	end
	if keys.Mode == 2 then
		target:SetModelScale(target:GetModelScale()-0.25)
		local healthpercent = target:GetHealthPercent()*0.01
		local health = target:GetContext("item_armament_5_health")
		target:SetBaseMaxHealth(target:GetBaseMaxHealth()-health)
		target:SetMaxHealth(target:GetMaxHealth()-health)
		target:SetHealth(target:GetMaxHealth()*healthpercent)
	end
end

function M.item_armament_10(keys)
	local target = keys.target
	target:StopSound("Hero_Alchemist.AcidSpray")
end

function M.item_armament_13(keys)
	local caster = keys.caster
	local ab = keys.ability
	local target = keys.target
	if not ab then
		for i=0,5,1 do
			if caster:GetItemInSlot(i):GetName() == "item_armament_13_level2" then
				ab = caster:GetItemInSlot(i)
			end
		end
		if not ab then
			for i=0,5,1 do
				if caster:GetItemInSlot(i):GetName() == "item_armament_13_level3" then
					ab = caster:GetItemInSlot(i)
				end
			end
		end
	end
	if keys.Mode == 1 then
		local targets = FindUnitsInRadius(caster:GetTeamNumber(), target:GetAbsOrigin(), nil, ab:GetSpecialValueFor("radius"), DOTA_UNIT_TARGET_TEAM_ENEMY, DOTA_UNIT_TARGET_BASIC, DOTA_UNIT_TARGET_FLAG_NO_INVIS, 0, true)
		if #targets > 0 then
			local target_other = targets[RandomInt(1,#targets)]
			local particleId = ParticleManager:CreateParticle("particles/units/heroes/hero_razor_reduced_flash/razor_unstable_current_reduced_flash.vpcf", PATTACH_ABSORIGIN, target_other)
			ParticleManager:SetParticleControl(particleId, 0, target:GetAbsOrigin()+Vector(0,0,512))
			ParticleManager:SetParticleControlEnt(particleId, 1, target_other, PATTACH_POINT_FOLLOW, "attach_hitloc", target_other:GetAbsOrigin(), true)
			DamageManager:SpellDamage(caster,target_other,ab:GetSpecialValueFor("damage"))
			target:EmitSound("Hero_razor.lightning")
		end
	end
	if keys.Mode == 2 then
		target:StopSound("Hero_Razor.Storm.Loop")
	end
end

function M.item_armament_16(keys)
	applyOwnerAura(keys, "modifier_armament_16_aura", "modifier_armament_16_buff")
end

function M.item_armament_19(keys)
	applyOwnerAura(keys, "modifier_armament_19_aura", "modifier_armament_19_buff", true)
end

function M.item_armament_20(keys)
	local target = keys.target
	target:StopSound("Hero_Phoenix.SunRay.Loop")
end

function M.item_armament_23(keys)
	applyOwnerAura(keys, "modifier_armament_23_aura", "modifier_armament_23_buff")
end

function M.item_armament_24(keys)
	applyOwnerAura(keys, "modifier_armament_24_aura", "modifier_armament_24_buff")
end

function M.item_armament_25(keys)
	applyOwnerAura(keys, "modifier_armament_25_aura", "modifier_armament_25_buff")
end

function M.item_armament_26(keys)
	applyOwnerAura(keys, "modifier_armament_26_aura", "modifier_armament_26_buff")
end

function M.item_armament_31(keys)
	local target = keys.target
	target:StopSound("Hero_Juggernaut.BladeFuryStart")
end

function M.item_armament_33(keys)
	applyOwnerAura(keys, "modifier_armament_33_aura", "modifier_armament_33_buff")
end

function M.item_armament_34(keys)
	local caster = keys.caster
	local ab = keys.ability
	local target = keys.target
	local bounty = target:GetGoldBounty() + ab:GetSpecialValueFor("extra_gold")
	if target:GetHealth() < ab:GetSpecialValueFor("health_value") then
		target:SetMaximumGoldBounty(bounty)
		target:SetMinimumGoldBounty(bounty)
		local particleId = ParticleManager:CreateParticle("particles/items2_fx/hand_of_midas.vpcf", PATTACH_CUSTOMORIGIN_FOLLOW, target)
		ParticleManager:SetParticleControlEnt(particleId, 1, caster, PATTACH_POINT_FOLLOW, "attach_hitloc",caster:GetOrigin(), true)
		target:EmitSound("DOTA_Item.Hand_Of_Midas")
		target:Kill(ab,caster)
	end
end

function M.item_armament_35(keys)
	local caster = keys.caster
	local ab = keys.ability
	local target = keys.target
	local mana = ab:GetSpecialValueFor("mana")

	for i=0, target:GetAbilityCount() - 1, 1 do
		local current_ability = target:GetAbilityByIndex(i)
		if current_ability then
			current_ability:EndCooldown()
		end
	end
    target:SetMana(60)
end

function M.item_armament_37(keys)
	local caster = keys.caster
	local ab = keys.ability
	local target = keys.target
	target:SetMana(0)
	target:Purge(true, false, false, false, false)
	if HasLabel(target,"SummonUnit") then
		target:Kill(ab,caster)
	end
end

function M.item_armament_39(keys)
	local caster = keys.caster
	local target = keys.target
		if (caster:HasItemInInventory("item_armament_39")) then
			for item_index = 0,5,1 do
				local item = caster:GetItemInSlot(item_index)
				if item then
					if item:GetName() == "item_armament_39" then
						caster:RemoveItem(item)
						local item = CreateItem("item_armament_40", nil, nil)
						caster:AddItem(item)
						--target:AddEffect(EF_NODRAW)
						--target:SetAbsOrigin(target:GetAbsOrigin()+Vector(0, 0,1000))
						pudgesfood=target
						break
					end
				end
			end
		end

end

function M.item_armament_40(keys)
	local caster = keys.caster
	local point = keys.target_points[1]
	if (caster:HasItemInInventory("item_armament_40")) then
		for item_index = 0,5,1 do
			local item = caster:GetItemInSlot(item_index)
			if item then
				if item:GetName() == "item_armament_40" then
					--pudgesfood:RemoveEffect(EF_NODRAW)
					pudgesfood:SetAbsOrigin(point)
					i_teamnumber=pudgesfood:GetTeam()
					if i_teamnumber == DOTA_TEAM_GOODGUYS then
						v_order = Vector( 8500, 0, 0 )+point
					end
					if i_teamnumber == DOTA_TEAM_BADGUYS then
						v_order = Vector( -8500, 0, 0 )+point
					end
					v_order.x = math.min(v_order.x,6400)
					v_order.x = math.max(v_order.x,-6400)

					local newOrder = {                                        --发送攻击指令
						UnitIndex = pudgesfood:entindex(),
						OrderType = DOTA_UNIT_ORDER_ATTACK_MOVE,
						TargetIndex = nil, --Optional.  Only used when targeting units
						AbilityIndex = 0, --Optional.  Only used when casting abilities
						Position = v_order, --Optional.  Only used when targeting the ground
						Queue = 0 --Optional.  Used for queueing up abilities
					}

					ExecuteOrderFromTable(newOrder)

					caster:RemoveItem(item)
					local item = CreateItem("item_armament_39", nil, nil)
					caster:AddItem(item)

					break
				end
			end
		end
	end
end

return M
