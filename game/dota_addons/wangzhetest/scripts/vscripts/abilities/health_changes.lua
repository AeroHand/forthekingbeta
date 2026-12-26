-- 生命值阈值由 DataDriven 的 HealthChangeEvent 指定。
return function()
	return {
		jn_Q1_20_passive = function(keys)
			local caster = keys.caster
			local ab = keys.ability
			local count = math.floor((100-caster:GetHealthPercent())/10)
			if count > 0 then
				if not caster:HasModifier("modifier_jn_Q1_20_passive") then
					ab:ApplyDataDrivenModifier(caster, caster, "modifier_jn_Q1_20_passive",nil)
				end
				caster:SetModifierStackCount("modifier_jn_Q1_20_passive",caster,count)
			else
				caster:RemoveModifierByName("modifier_jn_Q1_20_passive")
			end
		end,
		jn_Q1_21b = function(keys)
			local caster = keys.caster
			local ab = keys.ability
			if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(ab:GetLevel()) then
				caster:CastAbilityImmediately(ab, caster:GetPlayerOwnerID())
				ab:StartCooldown(99999)
			end
		end,
		jn_Q4_10_1 = function(keys)
			local caster = keys.caster
			local ab = keys.ability
			if caster:HasModifier("modifier_jn_Q4_10_buff2") then
				caster:RemoveModifierByName("modifier_jn_Q4_10_buff2")
			end
			if not caster:HasModifier("modifier_jn_Q4_10_buff1") then
				ab:ApplyDataDrivenModifier(caster, caster, "modifier_jn_Q4_10_buff1",nil)
			end
		end,
		jn_Q4_10_2 = function(keys)
			local caster = keys.caster
			local ab = keys.ability
			if caster:HasModifier("modifier_jn_Q4_10_buff1") then
				caster:RemoveModifierByName("modifier_jn_Q4_10_buff1")
			end
			if not caster:HasModifier("modifier_jn_Q4_10_buff2") then
				ab:ApplyDataDrivenModifier(caster, caster, "modifier_jn_Q4_10_buff2",nil)
			end
		end,
		jn_Q4_20_1 = function(keys)
			local caster = keys.caster
			local ab = keys.ability
			if caster:HasModifier("modifier_jn_Q4_20_buff2") then
				caster:RemoveModifierByName("modifier_jn_Q4_20_buff2")
			end
			if not caster:HasModifier("modifier_jn_Q4_20_buff1") then
				ab:ApplyDataDrivenModifier(caster, caster, "modifier_jn_Q4_20_buff1",nil)
			end
		end,
		jn_Q4_20_2 = function(keys)
			local caster = keys.caster
			local ab = keys.ability
			if caster:HasModifier("modifier_jn_Q4_20_buff1") then
				caster:RemoveModifierByName("modifier_jn_Q4_20_buff1")
			end
			if not caster:HasModifier("modifier_jn_Q4_20_buff2") then
				ab:ApplyDataDrivenModifier(caster, caster, "modifier_jn_Q4_20_buff2",nil)
			end
		end,
		jn_D2_10b = function(keys)
			local caster = keys.caster
			local ab = keys.ability
			if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(ab:GetLevel()) then
				caster:CastAbilityImmediately(ab, caster:GetPlayerOwnerID())
				ab:StartCooldown(99999)
			end
		end,
		jn_X2_00b = function(keys)
			local caster = keys.caster
			local ab = keys.ability
			if ab:IsCooldownReady() and caster:GetMana() >= ab:GetManaCost(ab:GetLevel()) then
				caster:CastAbilityImmediately(ab, caster:GetPlayerOwnerID())
			end
		end,
		jn_D8_00_1 = function(keys)
			local caster = keys.caster
			local ab = keys.ability
			if not caster:HasModifier("modifier_jn_D8_00_buff") then
				ab:ApplyDataDrivenModifier(caster, caster, "modifier_jn_D8_00_buff",nil)
			end
		end,
		jn_D8_00_2 = function(keys)
			local caster = keys.caster
			local ab = keys.ability
			if caster:HasModifier("modifier_jn_D8_00_buff") then
				caster:RemoveModifierByName("modifier_jn_D8_00_buff")
			end
		end,
		jn_D8_10_1 = function(keys)
			local caster = keys.caster
			local ab = keys.ability
			if not caster:HasModifier("modifier_jn_D8_10_buff") then
				ab:ApplyDataDrivenModifier(caster, caster, "modifier_jn_D8_10_buff",nil)
			end
		end,
		jn_D8_10_2 = function(keys)
			local caster = keys.caster
			local ab = keys.ability
			if caster:HasModifier("modifier_jn_D8_10_buff") then
				caster:RemoveModifierByName("modifier_jn_D8_10_buff")
			end
		end,
		jn_Q8_10_1 = function(keys)
			local caster = keys.caster
			local ab = keys.ability
			if caster:HasModifier("modifier_jn_Q8_10_buff") then
				caster:RemoveModifierByName("modifier_jn_Q8_10_buff")
			end
		end,
		jn_Q8_10_2 = function(keys)
			local caster = keys.caster
			local ab = keys.ability
			if not caster:HasModifier("modifier_jn_Q8_10_buff") then
				ab:ApplyDataDrivenModifier(caster, caster, "modifier_jn_Q8_10_buff",nil)
			end
		end,
		jn_Q8_20_1 = function(keys)
			local caster = keys.caster
			local ab = keys.ability
			if caster:HasModifier("modifier_jn_Q8_20_buff") then
				caster:RemoveModifierByName("modifier_jn_Q8_20_buff")
			end
		end,
		jn_Q8_20_2 = function(keys)
			local caster = keys.caster
			local ab = keys.ability
			if not caster:HasModifier("modifier_jn_Q8_20_buff") then
				ab:ApplyDataDrivenModifier(caster, caster, "modifier_jn_Q8_20_buff",nil)
			end
		end,
	}
end
