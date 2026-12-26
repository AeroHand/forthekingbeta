"use strict";

// Dota's dummy foundation has an effects-only model and no usable portrait.
// Keep the native portrait, attribute overlays and all their hit targets in place.
function BindFoundationPortrait(host, cfg, bindings) {
	// A Tools layout reload replaces the source image, even when the old one was moved outside the layout.
	var previous = cfg.foundationPortrait;
	var image = host.FindChildTraverse("WzFoundation") || previous;
	if (previous && previous !== image && previous.IsValid()) {
		previous.visible = false;
		previous.DeleteAsync(0);
	}
	cfg.foundationPortrait = image;
	var attached = false;
	var task;
	var disposed = false;

	function update() {
		task = undefined;
		if (disposed || !host.IsValid() || !image || !image.IsValid()) return;
		var unit = Players.GetLocalPlayerPortraitUnit();
		var show = Game.GetState() < DOTA_GameState.DOTA_GAMERULES_STATE_POST_GAME &&
			Entities.IsValidEntity(unit) && Entities.GetUnitName(unit) === "npc_dummy_build_base";
		if (show && !attached) {
			var hud = cfg.GetNativeHud && cfg.GetNativeHud(host);
			var lower = hud && hud.FindChildTraverse("lower_hud");
			var box = lower && lower.FindChildTraverse("PortraitContainer");
			var portrait = box && box.FindChild("portraitHUD");
			if (!portrait || typeof box.MoveChildAfter !== "function" || typeof image.SetParent !== "function") return;
			image.SetParent(box);
			image.style.width = "100%";
			image.style.height = "100%";
			image.style.zIndex = "3";
			box.MoveChildAfter(image, portrait);
			attached = true;
		}
		if (image.visible !== show) image.visible = show;
	}

	function queue() {
		if (task === undefined) task = $.Schedule(0, update);
	}

	bindings.event("dota_player_update_selected_unit", queue);
	bindings.event("dota_player_update_query_unit", queue);
	bindings.event("game_rules_state_change", queue);
	update();
	return function () {
		disposed = true;
		if (task !== undefined) $.CancelScheduled(task);
		if (image && image.IsValid()) image.visible = false;
	};
}
