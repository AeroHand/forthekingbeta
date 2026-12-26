"use strict";

(function () {
	var root = $.GetContextPanel();
	function syncSetup() {
		root.SetHasClass("TeamSetup", Game.GameStateIs(DOTA_GameState.DOTA_GAMERULES_STATE_CUSTOM_GAME_SETUP));
	}
	syncSetup();
	if (root.setupListener != null) GameEvents.Unsubscribe(root.setupListener);
	root.setupListener = GameEvents.Subscribe("game_rules_state_change", syncSetup);

	$("#Tip").text = $.Localize("#tip_" + (1 + Math.floor(Math.random() * 12)));
})();
