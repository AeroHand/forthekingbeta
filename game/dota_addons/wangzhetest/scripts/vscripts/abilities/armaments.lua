local targeting = require("abilities/targeting")
local removeAuraChild = require("abilities/aura_child")
local attackMove = require("systems/attack_move")
local applyHealthBonus = require("systems/health_bonus")
local OwnerArmaments = require("systems/owner_armaments")
local M = {}

function M.FilterTarget(keys)
	local caster = targeting.resolve(keys, keys.Caster, keys.caster)
	local target = targeting.resolve(keys, keys.TargetUnit, keys.caster)
	if IsValidEntity(target) then
		if target:HasAbility("build_base") or target:HasAbility("kexuanmajia") then
			if IsValidEntity(caster) then
				caster:Interrupt()
				HudFeedback:ShowMessage(caster:GetPlayerOwnerID(),"#CantTarget","General.NoGold")
			end
		end
	end
end

-- 装备被动改为由宿主英雄 OnCreated/OnDestroy（Mode 3/4）事件驱动维护；
-- 保留 Mode 1/2 兼容已有测试与热更过渡期残留的旧光环子增益。
local function ownerAura(baseName, buff, onApply)
	local cfg = OwnerArmaments:GetFamilyConfig(baseName)
	return function(keys)
		local mode = keys.Mode
		if mode == 3 then
			OwnerArmaments:Register(keys.caster, keys.ability, cfg)
			return
		elseif mode == 4 then
			OwnerArmaments:Unregister(keys.caster, keys.ability, cfg)
			return
		end
		local caster, target = keys.caster, keys.target
		if not IsValidEntity(target) then return end
		if mode == 1 then
			if not IsValidEntity(caster) or not IsValidEntity(keys.ability) then return end
			local owner = caster:GetPlayerOwnerID()
			if owner and owner >= 0 and target:GetPlayerOwnerID() == owner then
				keys.ability:ApplyDataDrivenModifier(caster, target, buff, nil)
				if onApply then onApply(target) end
			end
		elseif mode == 2 then
			removeAuraChild(keys, buff)
		end
	end
end

M.item_armament_4 = ownerAura("item_armament_4", "modifier_armament_4_buff")
M.item_armament_16 = ownerAura("item_armament_16", "modifier_armament_16_buff")
M.item_armament_19 = ownerAura("item_armament_19", "modifier_armament_19_buff")
M.item_armament_23 = ownerAura("item_armament_23", "modifier_armament_23_buff")
M.item_armament_24 = ownerAura("item_armament_24", "modifier_armament_24_buff", function()
	if CombatSystem and CombatSystem.NoteArmament24 then
		CombatSystem:NoteArmament24()
	end
end)
M.item_armament_25 = ownerAura("item_armament_25", "modifier_armament_25_buff")
M.item_armament_26 = ownerAura("item_armament_26", "modifier_armament_26_buff")
M.item_armament_33 = ownerAura("item_armament_33", "modifier_armament_33_buff")

function M.item_armament_5(keys)
	local target = keys.target
	if not IsValidEntity(target) then return end
	-- 记录实加量。物品出售或合成后，销毁回调不再依赖原物品。
	local key = "item_armament_5_health"
	local previous = tonumber(target:GetContext(key)) or 0
	if keys.Mode == 1 then
		if previous > 0 or not IsValidEntity(keys.ability) or not target:IsAlive() then return end
		local health = keys.ability:GetSpecialValueFor("health")
		if not health or health <= 0 then return end
		target:SetContextNum(key, health, 0)
		target:SetModelScale(target:GetModelScale() + 0.25)
		applyHealthBonus(target, health)
	elseif keys.Mode == 2 and previous > 0 then
		target:SetContextNum(key, 0, 0)
		target:SetModelScale(target:GetModelScale() - 0.25)
		applyHealthBonus(target, -previous)
	end
end

function M.item_armament_10(keys)
	local target = keys.target
	if not IsValidEntity(target) then return end
	target:StopSound("Hero_Alchemist.AcidSpray")
end

