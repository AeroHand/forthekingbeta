local targeting = require("abilities/targeting")
local attackMove = require("systems/attack_move")
local M = {}

-- 首次按实际延时唤醒。暂停期间游戏时钟冻结，提前唤醒只补等剩余时间。
-- 回调返回下一跳间隔时，从本次实际命中开始计时，避免卡顿后连续补发。
function M.scheduleGameTime(owner, name, delay, callback)
	local deadline = GameRules:GetGameTime() + delay
	owner:SetContextThink(DoUniqueString(name), function()
		local now = GameRules:GetGameTime()
		if now < deadline then return deadline - now end
		if GameRules:IsGamePaused() then return 1/30 end
		local interval = callback()
		if interval then deadline = now + interval end
		return interval
	end, delay)
end

-- 这些被动只在首次满足条件时触发，刷新军备可提前重置。源引擎的
-- m_flCooldownLength 只能同步到 1024 秒，完整期限保存在本局的技能实体上。
function M.castOnce(keys)
	local caster, ability = keys.caster, keys.ability
	if not IsValidEntity(ability) or not IsValidEntity(caster) or not ability:IsCooldownReady() then return end
	local now = GameRules:GetGameTime()
	if (ability._usedUntil or 0) > now or caster:GetMana() < ability:GetManaCost(-1) then return end
	ability._usedUntil = now + 99999
	caster:CastAbilityImmediately(ability, caster:GetPlayerOwnerID())
	if IsValidEntity(ability) then ability:StartCooldown(1024) end
end

function M.Kill(keys)
	local target = targeting.resolve(keys, keys.Target, keys.caster)
	local attacker = targeting.resolve(keys, keys.Attacker, target)
	if attacker == target and IsValidEntity(target) then
		target:ForceKill(true)
	end
end

function M.SpellDamage(keys)
	local u_caster = keys.caster
	local u_target = targeting.resolve(keys, keys.Target, keys.caster)
	if u_caster and u_target then
		DamageManager:SpellDamage(u_caster,u_target,keys.Damage)
	end
end

function M.CreateIllusionByUnit(hunit,ability,vposition,fincomingdamage,foutgoingdamage,fduration)
	local unitName = hunit:GetUnitName()
	local unitAngles = hunit:GetAngles()
	local illusion = UnitManager:CreateUnitByName(unitName, vposition, true, hunit:GetPlayerOwnerID(), hunit:GetTeamNumber())
	if not IsValidEntity(illusion) then return nil end
	illusion:SetControllableByPlayer(-1, true)
	illusion:SetAngles( unitAngles.x, unitAngles.y, unitAngles.z )
	CreateAandDSystem(illusion,UnitManager:GetAttackTypeFromName( unitName ),UnitManager:GetDefendTypeFromName( unitName ))
	illusion:AddNewModifier(hunit, ability, "modifier_illusion", { duration = fduration, outgoing_damage = foutgoingdamage, incoming_damage = fincomingdamage })
	illusion:MakeIllusion()
	illusion:SetHealth(hunit:GetHealth())
	illusion:SetMaximumGoldBounty(0)
	illusion:SetMinimumGoldBounty(0)
	AddLabel(illusion,"SummonUnit")
	AttackOrder({caster=illusion})
	return illusion
end

function M.SetUnitNoCollision(hTarget,bFlag)
	if bFlag then
		hTarget:AddAbility(NoCollisionAbility)
		local ab = hTarget:FindAbilityByName(NoCollisionAbility)
		ab:SetLevel(1)
		ab:ApplyDataDrivenModifier(hTarget,hTarget,"modifier_"..NoCollisionAbility, nil)
		hTarget:RemoveAbility(NoCollisionAbility)
	else
		hTarget:RemoveModifierByName("modifier_"..NoCollisionAbility)
	end
	return
end

--击退函数：击退者，被击退者，方向，距离，持续时间，落地高度，最高高度，是否破坏树，破坏树的范围
function M.KnockBackFunction(t,sheight,mheight,eheight,T)
	return (2*eheight+2*sheight-4*mheight)/(T*T)*(t*t)+(4*mheight-eheight-3*sheight)/T*t+sheight
end

