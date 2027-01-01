if GlobalUnitAuras == nil then
	GlobalUnitAuras = {}
end

local Q2_BUFF_BY_NAME = {
	npc_unit_Q2_1a_BZ = "modifier_jn_Q2_20b_buff1",
	npc_unit_Q2_00_BZ = "modifier_jn_Q2_20b_buff2",
	npc_unit_Q2_2a_BZ = "modifier_jn_Q2_20b_buff3",
	npc_unit_Q2_10_BZ = "modifier_jn_Q2_20b_buff4",
	npc_unit_Q2_20_BZ = "modifier_jn_Q2_20b_buff5",
}

local R7_BUFF = "modifier_jn_R7_10_buff"

GlobalUnitAuras._q2ByTeam = GlobalUnitAuras._q2ByTeam or {}
GlobalUnitAuras._r7ByOwner = GlobalUnitAuras._r7ByOwner or {}
GlobalUnitAuras._sourceMeta = GlobalUnitAuras._sourceMeta or setmetatable({}, { __mode = "k" })
GlobalUnitAuras._q2Count = GlobalUnitAuras._q2Count or 0
GlobalUnitAuras._r7Count = GlobalUnitAuras._r7Count or 0

-- Intentionally do NOT filter IsAttackImmune(): Q2_20b and R7_10 must still buff
-- jn_G3_11 reflection illusions and temporary attack-immune combat units.
local function isCombatUnit(unit)
	if not IsValidEntity(unit) then
		return false
	end
	if unit.IsAlive and not unit:IsAlive() then
		return false
	end
	if unit.HasAbility and (unit:HasAbility("build_base") or unit:HasAbility("kexuanmajia")) then
		return false
	end
	return true
end

local function isLiveSource(src, ab)
	if not isCombatUnit(src) or not IsValidEntity(ab) then
		return false
	end
	return true
end

local function pickLiveSource(bucket)
	if not bucket then
		return nil, nil
	end
	for src, ab in pairs(bucket) do
		if isLiveSource(src, ab) then
			return src, ab
		end
		bucket[src] = nil
	end
	return nil, nil
end

local function recount(buckets)
	local n = 0
	for _ in pairs(buckets) do
		n = n + 1
	end
	return n
end

local function applyIfMissing(src, ab, unit, buff)
	if unit.HasModifier and unit:HasModifier(buff) then
		return
	end
	ab:ApplyDataDrivenModifier(src, unit, buff, nil)
end

local function rebindFromDeadSource(oldCaster, bucket, nextSrc, nextAb, unit, buff)
	local existing = unit.FindModifierByName and unit:FindModifierByName(buff)
	if existing then
		local existingCaster = existing.GetCaster and existing:GetCaster()
		if existingCaster and existingCaster ~= oldCaster and isLiveSource(existingCaster, bucket and bucket[existingCaster]) then
			return
		end
		if unit.RemoveModifierByName then
			unit:RemoveModifierByName(buff)
		end
	end
	nextAb:ApplyDataDrivenModifier(nextSrc, unit, buff, nil)
end

local function removeBuff(unit, buff)
	if unit.HasModifier then
		if not unit:HasModifier(buff) then
			return
		end
	end
	if unit.RemoveModifierByName then
		unit:RemoveModifierByName(buff)
	end
end

function GlobalUnitAuras:Reset()
	self._q2ByTeam = {}
	self._r7ByOwner = {}
	self._sourceMeta = setmetatable({}, { __mode = "k" })
	self._q2Count = 0
	self._r7Count = 0
end

function GlobalUnitAuras:GetQ2Buff(unitName)
	return unitName and Q2_BUFF_BY_NAME[unitName] or nil
end

function GlobalUnitAuras:RegisterQ2(caster, ability)
	if not isCombatUnit(caster) or not IsValidEntity(ability) then
		return
	end
	local team = caster.GetTeamNumber and caster:GetTeamNumber()
	if type(team) ~= "number" then
		return
	end
	local bucket = self._q2ByTeam[team]
	if not bucket then
		bucket = {}
		self._q2ByTeam[team] = bucket
		self._q2Count = recount(self._q2ByTeam)
	end
	bucket[caster] = ability
	local meta = self._sourceMeta[caster]
	if not meta then
		meta = {}
		self._sourceMeta[caster] = meta
	end
	meta.q2Team = team

	local selfName = caster.GetUnitName and caster:GetUnitName()
	local selfBuff = selfName and Q2_BUFF_BY_NAME[selfName]
	if selfBuff then
		applyIfMissing(caster, ability, caster, selfBuff)
	end
	if AandDSystemTable then
		for _, rec in pairs(AandDSystemTable) do
			local u = rec and rec.Unit
			if u ~= caster and isCombatUnit(u) and u.GetTeamNumber and u:GetTeamNumber() == team then
				local name = u.GetUnitName and u:GetUnitName()
				local buff = name and Q2_BUFF_BY_NAME[name]
				if buff then
					applyIfMissing(caster, ability, u, buff)
				end
			end
		end
	end
end