function M.item_armament_13(keys)
	local caster, target, ab = keys.caster, keys.target, keys.ability
	if not IsValidEntity(target) then return end
	if keys.Mode == 2 then
		target:StopSound("Hero_Razor.Storm.Loop")
		return
	end
	if keys.Mode ~= 1 or not IsValidEntity(caster) then return end
	-- 雷暴可跨越合成或出售。只在原物品消失时查找升级后的实体。
	if not IsValidEntity(ab) then
		ab = nil
		for slot = 0, 5 do
			local item = caster:GetItemInSlot(slot)
			local name = item and item:GetName()
			if name == "item_armament_13_level2" or name == "item_armament_13_level3" then
				ab = item
				break
			end
		end
	end
	if ab then
		local targetOrigin = target:GetAbsOrigin()
		local targets = FindUnitsInRadius(caster:GetTeamNumber(), targetOrigin, nil, ab:GetSpecialValueFor("radius"), DOTA_UNIT_TARGET_TEAM_ENEMY, DOTA_UNIT_TARGET_BASIC, DOTA_UNIT_TARGET_FLAG_NO_INVIS, 0, true)
		if #targets > 0 then
			local target_other = targets[RandomInt(1,#targets)]
			local particleId = ParticleManager:CreateParticle("particles/units/heroes/hero_razor_reduced_flash/razor_unstable_current_reduced_flash.vpcf", PATTACH_ABSORIGIN, target_other)
			ParticleManager:SetParticleControl(particleId, 0, targetOrigin+Vector(0,0,512))
			ParticleManager:SetParticleControlEnt(particleId, 1, target_other, PATTACH_POINT_FOLLOW, "attach_hitloc", target_other:GetAbsOrigin(), true)
			ParticleManager:ReleaseParticleIndex(particleId)
			DamageManager:SpellDamage(caster,target_other,ab:GetSpecialValueFor("damage"))
			target:EmitSound("Hero_razor.lightning")
		end
	end
end

function M.item_armament_20(keys)
	local target = keys.target
	if not IsValidEntity(target) then return end
	target:StopSound("Hero_Phoenix.SunRay.Loop")
end

function M.item_armament_31(keys)
	local target = keys.target
	if not IsValidEntity(target) then return end
	target:StopSound("Hero_Juggernaut.BladeFuryStart")
end

function M.item_armament_32(keys)
	local caster, target, item = keys.caster, keys.target, keys.ability
	if not IsValidEntity(caster) or not IsValidEntity(target) or not IsValidEntity(item) then return end
	local buff = target:FindModifierByNameAndCaster("modifier_armament_32_buff", caster)
	if not buff or buff:GetAbility() ~= item or buff.wzArmament32FX then return end

	-- 保留原特效的 follow_origin。只有模型提供普攻挂点时才让火焰跟随武器。
	local id = ParticleManager:CreateParticle("particles/units/heroes/hero_chaos_knight/chaos_knight_reality_rift_buff.vpcf", PATTACH_ABSORIGIN_FOLLOW, target)
	buff.wzArmament32FX = id
	buff:AddParticle(id, false, false, -1, false, false)
	if target:ScriptLookupAttachment("attach_attack1") > 0 then
		ParticleManager:SetParticleControlEnt(id, 0, target, PATTACH_POINT_FOLLOW, "attach_attack1", target:GetOrigin(), true)
	end
end

function M.item_armament_34(keys)
	local caster, ab, target = keys.caster, keys.ability, keys.target
	if not IsValidEntity(caster) or not IsValidEntity(ab) or not IsValidEntity(target) then return end
	local bounty = target:GetGoldBounty() + ab:GetSpecialValueFor("extra_gold")
	if target:GetHealth() < ab:GetSpecialValueFor("health_value") then
		target:SetMaximumGoldBounty(bounty)
		target:SetMinimumGoldBounty(bounty)
		local particleId = ParticleManager:CreateParticle("particles/items2_fx/hand_of_midas.vpcf", PATTACH_CUSTOMORIGIN_FOLLOW, target)
		ParticleManager:SetParticleControlEnt(particleId, 1, caster, PATTACH_POINT_FOLLOW, "attach_hitloc",caster:GetOrigin(), true)
		ParticleManager:ReleaseParticleIndex(particleId)
		target:EmitSound("DOTA_Item.Hand_Of_Midas")
		target:Kill(ab,caster)
	end
end

function M.item_armament_35(keys)
	local ab, target = keys.ability, keys.target
	if not IsValidEntity(ab) or not IsValidEntity(target) then return end
	local mana = ab:GetSpecialValueFor("mana")

	for i=0, target:GetAbilityCount() - 1, 1 do
		local current_ability = target:GetAbilityByIndex(i)
		if current_ability then
			current_ability._usedUntil = nil
			current_ability:EndCooldown()
		end
	end
	target:SetMana(mana)
end

function M.item_armament_37(keys)
	local caster, ab, target = keys.caster, keys.ability, keys.target
	if not IsValidEntity(caster) or not IsValidEntity(ab) or not IsValidEntity(target) then return end
	target:SetMana(0)
	target:Purge(true, false, false, false, false)
	if HasLabel(target,"SummonUnit") then
		target:Kill(ab,caster)
	end
end

local function canTeleport(caster, unit)
	if not IsValidEntity(caster) or not IsValidEntity(unit) or not unit:IsAlive() then return false end
	local team = caster:GetTeamNumber()
	return (team == DOTA_TEAM_GOODGUYS or team == DOTA_TEAM_BADGUYS)
		and unit:GetTeamNumber() == team and not unit:HasAbility("build_base") and not unit:HasAbility("kexuanmajia")
end

local function addToSlot(caster, item, slot)
	if not caster:AddItem(item) then return false end
	local newSlot = item:GetItemSlot()
	if newSlot ~= slot then caster:SwapItems(slot, newSlot) end
	return true
end

-- 只切换实际施法的那件权杖。先建新物品，再取出旧物品，保留购买时间与快捷键槽。
local function changeStaff(caster, item, expected, name)
	if not IsValidEntity(caster) or not IsValidEntity(item) or item:GetName() ~= expected then return end
	local slot = item:GetItemSlot()
	if slot < 0 or slot > 5 or caster:GetItemInSlot(slot) ~= item then return end
	-- 旧结算回调须核对原实体。未进入第二阶段时归还刚启动的冷却。
	if item._salePending == true then
		if expected == "item_armament_39" then item:EndCooldown() end
		return
	end
	local nextItem = CreateItem(name, caster, item:GetPurchaser() or caster)
	if not IsValidEntity(nextItem) then return end
	nextItem:SetPurchaseTime(item:GetPurchaseTime())
	caster:TakeItem(item)
	if caster:GetItemInSlot(slot) == item then
		UTIL_Remove(nextItem)
		return
	end
	if not addToSlot(caster, nextItem, slot) then
		addToSlot(caster, item, slot)
		UTIL_Remove(nextItem)
		return
	end
	-- 切换阶段会换实体。尚待原生商店确认的出售必须跟随同一件权杖。
	local sale = item._salePending
	if sale then
		sale.item = nextItem
		nextItem._salePending = sale
		item._salePending = nil
	end
	UTIL_Remove(item)
	return nextItem
end

function M.item_armament_39(keys)
	local caster, item, target = keys.caster, keys.ability, keys.target
	if not canTeleport(caster, target) or not IsValidEntity(item) then return end
	local readyAt = GameRules:GetGameTime() + item:GetCooldownTimeRemaining()
	local staff = changeStaff(caster, item, "item_armament_39", "item_armament_40")
	if staff then
		staff._transportTarget = target
		staff._transportReadyAt = readyAt
	end
end

function M.item_armament_40(keys)
	local caster, item = keys.caster, keys.ability
	if not IsValidEntity(item) then return end
	local unit, readyAt = item._transportTarget, item._transportReadyAt
	local staff = changeStaff(caster, item, "item_armament_40", "item_armament_39")
	if not staff then return end
	local now = GameRules:GetGameTime()
	if readyAt and readyAt > now then staff:StartCooldown(readyAt - now) end
	-- 两段之间可能已死亡、被回收或变更阵营。这些情况仍恢复第一阶段。
	local point = keys.target_points and keys.target_points[1]
	if not point or not canTeleport(caster, unit) then return end
	unit:SetAbsOrigin(point)
	local offset = unit:GetTeamNumber() == DOTA_TEAM_GOODGUYS and 8500 or -8500
	ExecuteOrderFromTable(attackMove.alongLane(unit, point, offset, 6400))
end

return M