function M.KnockBack(hCaster,hTarget,vAngle,fDistance,fDuration,fHeight,fMaxHeight,bKilltree,fKilltreeRange,hFunction)
	local period = 0.03125
	local g = -9.8
	local vVectorStart = hTarget:GetAbsOrigin()
	local vVectorEnd = vVectorStart+vAngle*fDistance
	fHeight = GetGroundPosition(vVectorEnd,hTarget).z + fHeight
	fMaxHeight = vVectorStart.z + fMaxHeight
	local Velocity = (vVectorEnd - vVectorStart) / fDuration * period
	local time = 0.
	local TVector = hTarget:GetAbsOrigin()
	local last_time = GameRules:GetGameTime()-period
	if fDuration > 0 then
		SetUnitNoCollision(hTarget,true)
		hTarget:SetContextThink("KnckBack",
			function()
				local now = GameRules:GetGameTime()
				if now - last_time >= period then
					last_time = now
					time = time + period
					TVector = TVector + Velocity
					TVector.z = KnockBackFunction(time,vVectorStart.z,fMaxHeight,fHeight,fDuration)
					hTarget:SetAbsOrigin(TVector)
					if bKilltree then
						GridNav:DestroyTreesAroundPoint( TVector, fKilltreeRange, false)
					end
					if time > fDuration then
						hTarget:SetAbsOrigin(vVectorEnd)
						SetUnitNoCollision(hTarget,false)
						if hFunction then
							hFunction()
						end
						return nil
					end
				end
				return 0
			end
		, 0)
	end
end

--print数据函数 用来Debug
function M.Print(event)
	local caster = event.caster
	local target = event.target
	local unit = event.unit
	local attacker = event.attacker
	local ability = event.ability

	-- Tables
	local target_points = event.target_points
	local target_entities = event.target_entities

	-- Extra parameter
	local EventName = event.EventName
	local Damage = event.Damage

	print("**"..EventName.."**")
	print("~~~")
	if caster then print("CASTER: "..caster:GetUnitName()) end
	if target then print("TARGET: "..target:GetUnitName()) end
	if unit then print("UNIT: "..unit:GetUnitName()) end
	if attacker then print("ATTACKER: "..attacker:GetUnitName()) end
	if Damage then print("DAMAGE: "..Damage) end

	if target_points then
		for k,v in pairs(target_points) do
			print("POINT",k,v)
		end
	end

	-- Multiple Targets
	if target_entities then
		for k,v in pairs(target_entities) do
			print("TARGET "..k..": "..v:GetUnitName())
		end
	end
	--DeepPrintTable(event)
	print("~~~")
end

--闪电链
function M.Lightning(caster,old,target,damage,period,radius,count,count_const,_group)
	if IsValidEntity(old) and IsValidEntity(target) then
		local particleId = ParticleManager:CreateParticle("particles/units/heroes/hero_zuus/zuus_arc_lightning_head.vpcf",PATTACH_ABSORIGIN, old)
		ParticleManager:SetParticleControlEnt(particleId,0,old,PATTACH_POINT_FOLLOW,"attach_hitloc",old:GetOrigin(),true)
		ParticleManager:SetParticleControlEnt(particleId,1,target,PATTACH_POINT_FOLLOW,"attach_hitloc",target:GetOrigin(),true)
		ParticleManager:ReleaseParticleIndex(particleId)
		target:EmitSound("Hero_Zuus.ArcLightning.Cast")
		DamageManager:SpellDamage(caster,target,damage)
		if count < count_const then
			table.insert(_group,target)
			M.scheduleGameTime(caster, "Lightning", period, function()
				if not IsValidEntity(target) then return end
				local targets = FindUnitsInRadius(caster:GetTeamNumber(), target:GetOrigin(), nil, radius,
					DOTA_UNIT_TARGET_TEAM_ENEMY, DOTA_UNIT_TARGET_HERO + DOTA_UNIT_TARGET_BASIC,
					DOTA_UNIT_TARGET_FLAG_NO_INVIS, FIND_CLOSEST, true)
				for i = 1, #targets do
					local nextTarget = targets[i]
					if not targeting.wasHit(_group, nextTarget) then
						Lightning(caster,target,nextTarget,damage,period,radius,count+1,count_const,_group)
						break
					end
				end
			end)
		end
	end
end

