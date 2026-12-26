local channel = require("building/channel_cost")
local Banner = {}

local function manaCost(cost, keys)
	local amount = tonumber(keys.cost) or cost.ability:GetSpecialValueFor("crycost")
	if amount <= 0 or cost.player.Lumber < amount then return "#NoEnoughLumber" end
	if cost.player.Score < 1000 then return "#NoEnoughScore1000" end
	if keys.caster:GetManaPercent() == 100 then return "#BannerManaMax" end
	return nil, amount
end

function Banner.bannaer_remanaStart(keys)
	channel.start(keys, "banner_remana", manaCost)
end

Banner.bannaer_remanaCancel = channel.cancel

function Banner.bannaer_remanaSuccess(keys)
	if not channel.finish(keys, "banner_remana") then return end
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

function Banner.banner_lvlupStart(keys)
	channel.start(keys, "banner_lvlup")
end

Banner.banner_lvlupCancel = channel.cancel

function Banner.banner_lvlupSuccess(keys)
	if not channel.finish(keys, "banner_lvlup") then return end
	keys.caster:RemoveAbility("banner_lvlup")
	AbilityManager:AddAndSet(keys.caster, "banner_slow")
end

return Banner
