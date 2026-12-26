"use strict";

(function () {
	var cfg = GameUI.CustomUIConfig();
	var button = $("#PlayerToolsButton");
	var panel = $("#PlayerTools");
	var damage = $("#ShowRealDamageToggle");
	var host = $.GetContextPanel();
	if (host.stopWatching) host.stopWatching();
	if (panel.ClearPropertyFromCode) panel.ClearPropertyFromCode("visibility");

	function display(open) {
		panel.SetHasClass("Open", open);
		button.SetHasClass("Selected", open);
	}

	cfg.RegisterWindow("player_tools", function () { display(true); }, function () { display(false); });
	display(cfg.IsWindowOpen("player_tools"));
	host.stopWatching = cfg.WatchLocalPlayer(function (player) {
		button.visible = player >= 0;
		if (!button.visible) cfg.CloseWindow("player_tools");
	});
	button.SetPanelEvent("onactivate", function () {
		if (!cfg.IsLocalObserver()) cfg.ToggleWindow("player_tools");
	});
	$("#CloseSettings").SetPanelEvent("onactivate", function () { cfg.CloseWindow("player_tools"); });
	damage.SetPanelEvent("onselect", function () {
		if (cfg.IsLocalObserver()) return;
		GameEvents.SendCustomGameEventToServer("update_player_settings", { show_damage_message: 1 });
	});
	damage.SetPanelEvent("ondeselect", function () {
		if (cfg.IsLocalObserver()) return;
		GameEvents.SendCustomGameEventToServer("update_player_settings", { show_damage_message: 0 });
	});
})();
