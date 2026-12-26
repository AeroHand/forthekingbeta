local Reroll = {}

-- 开始、完成、取消时都重新查询范围。引导期间出售或建造会改变地基集合。
local function forEachBase(pid, ps, action, keys)
	local units = Entities:FindAllByClassnameWithin("npc_dota_creature", ps.StartPoint, 3000)
	for _, unit in pairs(units) do
		if IsValidEntity(unit) and unit:IsAlive()
			and unit:GetUnitName() == "npc_dummy_build_base" and unit:GetPlayerOwnerID() == pid then
			action(unit, keys)
		end
	end
end

local function lockBase(base, keys)
	keys.ability:ApplyDataDrivenModifier(keys.caster, base, "modifier_rerollbuilds", {})
end

local function unlockBase(base)
	base:RemoveModifierByName("modifier_rerollbuilds")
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

local function rerollBase(base)
	resetSkills(base)
	unlockBase(base)
end

function Reroll.ReRollBuildsStart(keys)
	local caster = keys.caster
	local pid = caster:GetPlayerOwnerID()
	local ps = PlayerS[PlayerCalc:GetPlayerPositionByID(pid)]
	local lumber = keys.ability:GetManaCost(-1)
	if ps.Lumber < lumber then
		caster:Stop()
		BTFGeneral:ShowError(pid, "#NoEnoughLumber", "General.NoGold")
	else
		forEachBase(pid, ps, lockBase, keys)
	end
	ps.Lumber = ps.Lumber - lumber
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
	forEachBase(pid, ps, rerollBase)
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
	local caster, ability = keys.caster, keys.ability
	local pid = caster:GetPlayerOwnerID()
	local ps = PlayerS[PlayerCalc:GetPlayerPositionByID(pid)]
	local current = ps.buildtype
	if keys.build_type == nil then
		Reroll.rollSlots(current)
	else
		-- 兼容旧脚本以全局 build_type 指定单个兵种的调用方式。
		current[build_type] = GetRandomBuild(build_type, current[build_type])
	end

	Reroll.refreshBases(pid, ps)
	local level = ability:GetLevel()
	if level < 7 then
		if not _G.test_mode then
			ability:SetLevel(level + 1)
		end
	else
		caster:RemoveAbility("legion_rerollbuilds")
	end
end

function Reroll.ReRollCancel(keys)
	local pid = keys.caster:GetPlayerOwnerID()
	local ps = PlayerS[PlayerCalc:GetPlayerPositionByID(pid)]
	local lumber = keys.ability:GetManaCost(-1)
	forEachBase(pid, ps, unlockBase)
	ps.Lumber = ps.Lumber + lumber
	keys.ability:EndCooldown()
end

function Reroll.RemoveX(keys)
	local pid = keys.target:GetPlayerOwnerID()
	local ps = PlayerS[PlayerCalc:GetPlayerPositionByID(pid)]
	ps.BuildTable = { "Q", "W", "E", "D", "F", "G", "R" }
	forEachBase(pid, ps, resetSkills)
end

return Reroll
