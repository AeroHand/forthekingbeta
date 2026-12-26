if EventRegistry == nil then
	EventRegistry = {
		_gameEventIds = {},
		_customEventIds = {},
		_thinkNames = {},
	}
end

function EventRegistry:Cleanup()
	for _, id in ipairs(self._gameEventIds) do
		StopListeningToGameEvent(id)
	end
	self._gameEventIds = {}

	for _, id in ipairs(self._customEventIds) do
		CustomGameEventManager:UnregisterListener(id)
	end
	self._customEventIds = {}

	local gameMode = GameRules and GameRules:GetGameModeEntity()
	if gameMode then
		for _, name in ipairs(self._thinkNames) do
			gameMode:SetContextThink(name, nil, 0)
		end
	end
	self._thinkNames = {}
end

function EventRegistry:ListenGameEvent(eventName, callback, context)
	local id = ListenToGameEvent(eventName, callback, context)
	if id ~= nil then
		table.insert(self._gameEventIds, id)
	end
	return id
end

function EventRegistry:RegisterCustomEvent(eventName, callback)
	local id = CustomGameEventManager:RegisterListener(eventName, callback)
	if id ~= nil then
		table.insert(self._customEventIds, id)
	end
	return id
end

function EventRegistry:SetGameThink(name, fn, initialDelay)
	local gameMode = GameRules:GetGameModeEntity()
	local tracked = false
	for _, existing in ipairs(self._thinkNames) do
		if existing == name then
			tracked = true
			break
		end
	end
	if not tracked then
		table.insert(self._thinkNames, name)
	end
	gameMode:SetContextThink(name, fn, initialDelay)
end