function GlobalUnitAuras:UnregisterQ2(caster, ability)
	if not caster then
		return
	end
	local meta = self._sourceMeta[caster]
	local team = meta and meta.q2Team
	if type(team) ~= "number" and IsValidEntity(caster) and caster.GetTeamNumber then
		team = caster:GetTeamNumber()
	end
	if type(team) ~= "number" then
		for t, b in pairs(self._q2ByTeam) do
			if b[caster] then
				team = t
				break
			end
		end
	end
	if type(team) ~= "number" then
		return
	end
	local bucket = self._q2ByTeam[team]
	if not bucket then
		if meta and meta.q2Team == team then
			meta.q2Team = nil
		end
		return
	end
	local curAb = bucket[caster]
	if not curAb then
		if meta and meta.q2Team == team then
			meta.q2Team = nil
		end
		return
	end
	if ability ~= nil then
		if curAb ~= ability then
			return
		end
	else
		if isLiveSource(caster, curAb)
			and (not caster.FindAbilityByName or caster:FindAbilityByName("jn_Q2_20b") == curAb) then
			return
		end
	end
	if meta then
		meta.q2Team = nil
	end
	bucket[caster] = nil
	local nextSrc, nextAb = pickLiveSource(bucket)
	if not nextSrc then
		self._q2ByTeam[team] = nil
		self._q2Count = recount(self._q2ByTeam)
		if AandDSystemTable then
			for _, rec in pairs(AandDSystemTable) do
				local u = rec and rec.Unit
				if IsValidEntity(u) and (not u.IsAlive or u:IsAlive()) and u.GetTeamNumber and u:GetTeamNumber() == team then
					local name = u.GetUnitName and u:GetUnitName()
					local buff = name and Q2_BUFF_BY_NAME[name]
					if buff then
						removeBuff(u, buff)
					end
				end
			end
		end
		if IsValidEntity(caster) then
			local name = caster.GetUnitName and caster:GetUnitName()
			local buff = name and Q2_BUFF_BY_NAME[name]
			if buff then
				removeBuff(caster, buff)
			end
		end
		return
	end
	if AandDSystemTable then
		for _, rec in pairs(AandDSystemTable) do
			local u = rec and rec.Unit
			if isCombatUnit(u) and u.GetTeamNumber and u:GetTeamNumber() == team then
				local name = u.GetUnitName and u:GetUnitName()
				local buff = name and Q2_BUFF_BY_NAME[name]
				if buff then
					rebindFromDeadSource(caster, bucket, nextSrc, nextAb, u, buff)
				end
			end
		end
	end
end

function GlobalUnitAuras:RegisterR7(caster, ability)
	if not isCombatUnit(caster) or not IsValidEntity(ability) then
		return
	end
	local owner = caster.GetPlayerOwnerID and caster:GetPlayerOwnerID()
	if type(owner) ~= "number" or owner < 0 then
		return
	end
	local bucket = self._r7ByOwner[owner]
	if not bucket then
		bucket = {}
		self._r7ByOwner[owner] = bucket
		self._r7Count = recount(self._r7ByOwner)
	end
	bucket[caster] = ability
	local meta = self._sourceMeta[caster]
	if not meta then
		meta = {}
		self._sourceMeta[caster] = meta
	end
	meta.r7Owner = owner

	if caster.HasFlyMovementCapability and caster:HasFlyMovementCapability() then
		applyIfMissing(caster, ability, caster, R7_BUFF)
	end
	if AandDSystemTable then
		for _, rec in pairs(AandDSystemTable) do
			local u = rec and rec.Unit
			if u ~= caster and isCombatUnit(u) and u.GetPlayerOwnerID and u:GetPlayerOwnerID() == owner
				and u.HasFlyMovementCapability and u:HasFlyMovementCapability() then
				applyIfMissing(caster, ability, u, R7_BUFF)
			end
		end
	end
end

function GlobalUnitAuras:UnregisterR7(caster, ability)
	if not caster then
		return
	end
	local meta = self._sourceMeta[caster]
	local owner = meta and meta.r7Owner
	if type(owner) ~= "number" and IsValidEntity(caster) and caster.GetPlayerOwnerID then
		owner = caster:GetPlayerOwnerID()
	end
	if type(owner) ~= "number" then
		for pid, b in pairs(self._r7ByOwner) do
			if b[caster] then
				owner = pid
				break
			end
		end
	end
	if type(owner) ~= "number" or owner < 0 then
		return
	end
	local bucket = self._r7ByOwner[owner]
	if not bucket then
		if meta and meta.r7Owner == owner then
			meta.r7Owner = nil
		end
		return
	end
	local curAb = bucket[caster]
	if not curAb then
		if meta and meta.r7Owner == owner then
			meta.r7Owner = nil
		end
		return
	end
	if ability ~= nil then
		if curAb ~= ability then
			return
		end
	else
		if isLiveSource(caster, curAb)
			and (not caster.FindAbilityByName or caster:FindAbilityByName("jn_R7_10") == curAb) then
			return
		end
	end
	if meta then
		meta.r7Owner = nil
	end
	bucket[caster] = nil
	local nextSrc, nextAb = pickLiveSource(bucket)
	if not nextSrc then
		self._r7ByOwner[owner] = nil
		self._r7Count = recount(self._r7ByOwner)
		if AandDSystemTable then
			for _, rec in pairs(AandDSystemTable) do
				local u = rec and rec.Unit
				if IsValidEntity(u) and (not u.IsAlive or u:IsAlive()) and u.GetPlayerOwnerID and u:GetPlayerOwnerID() == owner then
					removeBuff(u, R7_BUFF)
				end
			end
		end
		if IsValidEntity(caster) then
			removeBuff(caster, R7_BUFF)
		end
		return
	end
	if AandDSystemTable then
		for _, rec in pairs(AandDSystemTable) do
			local u = rec and rec.Unit
			if isCombatUnit(u) and u.GetPlayerOwnerID and u:GetPlayerOwnerID() == owner
				and u.HasFlyMovementCapability and u:HasFlyMovementCapability() then
				rebindFromDeadSource(caster, bucket, nextSrc, nextAb, u, R7_BUFF)
			end
		end
	end