--增加血上限
function M.AddHealth(keys)
	local unit = targeting.resolve(keys, keys.TargetUnit, keys.caster)
	local extra = tonumber(keys.ExtraHealth)
	if not IsValidEntity(unit) or not unit:IsAlive() or not extra or extra <= 0 then return end
	-- OnSpawn 当帧引擎会把基础生命同步到上限和当前值。
	unit:SetBaseMaxHealth(unit:GetBaseMaxHealth() + extra)
end

-- 只清理本次显式创建且未能登记的单位。KV 的 Spawn 回调接收引擎已有实体。
function M.createSummon(caster, name, origin, summoner)
	local unit = CreateUnitByName(name, origin, true, caster, caster, caster:GetTeamNumber())
	if not IsValidEntity(unit) then return nil end
	if UnitManager:SummonUnit(summoner or caster, unit) then return unit end
	unit:RemoveSelf()
	return nil
end

--召唤单位动作
function M.Spawn(keys)
	local unit = keys.target
	if not IsValidEntity(unit) or not unit:IsAlive() or unit._spawnRegistered then return end
	unit._spawnRegistered = true
	if not UnitManager:SummonUnit(keys.caster, unit) then
		if IsValidEntity(unit) then unit._spawnRegistered = nil end
		return
	end
	if keys.ExtraHealth then M.AddHealth({caster = unit, ExtraHealth = keys.ExtraHealth}) end
end

--生命到达临界值事件
function M.HealthChangeEvent( keys )
	local caster = keys.caster
	local health
	if keys.IsPercent == 1 then
		health = caster:GetHealthPercent()
	end
	if keys.IsPercent == 2 then
		health = caster:GetHealth()
	end
	if health >= keys.Value then
		if keys.Action1 ~= "" then
			HealthChangeEventAction[keys.Action1](keys)
		end
	else
		if keys.Action2 ~= "" then
			HealthChangeEventAction[keys.Action2](keys)
		end
	end
end

--发布攻击命令（用来让释放技能过后的单位继续攻击的命令）
function M.AttackOrder(keys)
	local unit = targeting.resolve(keys, keys.TargetUnit, keys.caster)
	if not IsValidEntity(unit) or not unit:IsAlive() then return end
	local pid = unit:GetPlayerOwnerID()
	if not pid or pid < 0 then return end
	local team = PlayerResource:GetTeam(pid)
	if team ~= DOTA_TEAM_GOODGUYS and team ~= DOTA_TEAM_BADGUYS then return end
	local offset = team == DOTA_TEAM_GOODGUYS and 8500 or -8500
	local order = attackMove.alongLane(unit, unit:GetOrigin(), offset, 6400)
	unit:SetContextThink(DoUniqueString("order_later"), function()
		if IsValidEntity(unit) and unit:IsAlive() and unit:GetPlayerOwnerID() == pid then
			ExecuteOrderFromTable(order)
		end
	end, 0.1)
end

-- 只有已登记的战斗单位和显式的死灵召唤者可补建标签技能。
-- 地图马甲、未孵化的卵等也会出现在 FindUnitsInRadius 的结果里。
function M.labelAbility(u_unit, summoner)
	if not IsValidEntity(u_unit) then return end
	local ab = u_unit:FindAbilityByName("ability_dummy")
	if not IsValidEntity(ab) then
		if not summoner and not (GetAandDSystem and GetAandDSystem(u_unit)) then return end
		ab = u_unit:AddAbility("ability_dummy")
		if not IsValidEntity(ab) then return end
	end
	if ab:GetLevel() < 1 then ab:SetLevel(1) end
	return ab
end

function M.AddLabel(u_unit,Label)
	local ab = M.labelAbility(u_unit)
	if not ab then return false end
	local name = "label_" .. Label
	ab:ApplyDataDrivenModifier(u_unit, u_unit, name, nil)
	return u_unit:HasModifier(name)
end

function M.HasLabel(u_unit,Label)
	return IsValidEntity(u_unit) and u_unit:HasModifier("label_"..Label) or false
end

function M.RemoveLabel(u_unit,Label)
	if HasLabel(u_unit,Label) then
		u_unit:RemoveModifierByName("label_"..Label)
	end
end

function M.UnitLabel(keys)
	local u_unit = targeting.resolve(keys, keys.TargetUnit, keys.caster)
	if keys.Label then
		M.AddLabel(u_unit, keys.Label)
	end
end

--打断动作
function M.InterruptUnit(keys)
	local u_unit = keys.caster
	u_unit:Interrupt()
end

return M
