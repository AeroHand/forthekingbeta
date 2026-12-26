"use strict";

(function () {
	var player = Players.GetLocalPlayer();
	var cfg = GameUI.CustomUIConfig();
	var host = $.GetContextPanel();
	var releasePortrait;
	var bindings = cfg.BindHud(host, function () { if (releasePortrait) releasePortrait(); });
	releasePortrait = BindFoundationPortrait(host, cfg, bindings);
	if (cfg.IsLocalObserver()) return;
	var key = "p_" + player;
	var dock = $("#ResourceDock");
	var rank = $("#CommanderRankWrap");
	var title = $("#RankingAppellation");
	var level = $("#LevelNumber");
	var place = $("#Rank");
	var fallback = $("#FallbackGold");
	var gold = $("#Gold_count");
	var nativeGold;
	var state;
	var fields = {};

	function tooltip(target, heading, body) {
		target.SetPanelEvent("onmouseover", function () {
			if (state) $.DispatchEvent("DOTAShowTitleTextTooltip", target, heading(), body());
		});
		target.SetPanelEvent("onmouseout", function () { $.DispatchEvent("DOTAHideTitleTextTooltip", target); });
	}

	function field(name, token, format) {
		var hit = $("#" + name);
		var value = $("#" + name + "_count");
		fields[name] = { hit: hit, value: value };
		tooltip(hit, function () { return $.Localize(token); }, format || function () { return value.text; });
	}

	function set(name, amount) {
		var f = fields[name];
		if (f.last === amount) return;
		f.value.text = String(amount);
		f.last = amount;
	}

	function bindGold() {
		// Only the shop launcher's child represents the player's spendable gold.
		var hud = cfg.GetNativeHud && cfg.GetNativeHud(dock);
		var shop = hud && hud.FindChildTraverse("ShopButton");
		nativeGold = shop && shop.FindChildTraverse("GoldLabel");
		fallback.visible = !nativeGold;
		place.visible = !!nativeGold;
		if (state) updateGold(state.gold);
	}

	function updateGold(amount) {
		if (nativeGold && !nativeGold.IsValid()) {
			nativeGold = null;
			fallback.visible = true;
			place.visible = false;
		}
		var target = nativeGold || gold;
		if (target.text !== String(amount)) target.text = String(amount);
	}

	function apply(data) {
		if (!data) { dock.RemoveClass("HasState"); state = null; return; }
		var old = state || {};
		state = data;
		if (old.crystal === undefined) dock.AddClass("HasState");
		set("Crystal", data.crystal);
		set("Income", data.income + data.baseincome);
		set("Worker", data.woker);
		set("Tech", data.tech);
		set("Score", data.score);
		if (old.food_count !== data.food_count || old.food_max !== data.food_max) {
			set("Food", data.food_count + "/" + data.food_max);
			fields.Food.hit.SetHasClass("AtCap", data.food_max > 0 && data.food_count >= data.food_max);
		}
		if (old.ranking_level !== data.ranking_level) level.text = "Lv. " + data.ranking_level;
		if (old.ranking_appellation !== data.ranking_appellation) title.text = $.Localize("#ranking_level_appellation_" + data.ranking_appellation);
		if (old.ranking_rank !== data.ranking_rank) place.text = $.Localize("#Ranking_rank") + (data.ranking_rank > 0 ? data.ranking_rank : "—");
		updateGold(data.gold);
	}

	field("Crystal", "#Crystal");
	field("Income", "#Income", function () {
		var panel = fields.Income.hit;
		panel.SetDialogVariableInt("baseincome", state.baseincome);
		panel.SetDialogVariableInt("extraincome", state.income);
		return $.Localize("#Income_Description", panel);
	});
	field("Worker", "#WzWorkers");
	field("Tech", "#WzTech");
	field("Food", "#WzPopulation");
	field("Score", "#WzShopScore");
	tooltip(rank, function () { return level.text + "  " + title.text; }, function () {
		return $.Localize("#Ranking_score") + state.ranking_score + "<br>" + place.text;
	});
	bindGold();
	bindings.event("game_rules_state_change", bindGold);
	bindings.table("player_state", function (_, row, data) {
		if (row === key) apply(data);
	});
	apply(CustomNetTables.GetTableValue("player_state", key));
})();
