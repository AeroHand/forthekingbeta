"use strict";

(function () {
	var button = $("#BossControlButton");
	var cfg = GameUI.CustomUIConfig();
	var host = $.GetContextPanel();
	// Earlier Tools layouts registered the table on the replaceable button.
	if (host.stopWatching) { host.stopWatching(); host.stopWatching = undefined; }
	if (button && button.disposeHud) { button.disposeHud(); button.disposeHud = undefined; }
	var stopWatching;
	var playerBindings = {};
	var bindings = cfg.BindHud(host, function () {
		if (stopWatching) stopWatching();
		if (playerBindings.disposeHud) playerBindings.disposeHud();
	});
	if (!button) return;
	var owners = cfg.bossControllers || (cfg.bossControllers = {});
	// Earlier Tools layouts cached just the owner ID, without the team.
	if (cfg.bossController >= 0) {
		var oldTeam = cfg.bossControllerTeam || Players.GetTeam(cfg.bossController);
		if (owners[oldTeam] === undefined) owners[oldTeam] = cfg.bossController;
	}
	var owner = -1;
	var hovering = false;

	function show() {
		hovering = true;
		var name = owner < 0 ? "—" : (Players.GetPlayerName(owner) || "—");
		var text = $.Localize("#BossControler") + "  " + cfg.EscapePlayerName(name);
		$.DispatchEvent("DOTAShowTitleTextTooltip", button, $.Localize("#GetBossControl"), text);
	}

	function ready(meta) {
		if (button.IsValid()) button.enabled = !!meta && meta.bossbool === 1;
	}

	function display(me, team) {
		if (!button.IsValid()) return;
		owner = owners[team] === undefined ? -1 : owners[team];
		button.SetHasClass("Selected", owner === me);
		if (hovering) show();
	}

	// The single reconnect event can arrive before the local player ID.
	bindings.event("updatebosscontrollable", function (data) {
		owners[data.team] = data.player;
		var me = Players.GetLocalPlayer();
		if (!cfg.IsLocalObserver() && Players.GetTeam(me) === data.team) display(me, data.team);
	});
	stopWatching = cfg.WatchLocalPlayer(function (me, team) {
		var active = cfg.BindHud(playerBindings);
		if (!button.IsValid()) return;
		button.visible = me >= 0;
		if (!button.visible) return;
		display(me, team);
		ready(CustomNetTables.GetTableValue("scoreboard", "meta"));
		active.table("scoreboard", function (_, key, meta) {
			if (key === "meta") ready(meta);
		});
	});
	button.SetPanelEvent("onmouseover", show);
	button.SetPanelEvent("onmouseout", function () {
		hovering = false;
		$.DispatchEvent("DOTAHideTitleTextTooltip", button);
	});
	button.SetPanelEvent("onactivate", function () {
		if (!button.IsValid() || !button.enabled || !button.visible || cfg.IsLocalObserver()) return;
		cfg.CloseAllWindows();
		GameEvents.SendCustomGameEventToServer("set_boss_controllable", {});
	});
})();
