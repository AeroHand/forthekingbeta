-- 首次按实际延时唤醒。暂停期间游戏时钟冻结，提前唤醒只补等剩余时间。
-- 回调返回下一跳间隔时，从本次实际命中开始计时，避免卡顿后连续补发。
return function(owner, name, delay, callback)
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
