"use strict";

(function () {
	var panel = $("#BossHealthBarPanel");
	var rows = {};
	var meta;
	var timer;
	var cfg = GameUI.CustomUIConfig();
	var stopWatching;
	var sides = [makeSide(1, DOTATeam_t.DOTA_TEAM_GOODGUYS), makeSide(2, DOTATeam_t.DOTA_TEAM_BADGUYS)];

	function safeName(id) {
		return GameUI.CustomUIConfig().EscapePlayerName(Players.GetPlayerName(id));
	}

	function makeSide(n, team) {
		var s = {
			team: team, index: n, members: [],
			status: $("#BossHealthBar" + n), hp: $("#BossHealth" + n), trail: $("#Damage" + n),
			value: $("#HealthValue" + n), lives: $("#LifeCount" + n), level: $("#LevelNumber" + n),
			icon: $("#StrengthIcon" + n), score: $("#TeamScore" + n), levelHit: $("#BossLevel" + n), scoreHit: $("#TeamAllScore" + n)
		};
		s.scoreHit.SetPanelEvent("onmouseover", function () {
			var lines = [$.Localize("#WzEnemyLocked")];
			if (s.score.visible) {
				lines[0] = $.Localize("#AllScore") + "  " + s.total;
				s.members.forEach(function (r) { lines.push(safeName(r.playerid) + "  " + r.score); });
			}
			$.DispatchEvent("DOTAShowTextTooltip", s.scoreHit, lines.join("<br>"));
		});
		s.scoreHit.SetPanelEvent("onmouseout", function () { $.DispatchEvent("DOTAHideTextTooltip", s.scoreHit); });
		s.levelHit.SetPanelEvent("onmouseover", function () {
			var lines = [$.Localize("#WzShopAttack") + "  " + s.attack, $.Localize("#WzShopHealth") + "  " + s.health,
				$.Localize("#WzShopRegen") + "  " + s.regen];
			if (s.ally) s.members.forEach(function (r) {
				lines.push(safeName(r.playerid) + "  " + [r.adlevel, r.hlevel, r.hrlevel].join(" / "));
			});
			$.DispatchEvent("DOTAShowTitleTextTooltip", s.levelHit, $.Localize("#BossLevel") + "  " + s.upgrades, lines.join("<br>"));
		});
		s.levelHit.SetPanelEvent("onmouseout", function () { $.DispatchEvent("DOTAHideTitleTextTooltip", s.levelHit); });
		return s;
	}

	function readHealth(s) {
		var id = meta["boss" + s.index];
		if (!Entities.IsValidEntity(id)) return;
		var max = Entities.GetMaxHealth(id);
		var current = Entities.GetHealth(id);
		if (max <= 0 || (s.max === max && s.current === current)) return;
		s.max = max;
		s.current = current;
		var fraction = Math.max(0, Math.min(1, current / max));
		s.value.text = current + " / " + max;
		s.hp.style.width = s.trail.style.width = (100 * fraction).toFixed(2) + "%";
		s.status.SetHasClass("Critical", fraction <= 0.25);
	}

	function sample() {
		timer = undefined;
		if (!panel.visible || Game.GetState() >= DOTA_GameState.DOTA_GAMERULES_STATE_POST_GAME) return;
		sides.forEach(readHealth);
		timer = $.Schedule(0.2, sample);
	}

	function refresh() {
		panel.visible = !!meta && meta.bossbool === 1;
		if (!panel.visible) return;
		var localId = Players.GetLocalPlayer();
		var team = cfg.IsLocalObserver() ? -1 : Players.GetTeam(localId);
		sides.forEach(function (s) {
			s.members.length = 0;
			s.total = s.attack = s.health = s.regen = 0;
			for (var key in rows) {
				var row = rows[key];
				if (row.playerteam !== s.team) continue;
				s.members.push(row);
				s.total += row.score;
				s.attack += row.adlevel;
				s.health += row.hlevel;
				s.regen += row.hrlevel;
			}
			s.ally = team === s.team;
			s.icon.visible = s.score.visible = s.ally || meta.showtoother === 1;
			s.score.text = s.score.visible ? String(s.total) : "";
			s.lives.text = "×" + meta["bosslife" + s.index];
			s.upgrades = s.attack + s.health + s.regen;
			s.level.text = $.Localize("#WzUpgrades") + " " + s.upgrades;
		});
		if (timer === undefined) sample();
	}

	function read(key, data) {
		if (key === "meta") { meta = data; return true; }
		var old = rows[key];
		if (!data) { delete rows[key]; return !!old; }
		if (old && old.playerid === data.playerid && old.playerteam === data.playerteam && old.score === data.score &&
			old.adlevel === data.adlevel && old.hlevel === data.hlevel && old.hrlevel === data.hrlevel) return false;
		rows[key] = data;
		return true;
	}

	var bindings = cfg.BindHud($.GetContextPanel(), function () {
		if (stopWatching) stopWatching();
		if (timer !== undefined) $.CancelScheduled(timer);
	});
	(CustomNetTables.GetAllTableValues("scoreboard") || []).forEach(function (entry) { read(entry.key, entry.value); });
	stopWatching = cfg.WatchLocalPlayer(refresh);
	bindings.table("scoreboard", function (_, key, data) {
		if (read(key, data)) refresh();
	});
})();
