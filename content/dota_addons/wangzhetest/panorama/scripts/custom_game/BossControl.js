"use strict";

(function () {
	var button = $("#BossControlButton");
	var me = Players.GetLocalPlayer();
	var cfg = GameUI.CustomUIConfig();
	var bindings = cfg.BindHud($.GetContextPanel());
	var owner = cfg.bossController === undefined ? -1 : cfg.bossController;
	var hovering = false;

	function show() {
		hovering = true;
		var name = owner < 0 ? "—" : (Players.GetPlayerName(owner) || "—");
		var text = $.Localize("#BossControler") + "  " + name.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
		$.DispatchEvent("DOTAShowTitleTextTooltip", button, $.Localize("#GetBossControl"), text);
	}

	function ready(meta) {
		button.enabled = !!meta && meta.bossbool === 1;
	}

	button.visible = !cfg.IsLocalObserver();
	if (!button.visible) return;
	button.SetHasClass("Selected", owner === me);
	ready(CustomNetTables.GetTableValue("scoreboard", "meta"));
	bindings.table("scoreboard", function (_, key, meta) {
		if (key === "meta") ready(meta);
	});
	button.SetPanelEvent("onmouseover", show);
	button.SetPanelEvent("onmouseout", function () {
		hovering = false;
		$.DispatchEvent("DOTAHideTitleTextTooltip", button);
	});
	button.SetPanelEvent("onactivate", function () {
		if (!button.enabled) return;
		cfg.CloseAllWindows();
		GameEvents.SendCustomGameEventToServer("set_boss_controllable", {});
	});
	bindings.event("updatebosscontrollable", function (data) {
		if (!button.visible || Players.GetTeam(me) !== data.team) return;
		owner = cfg.bossController = data.player;
		button.SetHasClass("Selected", owner === me);
		if (hovering) show();
	});
})();
