"use strict";

(function () {
	// The top menu, chat, shop button and inventory remain native.
	var disabled = [
		"TOP_HEROES", "TOP_TIMEOFDAY", "TOP_BAR_BACKGROUND", "TOP_BAR_SCORE",
		"FLYOUT_SCOREBOARD", "QUICK_STATS", "FIGHT_RECAP",
		"INVENTORY_PROTECT", "INVENTORY_QUICKBUY", "INVENTORY_COURIER",
		"SHOP_SUGGESTEDITEMS", "ENDGAME"
	];
	disabled.forEach(function (key) {
		var id = DotaDefaultUIElement_t["DOTA_DEFAULT_UI_" + key];
		if (typeof id === "number") GameUI.SetDefaultUIEnabled(id, false);
	});

	GameUI.CustomUIConfig().GetNativeHud = function (panel) {
		for (var i = 0; i < 12 && panel; i++, panel = panel.GetParent()) {
			if (panel.id === "Hud") return panel;
			if (panel.id === "DotaHud") return panel.FindChildTraverse("Hud");
		}
		return null;
	};
})();
