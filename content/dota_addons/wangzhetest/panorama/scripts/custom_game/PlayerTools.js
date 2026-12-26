"use strict";

(function () {
	var cfg = GameUI.CustomUIConfig();
	var button = $("#PlayerToolsButton");
	var panel = $("#PlayerTools");
	var damage = $("#ShowRealDamageToggle");
	if (cfg.IsLocalObserver()) {
		button.visible = false;
		panel.visible = false;
		return;
	}

	function display(open) {
		panel.SetHasClass("Open", open);
		button.SetHasClass("Selected", open);
	}

	cfg.RegisterWindow("player_tools", function () { display(true); }, function () { display(false); });
	display(cfg.IsWindowOpen("player_tools"));
	button.SetPanelEvent("onactivate", function () { cfg.ToggleWindow("player_tools"); });
	$("#CloseSettings").SetPanelEvent("onactivate", function () { cfg.CloseWindow("player_tools"); });
	damage.SetPanelEvent("onselect", function () {
		GameEvents.SendCustomGameEventToServer("update_player_settings", { show_damage_message: 1 });
	});
	damage.SetPanelEvent("ondeselect", function () {
		GameEvents.SendCustomGameEventToServer("update_player_settings", { show_damage_message: 0 });
	});
})();
