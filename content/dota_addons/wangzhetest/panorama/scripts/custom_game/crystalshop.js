"use strict";

(function()
{
	var root = $.GetContextPanel();
	if (root.disposeShop)
	{
		root.disposeShop();
		// Tools may retain an inline visibility override from an older layout.
		var surface = $("#CrystalShopPanel");
		if (surface && surface.ClearPropertyFromCode) surface.ClearPropertyFromCode("visibility");
	}

	var cfg = GameUI.CustomUIConfig();
	var name = "crystal_shop";
	var button = $("#CrystalShop_Button");
	var shop = $("#CrystalShop");
	var body = $("#ShopContent");
	var waiting = $("#ShopWaiting");
	var hint = $("#PurchaseHint");
	var routes = $("#HireRoutes").Children();
	var selectedRoute = 0;
	var routeTeam, routeOffset;
	var routeListener = null;
	var offers = {};
	var upgrades;
	var catalogDirty = true;
	var player, stocks;
	var playerKey, stockKey;
	var opened = false;
	var clock = null;
	var restocking = [];
	var closeTimer = null;
	var tooltip = null;
	var hideEvent;
	var stateListener = null;

	function clearTooltip()
	{
		if (!tooltip) return;
		$.DispatchEvent(hideEvent, tooltip);
		tooltip = null;
	}

	function bindHint(target, token)
	{
		target.SetPanelEvent("onmouseover", function()
		{
			tooltip = target;
			hideEvent = "DOTAHideTextTooltip";
			$.DispatchEvent("DOTAShowTextTooltip", target, token);
		});
		target.SetPanelEvent("onmouseout", function() { if (tooltip === target) clearTooltip(); });
	}

	function bindAction(target, title, details, purchase)
	{
		function showDetails()
		{
			if (!opened) return;
			tooltip = target;
			hideEvent = "DOTAHideTitleTextTooltip";
			$.DispatchEvent("DOTAShowTitleTextTooltip", target, title, details());
		}

		target.SetPanelEvent("onmouseover", showDetails);
		target.SetPanelEvent("onmouseout", function()
		{
			if (tooltip === target) clearTooltip();
		});
		target.SetPanelEvent("onactivate", function() { hint.TriggerClass("ShopHintPulse"); });
		target.SetPanelEvent("oncontextmenu", function()
		{
			// Costs and stock are hints. Only the server can accept or reject a purchase.
			if (opened && player && stocks && cfg.CanOpenCrystalShop()) purchase();
		});
		return function() { if (tooltip === target) showDetails(); };
	}

	function selectRoute(index)
	{
		routes[selectedRoute].RemoveClass("Selected");
		selectedRoute = index;
		routes[index].AddClass("Selected");
	}

	function getRoute() { return selectedRoute; }

	function bindRoute(route, index)
	{
		route.SetHasClass("Selected", index === selectedRoute);
		route.SetPanelEvent("onactivate", function() { selectRoute(index); });
		bindHint(route, "#way" + index);
	}

	function setRouteAvailable(index, entry)
	{
		var available = !!entry && entry.playerteam === routeTeam;
		if (routes[index].visible !== available) routes[index].visible = available;
		if (!available && tooltip === routes[index]) clearTooltip();
		if (!available && selectedRoute === index) selectRoute(0);
	}

	function refreshRoutes()
	{
		routeTeam = Players.GetTeam(Players.GetLocalPlayer());
		routeOffset = routeTeam === DOTATeam_t.DOTA_TEAM_BADGUYS ? 4 : 0;
		for (var i = 1; i < routes.length; ++i)
		{
			setRouteAvailable(i, CustomNetTables.GetTableValue("scoreboard", "pos_" + (routeOffset + i)));
		}
	}

	function onRouteData(table, key, data)
	{
		// Roster rows can arrive after the shop on reconnect. Ignore all other scoreboard fields.
		if (!opened || key.indexOf("pos_") !== 0) return;
		var index = Number(key.slice(4)) - routeOffset;
		if (index > 0 && index < routes.length) setRouteAvailable(index, data);
	}

	function ordered(section)
	{
		var list = [];
		for (var key in section) list.push(section[key]);
		list.sort(function(a, b) { return a.order - b.order; });
		return list;
	}

	function buildCatalog(catalog)
	{
		clearTooltip();
		offers = {};
		upgrades = null;
		if (!catalog || !catalog.boss_levelup || !catalog.generals || !catalog.hires) return;
		var generals = ordered(catalog.generals);
		upgrades = CreateKingUpgrades(catalog.boss_levelup, generals, bindAction);
		catalogDirty = false;
		function addUnits(items, general, prefix)
		{
			var columns = [$(prefix + "1"), $(prefix + "2")];
			columns[0].RemoveAndDeleteChildren();
			columns[1].RemoveAndDeleteChildren();
			for (var i = 0; i < items.length; ++i)
			{
				var item = items[i];
				var column = columns[item.col === 2 ? 1 : 0];
				var offer = CreateRecruit(column, item, general, upgrades.commonRequirement, getRoute, bindAction);
				if (offer) offers[item.name] = offer;
				else catalogDirty = true; // Retry missing rows on the next open. Keep other offers usable.
			}
		}
		addUnits(generals, true, "#generals_column_");
		addUnits(ordered(catalog.hires), false, "#hireshop_items_column_");
	}

	function stopClock()
	{
		if (clock !== null) $.CancelScheduled(clock);
		clock = null;
		restocking.length = 0;
	}

	function tick()
	{
		clock = null;
		if (!opened) return;
		var now = Game.GetGameTime();
		for (var i = restocking.length - 1; i >= 0; --i)
		{
			if (!restocking[i].updateTime(now)) restocking.splice(i, 1);
		}
		if (restocking.length) clock = $.Schedule(0.5, tick);
	}

	function updatePlayer(data, animate)
	{
		if (!data || !upgrades) { player = null; return; }
		var prev = player;
		player = data;
		var priceChanged = !prev || prev.gold !== data.gold || prev.crystal !== data.crystal || prev.score !== data.score;
		if (priceChanged)
		{
			for (var key in offers) offers[key].updatePlayer(data);
		}
		if (priceChanged || prev.bossadlevel !== data.bossadlevel || prev.bosshlevel !== data.bosshlevel || prev.bosshrlevel !== data.bosshrlevel)
			upgrades.update(data, animate);
	}

	function updateStocks(data, animate)
	{
		stopClock();
		stocks = data;
		if (!data || !upgrades) return;
		var now = Game.GetGameTime();
		for (var key in data)
		{
			var item = offers[key];
			if (!item) continue;
			item.updateStock(data[key], animate);
			if (item.updateTime(now)) restocking.push(item);
		}
		if (restocking.length) clock = $.Schedule(0.5, tick);
	}

	function updateVisibility()
	{
		var ready = !!(upgrades && player && stocks);
		if (body.visible === ready && waiting.visible === !ready) return;
		body.visible = ready;
		waiting.visible = !ready;
	}

	function readSnapshot()
	{
		var pid = Players.GetLocalPlayer();
		playerKey = "p_" + pid;
		stockKey = "stock_" + pid;
		player = stocks = null;
		if (catalogDirty) buildCatalog(CustomNetTables.GetTableValue("crystal_shop", "catalog"));
		updatePlayer(CustomNetTables.GetTableValue("player_state", playerKey), false);
		updateStocks(CustomNetTables.GetTableValue("crystal_shop", stockKey), false);
		updateVisibility();
	}

	function onShopData(table, key, data)
	{
		if (key === "catalog")
		{
			catalogDirty = true;
			if (opened) readSnapshot();
		}
		else if (opened && key === stockKey)
		{
			updateStocks(data, true);
			updateVisibility();
		}
	}

	function onPlayerData(table, key, data)
	{
		if (!opened || key !== playerKey) return;
		updatePlayer(data, true);
		updateVisibility();
	}

	function show()
	{
		if (opened) return;
		if (!cfg.CanOpenCrystalShop())
		{
			// Undo the registry toggle so the next K press can open the shop normally.
			cfg.CloseWindow(name);
			return;
		}
		if (closeTimer !== null) $.CancelScheduled(closeTimer);
		closeTimer = null;
		clearTooltip();
		opened = true;
		shop.visible = true;
		shop.hittest = shop.hittestchildren = true;
		shop.AddClass("CrystalShopOpen");
		button.AddClass("Selected");
		stateListener = CustomNetTables.SubscribeNetTableListener("player_state", onPlayerData);
		routeListener = CustomNetTables.SubscribeNetTableListener("scoreboard", onRouteData);
		refreshRoutes();
		readSnapshot();
		Game.EmitSound("Shop.PanelUp");
	}

	function releaseWindow()
	{
		opened = false;
		if (stateListener !== null) CustomNetTables.UnsubscribeNetTableListener(stateListener);
		if (routeListener !== null) CustomNetTables.UnsubscribeNetTableListener(routeListener);
		stateListener = routeListener = null;
		stopClock();
		clearTooltip();
	}

	function hide()
	{
		if (!opened) return;
		releaseWindow();
		button.RemoveClass("Selected");
		shop.RemoveClass("CrystalShopOpen");
		shop.hittest = shop.hittestchildren = false;
		closeTimer = $.Schedule(0.12, function()
		{
			shop.visible = false;
			closeTimer = null;
		});
		Game.EmitSound("Shop.PanelDown");
	}

	function isPlaying()
	{
		return !cfg.IsLocalObserver() &&
			Game.GetState() < DOTA_GameState.DOTA_GAMERULES_STATE_POST_GAME;
	}

	function updateViewer()
	{
		var pid = Players.GetLocalPlayer();
		// The outer panel's visibility is owned by the native-shop exclusion rule.
		button.visible = isPlaying();
		if (!button.visible) clearTooltip();
		if (!opened) return;
		if (!button.visible) cfg.CloseWindow(name);
		else
		{
			refreshRoutes();
			if (playerKey !== "p_" + pid) readSnapshot();
		}
	}

	cfg.CanOpenCrystalShop = function()
	{
		return isPlaying() && !(typeof Game.IsShopOpen === "function" && Game.IsShopOpen());
	};
	button.SetPanelEvent("onactivate", function() { if (cfg.CanOpenCrystalShop()) cfg.ToggleWindow(name); });
	bindHint(button, "#WzShopKey");
	$("#CloseShop").SetPanelEvent("onactivate", function() { cfg.CloseWindow(name); });
	for (var i = 0; i < routes.length; ++i) bindRoute(routes[i], i);
	shop.visible = body.visible = false;
	var stopWatching = cfg.WatchLocalPlayer(updateViewer);

	var shopListener = CustomNetTables.SubscribeNetTableListener("crystal_shop", onShopData);
	var viewerListener = GameEvents.Subscribe("game_rules_state_change", updateViewer);
	root.disposeShop = function()
	{
		releaseWindow();
		stopWatching();
		CustomNetTables.UnsubscribeNetTableListener(shopListener);
		GameEvents.Unsubscribe(viewerListener);
		if (closeTimer !== null) $.CancelScheduled(closeTimer);
	};

	// init.js owns the shared +CrystalShop / -CrystalShop hotkeys and window exclusion.
	cfg.RegisterWindow(name, show, hide);
	if (cfg.IsWindowOpen(name)) show();
})();