end

function GlobalUnitAuras:ApplyToUnit(unit, unitName)
	if self._q2Count == 0 and self._r7Count == 0 then
		return
	end
	if not isCombatUnit(unit) then
		return
	end
	if self._q2Count > 0 then
		local resolvedName = unitName or (unit.GetUnitName and unit:GetUnitName())
		local buff = resolvedName and Q2_BUFF_BY_NAME[resolvedName]
		if buff and unit.GetTeamNumber then
			local team = unit:GetTeamNumber()
			local bucket = type(team) == "number" and self._q2ByTeam[team]
			if bucket then
				local src, ab = pickLiveSource(bucket)
				if src then
					applyIfMissing(src, ab, unit, buff)
				else
					self._q2ByTeam[team] = nil
					self._q2Count = recount(self._q2ByTeam)
				end
			end
		end
	end
	if self._r7Count > 0 and unit.HasFlyMovementCapability and unit:HasFlyMovementCapability() and unit.GetPlayerOwnerID then
		local owner = unit:GetPlayerOwnerID()
		local bucket = (type(owner) == "number" and owner >= 0) and self._r7ByOwner[owner]
		if bucket then
			local src, ab = pickLiveSource(bucket)
			if src then
				applyIfMissing(src, ab, unit, R7_BUFF)
			else
				self._r7ByOwner[owner] = nil
				self._r7Count = recount(self._r7ByOwner)
			end
		end
	end
end

function GlobalUnitAuras:RebuildFromField()
	self:Reset()
	if not AandDSystemTable then
		return
	end
	for _, rec in pairs(AandDSystemTable) do
		local u = rec and rec.Unit
		if IsValidEntity(u) and (not u.IsAlive or u:IsAlive()) then
			if u.HasModifier and u.RemoveModifierByName then
				if u:HasModifier("modifier_jn_Q2_20b_aura") then
					u:RemoveModifierByName("modifier_jn_Q2_20b_aura")
				end
				if u:HasModifier("modifier_jn_R7_10_buff_hiden") then
					u:RemoveModifierByName("modifier_jn_R7_10_buff_hiden")
				end
			end
			if u.FindAbilityByName then
				local q2 = u:FindAbilityByName("jn_Q2_20b")
				if IsValidEntity(q2) and (not q2.GetLevel or q2:GetLevel() >= 1) then
					self:RegisterQ2(u, q2)
				end
				local r7 = u:FindAbilityByName("jn_R7_10")
				if IsValidEntity(r7) and (not r7.GetLevel or r7:GetLevel() >= 1) then
					self:RegisterR7(u, r7)
				end
			end
		end
	end
	-- Pass 2: sweep orphaned Q2/R7 buffs or rebind buffs left on dead/nil casters.
	for _, rec in pairs(AandDSystemTable) do
		local u = rec and rec.Unit
		if IsValidEntity(u) and (not u.IsAlive or u:IsAlive()) then
			local combat = isCombatUnit(u)
			local name = u.GetUnitName and u:GetUnitName()
			local q2Buff = name and Q2_BUFF_BY_NAME[name]
			if q2Buff and u.HasModifier and u:HasModifier(q2Buff) then
				local team = combat and u.GetTeamNumber and u:GetTeamNumber()
				local bucket = type(team) == "number" and self._q2ByTeam[team] or nil
				local src, ab = pickLiveSource(bucket)
				if src then
					rebindFromDeadSource(nil, bucket, src, ab, u, q2Buff)
				else
					removeBuff(u, q2Buff)
				end
			end
			if u.HasModifier and u:HasModifier(R7_BUFF) then
				local owner = (combat and u.HasFlyMovementCapability and u:HasFlyMovementCapability()
					and u.GetPlayerOwnerID and u:GetPlayerOwnerID()) or nil
				local bucket = (type(owner) == "number" and owner >= 0) and self._r7ByOwner[owner] or nil
				local src, ab = pickLiveSource(bucket)
				if src then
					rebindFromDeadSource(nil, bucket, src, ab, u, R7_BUFF)
				else
					removeBuff(u, R7_BUFF)
				end
			end
		end
	end
end

return GlobalUnitAuras
