-- E2 缝合会继承技能，但不会获得原兵种的模型挂点。粒子由本次被动修饰器持有。
local fx = {}

function fx.owner(unit, ability)
	if not IsValidEntity(unit) or not IsValidEntity(ability) then return end
	local modifier = unit:FindModifierByNameAndCaster("modifier_" .. ability:GetAbilityName(), unit)
	if modifier and modifier:GetAbility() == ability then return modifier end
end

local function hasPoint(unit, name)
	return unit:ScriptLookupAttachment(name) > 0
end

-- 翅膀、眼睛和螺旋桨只适用于具备整组挂点的模型，不应挤在缝合单位的脚下。
function fx.modelParticle(unit, modifier, path, points, first)
	for _, name in ipairs(points) do
		if not hasPoint(unit, name) then return end
	end
	local id = ParticleManager:CreateParticle(path, PATTACH_CUSTOMORIGIN, unit)
	modifier:AddParticle(id, false, false, -1, false, false)
	local origin = unit:GetOrigin()
	for i, name in ipairs(points) do
		ParticleManager:SetParticleControlEnt(id, first + i - 1, unit, PATTACH_POINT_FOLLOW, name, origin, true)
	end
	return id
end

-- 携带战斗信息的特效优先回退到命中点。传送门、工人等实体连命中点也没有。
function fx.bind(id, control, unit, name, follow)
	local mode = follow and PATTACH_POINT_FOLLOW or PATTACH_POINT
	if not hasPoint(unit, name) then
		if name ~= "attach_hitloc" and hasPoint(unit, "attach_hitloc") then
			name = "attach_hitloc"
		else
			name = ""
			mode = follow and PATTACH_ABSORIGIN_FOLLOW or PATTACH_ABSORIGIN
		end
	end
	ParticleManager:SetParticleControlEnt(id, control, unit, mode, name, unit:GetOrigin(), true)
end

return fx
