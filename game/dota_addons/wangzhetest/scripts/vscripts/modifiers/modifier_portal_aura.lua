-- Filtered Lua aura replacement for portal's modifier_jidiguanghuang.
-- Rejects static npc_dummy_* entities and build_base Troop Effigies while preserving +3 armor / +3 attack damage on combat creeps.

modifier_portal_aura = class({})

function modifier_portal_aura:IsHidden()
	return true
end

function modifier_portal_aura:IsPurgable()
	return false
end

function modifier_portal_aura:IsDebuff()
	return false
end

function modifier_portal_aura:RemoveOnDeath()
	return false
end

function modifier_portal_aura:IsAura()
	return true
end

function modifier_portal_aura:IsAuraActiveOnDeath()
	return false
end

function modifier_portal_aura:GetModifierAura()
	return "modifier_jidiguanghuang_buff"
end

function modifier_portal_aura:GetAuraRadius()
	return 1000
end

function modifier_portal_aura:GetAuraSearchTeam()
	return DOTA_UNIT_TARGET_TEAM_FRIENDLY
end

function modifier_portal_aura:GetAuraSearchType()
	return DOTA_UNIT_TARGET_CREEP
end

function modifier_portal_aura:GetAuraSearchFlags()
	return DOTA_UNIT_TARGET_FLAG_NONE
end

function modifier_portal_aura:GetAuraEntityReject(hEntity)
	if not hEntity or hEntity:IsNull() then
		return true
	end
	local reject = hEntity._rejectPortalAura
	if reject ~= nil then
		return reject
	end
	local name = hEntity:GetUnitName()
	reject = (name ~= nil and string.sub(name, 1, 10) == "npc_dummy_")
		or (hEntity.HasAbility ~= nil and hEntity:HasAbility("build_base"))
	hEntity._rejectPortalAura = reject
	return reject
end

modifier_jidiguanghuang_buff = class({})

function modifier_jidiguanghuang_buff:IsHidden()
	return false
end

function modifier_jidiguanghuang_buff:IsPurgable()
	return false
end

function modifier_jidiguanghuang_buff:IsDebuff()
	return false
end

function modifier_jidiguanghuang_buff:RemoveOnDeath()
	return true
end

function modifier_jidiguanghuang_buff:GetTexture()
	return "skywrath_mage_ancient_seal"
end

function modifier_jidiguanghuang_buff:DeclareFunctions()
	return {
		MODIFIER_PROPERTY_PHYSICAL_ARMOR_BONUS,
		MODIFIER_PROPERTY_PREATTACK_BONUS_DAMAGE,
	}
end

function modifier_jidiguanghuang_buff:GetModifierPhysicalArmorBonus()
	return 3
end

function modifier_jidiguanghuang_buff:GetModifierPreAttack_BonusDamage()
	return 3
end
