if BTFGeneral == nil then
	BTFGeneral = class({})
end

function GetUnitLane(unit)
	local y = unit:GetAbsOrigin().y
	if y <= -4608 and y > -7680 then
		return 4
	end
	if y <= -1536 and y > -4608 then
		return 3
	end
	if y <= 4608 and y > 1536 then
		return 2
	end
	if y <= 7680 and y > 4608 then
		return 1
	end
	return 0
end
function Round(n,s)
	if n then
		local d = n/s
		if d - math.floor(d) >= 0.5 then
			return (math.floor(d)+1)*s
		else
			return math.floor(d)*s
		end
	end
	return 0
end
-----------------------------
------自定义错误信息---------
-----------------------------
function BTFGeneral:ShowError(playerid,msg,soundname)
	CustomGameEventManager:Send_ServerToPlayer(PlayerResource:GetPlayer(playerid), "showmessage", {Message=msg,SoundName=soundname})
end


function BTFGeneral:ToTopBarUI(playerid,IncomeNum,Farmer,TechNum,Score,Arms,Lumber,CurFood,FullFood)

	FireGameEvent('UpdateTopBar', {PID = playerid,income=IncomeNum, FarmerNum= Farmer,Tech=TechNum,troops= Score,arms=Arms,source=Lumber,curPopulation=CurFood,Population=FullFood})

end
function BTFGeneral:ToKingBarUI(LeftHP,RightHP)

	FireGameEvent('UpdateTopBar', {health1=LeftHP,health2=RightHP})

end


require("core/player_positions")
require("systems/unit_abilities")
require("systems/unit_spawn")
require("systems/damage")
