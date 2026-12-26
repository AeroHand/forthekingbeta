if HudFeedback == nil then
	HudFeedback = {}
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

function Round(n, s)
	if n then
		local d = n / s
		if d - math.floor(d) >= 0.5 then
			return (math.floor(d) + 1) * s
		else
			return math.floor(d) * s
		end
	end
	return 0
end

-- 向指定玩家发送顶部提示文本与音效（兼容错误与成功提示）。
function HudFeedback:ShowMessage(playerid, msg, soundname)
	CustomGameEventManager:Send_ServerToPlayer(
		PlayerResource:GetPlayer(playerid),
		"showmessage",
		{Message = msg, SoundName = soundname}
	)
end
