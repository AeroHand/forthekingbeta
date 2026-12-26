local Reroll = {}

local channel = require("building/channel_cost")

-- 只有场上的空地基需要换技能，取消则只解除本次引导持有的眩晕。
local function forEachBase(pid, ps, action, keys)
	local units = Entities:FindAllByClassnameWithin("npc_dota_creature", ps.StartPoint, 3000)
	for _, unit in pairs(units) do
		if IsValidEntity(unit) and unit:IsAlive()
			and unit:GetUnitName() == "npc_dummy_build_base" and unit:GetPlayerOwnerID() == pid then
			action(unit, keys)
		end
	end
end

-- 开局和付费换兵共用 MULTIPLE 修饰器。按实例解锁，防止互相打断。
local function release(lock)
	if lock and not lock:IsNull() then lock:Destroy() end
end

function Reroll.releaseOpeningLock(base)
	local lock = base._openingLock
	base._openingLock = nil
	release(lock)
end

function Reroll.lockOpening(base, hero, ability)
	if ability then
		base._openingLock = ability:ApplyDataDrivenModifier(hero, base, "modifier_rerollbuilds", {Duration = 35})
	end
end

local function lockBase(base, cost)
	local lock = cost.ability:ApplyDataDrivenModifier(cost.player.Hero, base, "modifier_rerollbuilds", {})
	if lock then table.insert(cost.locks, lock) end
end

local function releaseLocks(cost)
	for _, lock in ipairs(cost.locks) do release(lock) end
	cost.locks = {}
end

local function resetSkills(base)
	for i = base:GetAbilityCount() - 1, 0, -1 do
		local ability = base:GetAbilityByIndex(i)
		if ability then
			local name = ability:GetAbilityName()
			if name ~= "kexuanmajia" then
				base:RemoveAbility(name)
			end
		end
	end
	playerstarts:RollBuilds(base)
end

local function confirmBase(base)
	resetSkills(base)
	Reroll.releaseOpeningLock(base)
end

local function rerollCost(cost, keys)
	if cost.player.Hero ~= keys.caster or not cost.player.buildtype then return "#CantTarget" end
	local amount = cost.ability:GetManaCost(-1)
	if cost.player.Lumber < amount then return "#NoEnoughLumber" end
	return nil, amount
end

function Reroll.ReRollBuildsStart(keys)
	local cost = channel.start(keys, "reroll", rerollCost)
	if not cost then return end
	cost.locks = {}
	cost.release = releaseLocks
	forEachBase(cost.pid, cost.player, lockBase, cost)
end

function Reroll.GetRandomBuild(kind, previous)
	local count = #AllTypes[kind]
	local random = RandomInt(1, count)
	while random == previous do
		random = RandomInt(1, count)
	end
	return random
end

-- 随机数调用顺序影响后续抽选，不能用 pairs 或玩家移除 X 后的 BuildTable。
local rollOrder = { "Q", "W", "E", "D", "F", "G", "R", "X" }

function Reroll.refreshBases(pid, ps)
	forEachBase(pid, ps, confirmBase)
end

function Reroll.rollSlots(current, selection)
	for _, kind in ipairs(rollOrder) do
		if not selection or selection[kind] == 1 then
			current[kind] = GetRandomBuild(kind, current[kind])
		end
	end
end

function Reroll.countSelected(selection)
	local count = 0
	for _, kind in ipairs(rollOrder) do
		if selection[kind] == 1 then count = count + 1 end
	end
	return count
end

function Reroll.ReRollBuilds(keys)
	local cost = channel.finish(keys, "reroll")
	if not cost then return end
	local caster, ability = keys.caster, keys.ability
	local current = cost.player.buildtype
	local kind = keys.build_type
	if kind == nil then
		Reroll.rollSlots(current)
	elseif AllTypes[kind] then
		current[kind] = GetRandomBuild(kind, current[kind])
	else
		channel.refund(cost)
		return
	end

	forEachBase(cost.pid, cost.player, resetSkills)
	local level = ability:GetLevel()
	if level < 7 then
		if not _G.test_mode then
			ability:SetLevel(level + 1)
		end
	else
		caster:RemoveAbility("legion_rerollbuilds")
	end
end

Reroll.ReRollCancel = channel.cancel

function Reroll.RemoveX(keys)
	local pid = keys.target:GetPlayerOwnerID()
	local ps = PlayerS[PlayerCalc:GetPlayerPositionByID(pid)]
	ps.BuildTable = { "Q", "W", "E", "D", "F", "G", "R" }
	forEachBase(pid, ps, resetSkills)
end

return Reroll
