"use strict";

(function () {
	var button = $("#BossControlButton");
	var cfg = GameUI.CustomUIConfig();
	var host = $.GetContextPanel();
	if (host.stopWatching) host.stopWatching();
	var owner = -1;
	var hovering = false;

	function show() {
		hovering = true;
		var name = owner < 0 ? "—" : (Players.GetPlayerName(owner) || "—");
		var text = $.Localize("#BossControler") + "  " + cfg.EscapePlayerName(name);
		$.DispatchEvent("DOTAShowTitleTextTooltip", button, $.Localize("#GetBossControl"), text);
	}

	function ready(meta) {
		button.enabled = !!meta && meta.bossbool === 1;
	}

	host.stopWatching = cfg.WatchLocalPlayer(function (me, team) {
		var bindings = cfg.BindHud(host);
		button.visible = me >= 0;
		if (!button.visible) return;
		owner = cfg.bossControllerTeam === team ? cfg.bossController : -1;
		button.SetHasClass("Selected", owner === me);
		ready(CustomNetTables.GetTableValue("scoreboard", "meta"));
		bindings.table("scoreboard", function (_, key, meta) {
			if (key === "meta") ready(meta);
		});
		bindings.event("updatebosscontrollable", function (data) {
			if (cfg.IsLocalObserver() || Players.GetTeam(me) !== data.team) return;
			cfg.bossControllerTeam = data.team;
			owner = cfg.bossController = data.player;
			button.SetHasClass("Selected", owner === me);
			if (hovering) show();
		});
	});
	button.SetPanelEvent("onmouseover", show);
	button.SetPanelEvent("onmouseout", function () {
		hovering = false;
		$.DispatchEvent("DOTAHideTitleTextTooltip", button);
	});
	button.SetPanelEvent("onactivate", function () {
		if (!button.enabled || !button.visible || cfg.IsLocalObserver()) return;
		cfg.CloseAllWindows();
		GameEvents.SendCustomGameEventToServer("set_boss_controllable", {});
	});
})();
