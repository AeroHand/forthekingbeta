"use strict";

// The native shop and network overlay are siblings of the custom HUD.
(function () {
	var context = $.GetContextPanel();
	var cfg = GameUI.CustomUIConfig();
	var container = context;
	while (container && container.id !== "CustomUIRoot") container = container.GetParent();
	if (!container) return;
	if (context.disposeNative) context.disposeNative();
	var hud = cfg.GetNativeHud && cfg.GetNativeHud(context);
	var stopWatching = cfg.WatchLocalPlayer(function (player) {
		if (container.IsValid()) container.SetHasClass("WzSpectator", player < 0);
	});
	var graph = hud && hud.FindChildTraverse("NetGraph");
	var lastGraph, lastOpen, lastMode = false, shop, task;
	var retries = 0, retryDelay = 0;
	var overrides = [];
	var titles = [];
	var chat, crystal, reserved, flipped;

	function restoreChat() {
		// Panorama stores both horizontal margins in one composite property.
		if (reserved && chat && chat.IsValid()) chat.ClearPropertyFromCode("margin");
		chat = crystal = null;
		reserved = 0;
	}

	function fitChat() {
		if (!chat || !crystal) return;
		if (!chat.IsValid() || !crystal.IsValid() || !hud.IsValid()) return restoreChat();
		if (!(crystal.actuallayoutwidth > 0 && crystal.actualuiscale_x > 0)) return;
		var width = Math.ceil(crystal.actuallayoutwidth / crystal.actualuiscale_x) + 24;
		var left = hud.BHasClass("HUDFlipped");
		if (reserved === width && flipped === left) return;
		if (reserved) chat.ClearPropertyFromCode("margin");
		chat.style[left ? "marginLeft" : "marginRight"] = width + "px";
		reserved = width;
		flipped = left;
	}

	cfg.OnCrystalShopChanged = function (open) {
		restoreChat();
		if (!container.IsValid()) return;
		container.SetHasClass("WzCrystalShopOpen", open);
		if (!open || !hud || !hud.IsValid()) return;
		chat = hud.FindChildTraverse("HudChat");
		if (!chat || typeof chat.ClearPropertyFromCode !== "function") return;
		crystal = container.FindChildTraverse("CrystalShop");
		fitChat();
	};
	cfg.OnCrystalShopChanged(cfg.IsWindowOpen("crystal_shop"));

	function override(panel, name, value) {
		if (!panel) return;
		panel.style[name] = value;
		overrides.push({ panel: panel, name: name });
	}

	function detached(item) {
		return !item.panel.IsValid();
	}

	function restoreShop() {
		overrides.forEach(function (item) {
			if (item.panel.IsValid()) item.panel.ClearPropertyFromCode(item.name);
		});
		titles.forEach(function (item) {
			if (item.panel.IsValid() && item.panel.text === item.label) item.panel.text = item.previous;
		});
		overrides = [];
		titles = [];
	}

	// Only alter a recognized four-group armament grid in the new-player guide.
	// Leave the actual shop rows, input, item tooltips and order validation to Dota.
	function showArmaments() {
		var basic = shop.FindChildTraverse("GridBasicItems");
		var category = shop.FindChildTraverse("GridBasicItemsCategory");
		var guide = shop.FindChildTraverse("GridNewShopCategory");
		if (!basic || !category || !guide || basic.GetParent() !== category ||
			typeof category.ClearPropertyFromCode !== "function") return;
		var rows = basic.Children();
		var types = {
			item_armament_14: "#WzOffensePassive", item_armament_34: "#WzOffenseActive",
			item_armament_28: "#WzDefenseActive", item_armament_23: "#WzDefensePassive"
		};
		var groups = [];
		for (var i = 0; i < rows.length; i++) {
			var items = rows[i].FindChildTraverse("ShopItemsContainer");
			if (!items || !items.GetChildCount()) continue;
			var icon = items.GetChild(0).FindChildTraverse("ItemImage");
			if (!icon || !types[icon.itemname]) return;
			groups.push({ row: rows[i], title: types[icon.itemname] });
			delete types[icon.itemname];
		}
		if (groups.length !== 4) return;
		groups.forEach(function (group) {
			override(group.row, "visibility", "visible");
			var title = group.row.FindChildTraverse("ShopItemsHeader");
			if (!title) return;
			var label = $.Localize(group.title);
			titles.push({ panel: title, previous: title.text, label: label });
			title.text = label;
		});
		override(category, "opacity", "1");
		["GridNewShopCategory", "GridUpgradesCategory", "GridNeutralsCategory", "GridShopHeaders",
			"NewPlayerShopConsumables", "PopularItems", "PinnedItems"].forEach(function (id) {
			override(shop.FindChildTraverse(id), "visibility", "collapse");
		});
		// Let the grid determine its height, including localized headers and wrapped rows.
		override(shop.FindChildTraverse("MainShopContentsVersionContainer"), "height", "fit-children");
		override(shop.FindChildTraverse("HeightLimiter"), "height", "fit-children");
	}

	function discover() {
		if (retries >= 5) return false;
		if (retryDelay > 0) { retryDelay--; return false; }
		retryDelay = retries++;
		return true;
	}

	// Some clients lack a shop-closed event. Sample cached panels and allow
	// at most five discovery attempts after opening, rebuilding or switching modes.
	function sync() {
		task = undefined;
		if (!container.IsValid() || Game.GetState() >= DOTA_GameState.DOTA_GAMERULES_STATE_POST_GAME) {
			restoreShop();
			restoreChat();
			stopWatching();
			stopWatching = null;
			return;
		}
		fitChat();
		var shown = !!(graph && graph.IsValid() && graph.visible);
		if (shown !== lastGraph) {
			container.SetHasClass("WzNetGraph", shown);
			lastGraph = shown;
		}
		var open = typeof Game.IsShopOpen === "function" && Game.IsShopOpen();
		if (open !== lastOpen) {
			lastOpen = open;
			container.SetHasClass("WzNativeShopOpen", open);
			if (open) cfg.CloseWindow("crystal_shop");
		}
		if (shop && !shop.IsValid()) {
			shop = null;
			lastMode = false;
			restoreShop();
			retries = retryDelay = 0;
		}
		if (!open) {
			shop = null;
			retries = retryDelay = 0;
		}
		if (open && !shop && discover()) {
			if (!hud || !hud.IsValid()) hud = cfg.GetNativeHud && cfg.GetNativeHud(context);
			shop = hud && hud.IsValid() && hud.FindChildTraverse("shop");
		}
		var guide = !!(open && shop && shop.IsValid() && shop.BHasClass("NewHeroShop") && !shop.BHasClass("ShopV2"));
		// The native shop can rebuild just the rows while keeping its root and mode.
		if (guide !== lastMode || overrides.some(detached) || titles.some(detached)) {
			lastMode = guide;
			restoreShop();
			retries = retryDelay = 0;
		}
		// The root may open a few frames before its contents are populated.
		if (guide && !overrides.length && discover()) showArmaments();
		task = $.Schedule(0.2, sync);
	}
	context.disposeNative = function () {
		if (stopWatching) stopWatching();
		if (task !== undefined) $.CancelScheduled(task);
		restoreShop();
		restoreChat();
	};
	sync();
})();
