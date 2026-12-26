"use strict";

(function()
{
	var cfg = GameUI.CustomUIConfig();
	if (cfg.__wzInitLoaded)
	{
		return;
	}
	cfg.__wzInitLoaded = true;

	var m_Windows = {};
	var m_MouseHandlers = [];

	function RegisterWindow(name, openFn, closeFn)
	{
		if (!name) return;
		var existing = m_Windows[name];
		if (!existing)
		{
			existing = { open: false, openFn: null, closeFn: null };
			m_Windows[name] = existing;
		}
		if (typeof openFn === "function") existing.openFn = openFn;
		if (typeof closeFn === "function") existing.closeFn = closeFn;
	}

	function CloseWindow(name)
	{
		var win = m_Windows[name];
		if (!win || !win.open) return false;
		win.open = false;
		if (typeof win.closeFn === "function")
		{
			win.closeFn();
		}
		return true;
	}

	function CloseAllWindows(exceptName)
	{
		for (var name in m_Windows)
		{
			if (name === exceptName) continue;
			CloseWindow(name);
		}
	}

	function OpenWindow(name, openFn, closeFn)
	{
		if (!name) return false;
		RegisterWindow(name, openFn, closeFn);
		CloseAllWindows(name);
		var win = m_Windows[name];
		if (!win.open)
		{
			win.open = true;
			if (typeof win.openFn === "function")
			{
				win.openFn();
			}
		}
		return true;
	}

	function ToggleWindow(name, openFn, closeFn)
	{
		if (!name) return false;
		RegisterWindow(name, openFn, closeFn);
		var win = m_Windows[name];
		if (win.open)
		{
			CloseWindow(name);
			return false;
		}
		return OpenWindow(name, openFn, closeFn);
	}

	function IsWindowOpen(name)
	{
		var win = m_Windows[name];
		return !!(win && win.open);
	}

	function SortMouseHandlers()
	{
		m_MouseHandlers.sort(function(a, b)
		{
			if (b.priority !== a.priority) return b.priority - a.priority;
			return a.order - b.order;
		});
	}

	var m_NextOrder = 0;

	function UnregisterMouseHandler(id)
	{
		for (var i = m_MouseHandlers.length - 1; i >= 0; i--)
		{
			if (m_MouseHandlers[i].id === id)
			{
				m_MouseHandlers.splice(i, 1);
			}
		}
	}

	function RegisterMouseHandler(id, priority, handlerFn)
	{
		if (typeof handlerFn !== "function")
		{
			return function() {};
		}
		UnregisterMouseHandler(id);
		m_MouseHandlers.push({
			id: id,
			priority: (typeof priority === "number") ? priority : 0,
			order: m_NextOrder++,
			handler: handlerFn
		});
		SortMouseHandlers();
		return function()
		{
			UnregisterMouseHandler(id);
		};
	}

	function RouteMouseEvent(eventName, arg)
	{
		var CONSUME = true;
		var CONTINUE = false;
		for (var i = 0; i < m_MouseHandlers.length; i++)
		{
			var entry = m_MouseHandlers[i];
			if (entry.handler(eventName, arg) === CONSUME)
			{
				return CONSUME;
			}
		}
		return CONTINUE;
	}

	cfg.RegisterWindow = RegisterWindow;
	cfg.OpenWindow = OpenWindow;
	cfg.CloseWindow = CloseWindow;
	cfg.ToggleWindow = ToggleWindow;
	cfg.CloseAllWindows = CloseAllWindows;
	cfg.IsWindowOpen = IsWindowOpen;
	cfg.RegisterMouseHandler = RegisterMouseHandler;
	cfg.UnregisterMouseHandler = UnregisterMouseHandler;
	cfg.RouteMouseEvent = RouteMouseEvent;

	RegisterMouseHandler("wz_close_windows_on_world_click", -100, function(eventName, arg)
	{
		if (GameUI.GetClickBehaviors() !== CLICK_BEHAVIORS.DOTA_CLICK_BEHAVIOR_NONE)
		{
			return false;
		}
		if (eventName === "pressed" && arg === 0)
		{
			CloseAllWindows();
		}
		return false;
	});

	GameUI.SetMouseCallback(RouteMouseEvent);
})();
