-- O(N) Lua replacement for jn_Q3_00's MODIFIER_ATTRIBUTE_MULTIPLE aura explosion.
-- Self-contained for LinkLuaModifier's isolated VM; registry persists across script_reload.

local SOURCE_NAME_1 = "npc_unit_Q3_10_BZ"
local SOURCE_NAME_2 = "npc_unit_Q3_20_BZ"
_Q3_SOURCES_BY_TEAM = _Q3_SOURCES_BY_TEAM or {}
local SOURCES_BY_TEAM = _Q3_SOURCES_BY_TEAM

local function readSpecial(ability, key, fallback)
	if ability and not ability:IsNull() and ability.GetSpecialValueFor then
		local value = ability:GetSpecialValueFor(key)
		if value ~= nil and value > 0 then
			return value
		end
	end
	return fallback
end

local function readOrigin(mod, now)
	if now == nil or mod._posTime ~= now then
		local origin = mod._parent:GetAbsOrigin()
		mod._px = origin.x
		mod._py = origin.y
		mod._posTime = now
	end
	return mod._px, mod._py
end

modifier_jn_Q3_00_buff = class({})

function modifier_jn_Q3_00_buff._ResetRegistry()
	_Q3_SOURCES_BY_TEAM = {}
	SOURCES_BY_TEAM = _Q3_SOURCES_BY_TEAM
end

function modifier_jn_Q3_00_buff:IsHidden()
	return self:GetStackCount() <= 0
end

function modifier_jn_Q3_00_buff:IsPurgable()
	return false
end

function modifier_jn_Q3_00_buff:IsDebuff()
	return false
end

function modifier_jn_Q3_00_buff:RemoveOnDeath()
	return true
end

function modifier_jn_Q3_00_buff:GetTexture()
	return "custom/jn_Q3_00"
end

function modifier_jn_Q3_00_buff:DeclareFunctions()
	return {
		MODIFIER_PROPERTY_ATTACKSPEED_BONUS_CONSTANT,
	}
end

function modifier_jn_Q3_00_buff:GetModifierAttackSpeedBonus_Constant()
	return self:GetStackCount()
end

function modifier_jn_Q3_00_buff:_LoadValues()
	local ab = self:GetAbility()
	self._as1 = readSpecial(ab, "attackspeed1", 5)
	self._as2 = readSpecial(ab, "attackspeed2", 10)
	self._maxAs = readSpecial(ab, "maxattackspeed", 50)
	local radius = readSpecial(ab, "radius", 1000)
	self._radiusSq = radius * radius
end

function modifier_jn_Q3_00_buff:_RegisterSource()
	if not self._sourceKind or not self._team then
		return
	end
	local bucket = SOURCES_BY_TEAM[self._team]
	if not bucket then
		bucket = {}
		SOURCES_BY_TEAM[self._team] = bucket
	end
	bucket[self] = true
end

function modifier_jn_Q3_00_buff:_UpdateStacks()
	local parent = self._parent
	if not IsValidEntity(parent) or not parent:IsAlive() then
		return
	end
	if self._sourceKind and self._team then
		self:_RegisterSource()
	end
	local sources = SOURCES_BY_TEAM[self._team]
	local bonus = 0
	if sources then
		local now = (GameRules and GameRules.GetGameTime) and GameRules:GetGameTime() or nil
		local px, py = readOrigin(self, now)
		local radiusSq, as1, as2, maxAs = self._radiusSq, self._as1, self._as2, self._maxAs
		for srcMod in pairs(sources) do
			local src = srcMod._parent
			if not IsValidEntity(src) or not src:IsAlive() then
				sources[srcMod] = nil
			else
				local sx, sy = readOrigin(srcMod, now)
				local dx, dy = sx - px, sy - py
				if dx * dx + dy * dy <= radiusSq then
					bonus = bonus + (srcMod._sourceKind == 1 and as1 or as2)
					if bonus >= maxAs then
						bonus = maxAs
						break
					end
				end
			end
		end
	end
	if bonus ~= self._lastStacks then
		self._lastStacks = bonus
		self:SetStackCount(bonus)
	end
end

function modifier_jn_Q3_00_buff:OnCreated()
	if not IsServer() then
		return
	end
	local parent = self:GetParent()
	if not IsValidEntity(parent) then
		return
	end
	if parent.HasAbility and parent:HasAbility("build_base") then
		return
	end
	self:_LoadValues()
	self._parent = parent
	self._team = parent:GetTeamNumber()
	self._posTime = -1
	self._lastStacks = 0
	self._sourceKind = nil
	local name = parent:GetUnitName()
	if name == SOURCE_NAME_1 then
		self._sourceKind = 1
	elseif name == SOURCE_NAME_2 then
		self._sourceKind = 2
	end
	self:_RegisterSource()
	self:_UpdateStacks()
	self:StartIntervalThink(0.5)
end

function modifier_jn_Q3_00_buff:OnRefresh()
	if not IsServer() then
		return
	end
	if not IsValidEntity(self._parent) then
		return
	end
	self:_LoadValues()
	self:_UpdateStacks()
end

function modifier_jn_Q3_00_buff:OnIntervalThink()
	self:_UpdateStacks()
end

function modifier_jn_Q3_00_buff:OnDestroy()
	if not IsServer() then
		return
	end
	if self._sourceKind and self._team then
		local bucket = SOURCES_BY_TEAM[self._team]
		if bucket then
			bucket[self] = nil
		end
	end
end
