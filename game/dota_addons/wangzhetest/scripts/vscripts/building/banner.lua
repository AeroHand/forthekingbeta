local Banner = {}

function Banner.bannaer_remanaStart(keys)
	local caster = keys.caster
	local pid = caster:GetPlayerOwnerID()
	local ps = PlayerS[PlayerCalc:GetPlayerPositionByID(pid)]
	local mana = caster:GetManaPercent()
	local cost = keys.cost
	if ps.Lumber < cost then
		BTFGeneral:ShowError(pid, "#NoEnoughLumber", "General.NoGold")
		caster:Stop()
	elseif ps.Score < 1000 then
		BTFGeneral:ShowError(pid, "#NoEnoughScore1000", "General.NoGold")
		caster:Stop()
	elseif mana == 100 then
		BTFGeneral:ShowError(pid, "#BannerManaMax", "General.NoGold")
		caster:Stop()
	end
	ps.Lumber = ps.Lumber - cost
end

function Banner.bannaer_remanaCancel(keys)
	local pid = keys.caster:GetPlayerOwnerID()
	local ps = PlayerS[PlayerCalc:GetPlayerPositionByID(pid)]
	ps.Lumber = ps.Lumber + keys.cost
	keys.ability:EndCooldown()
end

function Banner.bannaer_remanaSuccess(keys)
	local caster = keys.caster
	caster:SetMana(caster:GetMana() + 10)
	caster:EmitSound("Hero_KeeperOfTheLight.ChakraMagic.Target")
end

function Banner.banner_haste(keys)
	local banner = keys.target
	if keys.Mode == 1 then
		if keys.caster:GetTeamNumber() == DOTA_TEAM_GOODGUYS then
			banner:SetOriginalModel("models/props_teams/banner_radiant.vmdl")
		else
			banner:SetOriginalModel("models/props_teams/banner_dire_small.vmdl")
		end
		banner:SetForwardVector((Vector(0, -2000, 0) - Vector(0, 2000, 0)):Normalized())
	elseif keys.Mode == 2 then
		banner:Kill(nil, banner)
	end
end

function Banner.banner_lvlupCancel(keys)
	local pid = keys.caster:GetPlayerOwnerID()
	local gold = PlayerResource:GetGold(pid)
	local ability = keys.ability
	local cost = ability:GetGoldCost(ability:GetLevel() - 1)
	PlayerResource:SetGold(pid, gold + cost, false)
	ability:EndCooldown()
end

function Banner.banner_lvlupSuccess(keys)
	keys.caster:RemoveAbility("banner_lvlup")
	AbilityManager:AddAndSet(keys.caster, "banner_slow")
end

return Banner
