"use strict";

(function()
{
	var cfg = GameUI.CustomUIConfig();
	// Spectators and live viewers cannot operate a player's controls. Visibility
	// of opponents' statistics remains a separate rule for each board.
	cfg.IsLocalObserver = function()
	{
		var id = Players.GetLocalPlayer();
		return id < 0 || (typeof Players.IsValidPlayerID === "function" && !Players.IsValidPlayerID(id)) || Players.IsSpectator(id) ||
			(typeof Players.IsLocalPlayerLiveSpectating === "function" && Players.IsLocalPlayerLiveSpectating());
	};

	// Visibility helper for spectators/live viewers; keeps unassigned reconnects (id < 0) hidden.
	cfg.IsLocalSpectating = function()
	{
		var id = Players.GetLocalPlayer();
		return Players.IsSpectator(id) ||
			(typeof Players.IsLocalPlayerLiveSpectating === "function" && Players.IsLocalPlayerLiveSpectating());
	};

	cfg.EscapePlayerName = function(name)
	{
		return (name || "—").replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
	};
	cfg.ClockText = function(seconds)
	{
		return Math.floor(seconds / 60) + ":" + ("0" + seconds % 60).slice(-2);
	};
	// A dynamic child layout can be from a different compile than its parent.
	cfg.FindControls = function(panel, names)
	{
		if (!panel) return null;
		var controls = {};
		for (var i = 0; i < names.length; i++)
		{
			var name = names[i];
			var child = panel.FindChildTraverse(name);
			if (!child) return null;
			controls[name] = child;
		}
		return controls;
	};

	// A layout can be created while the local player is still unassigned on reconnect.
	cfg.WatchLocalPlayer = function(notify)
	{
		var previous, team;
		function sync()
		{
			var id = cfg.IsLocalObserver() ? -1 : Players.GetLocalPlayer();
			var side = id >= 0 && typeof Players.GetTeam === "function" ? Players.GetTeam(id) : -1;
			if (previous === id && team === side) return;
			previous = id;
			team = side;
			notify(id, side);
		}
		var listeners = ["game_rules_state_change", "player_team", "dota_player_update_selected_unit"]
			.map(function(name) { return GameEvents.Subscribe(name, sync); });
		sync();
		return function() { listeners.forEach(function(id) { GameEvents.Unsubscribe(id); }); };
	};

	// The older window-only manifest also set __wzInitLoaded. Check capabilities on live upgrades.
	if (cfg.BindHud && cfg.RegisterEndScreen)
	{
		return;
	}
	if (cfg.CloseAllWindows) cfg.CloseAllWindows();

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
		if (name === "crystal_shop" && cfg.OnCrystalShopChanged) cfg.OnCrystalShopChanged(false);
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
			if (name === "crystal_shop" && cfg.OnCrystalShopChanged) cfg.OnCrystalShopChanged(true);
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

	// Each independent HUD layout owns its subscriptions and at most one recurring job.
	// Tools can re-execute a script on the same context panel.
	cfg.BindHud = function(host, cancelJob)
	{
		if (host.disposeHud) host.disposeHud();
		var events = [], tables = [];
		host.disposeHud = function()
		{
			events.forEach(function(id) { GameEvents.Unsubscribe(id); });
			tables.forEach(function(id) { CustomNetTables.UnsubscribeNetTableListener(id); });
			if (cancelJob) cancelJob();
		};
		return {
			event: function(name, fn) { events.push(GameEvents.Subscribe(name, fn)); },
			table: function(name, fn) { tables.push(CustomNetTables.SubscribeNetTableListener(name, fn)); }
		};
	};

	// GameWinner creates the dynamic HUD and sends the results in the same frame.
	// The persistent manifest can receive the event before the layout has loaded.
	var endScreenData;
	var renderEndScreen;
	cfg.RegisterEndScreen = function(render)
	{
		renderEndScreen = render;
		CloseAllWindows();
		if (endScreenData) render(endScreenData);
	};
	GameEvents.Subscribe("end_screen_player_states", function(data)
	{
		endScreenData = data;
		if (renderEndScreen) renderEndScreen(data);
	});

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

	// Tools retains ConCommand names across maps, but discards the old JS context.
	// Bind only in this custom game. Keep the static addon commands for older clients.
	var dynamic = typeof Game.CreateCustomKeyBind === "function";
	var suffix = dynamic ? "_" + Date.now() : "";
	var bindings = [];
	function bind(key, command, press, release)
	{
		var name = command + suffix;
		Game.AddCommand("+" + name, press, "", 0);
		Game.AddCommand("-" + name, release, "", 0);
		if (dynamic) bindings.push({ key: key, command: "+" + name });
	}

	bind("J", "FlyoutScoreboard", function()
	{
		if (!renderEndScreen && m_Windows.flyout_scoreboard) OpenWindow("flyout_scoreboard");
	}, function() { CloseWindow("flyout_scoreboard"); });
	bind("K", "CrystalShop", function()
	{
		if (renderEndScreen || !m_Windows.crystal_shop) return;
		if (cfg.CanOpenCrystalShop && !cfg.CanOpenCrystalShop()) return;
		ToggleWindow("crystal_shop");
	}, function() {});

	// The transition out of hero selection rebuilds Dota's active key set.
	// Reapply the same two bindings without adding any new console commands.
	function applyKeys()
	{
		bindings.forEach(function(entry) { Game.CreateCustomKeyBind(entry.key, entry.command); });
	}
	if (dynamic)
	{
		applyKeys();
		GameEvents.Subscribe("game_rules_state_change", function()
		{
			var state = Game.GetState();
			if (state === DOTA_GameState.DOTA_GAMERULES_STATE_PRE_GAME ||
				state === DOTA_GameState.DOTA_GAMERULES_STATE_GAME_IN_PROGRESS) $.Schedule(0, applyKeys);
		});
	}
})();
