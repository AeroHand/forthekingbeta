"use strict";

(function () {
	var clock = $("#WaveClock");
	var number = $("#RoundNumber");
	var digits = $("#RoundProgressBarTime");
	var progress = $("#RoundProgressBarOverlay");
	var state, task, last, fraction;
	var phase = $("#Round");
	var pregame = DOTA_GameState.DOTA_GAMERULES_STATE_PRE_GAME;
	function prepare() {
		task = undefined;
		if (state || !Game.GameStateIs(pregame)) return;
		if (last === undefined) {
			phase.text = $.Localize("#WzPrepare");
			number.visible = false;
		}
		var remaining = Math.ceil(Math.max(0, -Game.GetDOTATime(false, true)));
		if (last !== remaining) display(remaining);
		task = $.Schedule(0.25, prepare);
	}

	function display(remaining) {
		digits.text = Math.floor(remaining / 60) + ":" + ("0" + (remaining % 60)).slice(-2);
		clock.SetHasClass("Urgent", remaining <= 5);
		last = remaining;
	}

	function tick() {
		task = undefined;
		if (!state || Game.GetState() >= DOTA_GameState.DOTA_GAMERULES_STATE_POST_GAME) return;
		var elapsed = Math.min(state.period, Math.max(0, Game.GetGameTime() - state.start_time));
		var remaining = Math.ceil(state.period - elapsed);
		if (last !== remaining) display(remaining);
		var width = (elapsed * 100 / state.period).toFixed(1);
		if (fraction !== width) {
			progress.style.width = width + "%";
			fraction = width;
		}
		if (remaining > 0) task = $.Schedule(0.2, tick);
	}

	function apply(data) {
		if (!data || !(data.period > 0)) return;
		if (!state) {
			phase.text = $.Localize("#Round");
			number.visible = true;
		}
		state = data;
		number.text = data.round;
		if (task !== undefined) $.CancelScheduled(task);
		tick();
	}

	clock.SetPanelEvent("onmouseover", function () {
		if (!state) return;
		var elapsed = Math.min(state.period, Math.max(0, Math.floor(Game.GetGameTime() - state.start_time)));
		$.DispatchEvent("DOTAShowTextTooltip", clock, $.Localize("#QuestTimer") + " " + elapsed + " / " + state.period);
	});
	clock.SetPanelEvent("onmouseout", function () { $.DispatchEvent("DOTAHideTextTooltip", clock); });
	var bindings = GameUI.CustomUIConfig().BindHud($.GetContextPanel(), function () {
		if (task !== undefined) $.CancelScheduled(task);
	});
	bindings.table("round_state", function (_, key, data) {
		if (key === "current") apply(data);
	});
	bindings.event("game_rules_state_change", function () {
		if (Game.GameStateIs(pregame) && !state) {
			if (task !== undefined) $.CancelScheduled(task);
			prepare();
		}
	});
	prepare();
	apply(CustomNetTables.GetTableValue("round_state", "current"));
})();
