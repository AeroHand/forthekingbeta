"use strict";

(function()
{
	var cfg = GameUI.CustomUIConfig();
	var windowPanel = $("#EndScreenWindow");
	var victory = $("#EndScreenVictory");
	var results = $("#MatchResults");
	var unavailable = $("#NoResults");
	var teams = [null, $("#Team1"), $("#Team2")];
	var good = DOTATeam_t.DOTA_TEAM_GOODGUYS;
	var bad = DOTATeam_t.DOTA_TEAM_BADGUYS;
	var received = false;
	var fallback;
	var voice;
	var columns = ["KingShare", "DamageFill", "BreakReward", "Kills", "Troops", "TotalGold",
		"Crystals", "BonusIncome", "Armaments", "Stars", "Star1", "Star2", "Star3", "Star4", "Star5",
		"MVP", "MatchPoints"];

	function restoreCaptions()
	{
		if (voice && voice.IsValid()) voice.ClearPropertyFromCode("margin");
		voice = null;
	}

	// The native caption stack normally ends above the inventory, over the results column.
	function placeCaptions()
	{
		var hud = cfg.GetNativeHud && cfg.GetNativeHud(windowPanel);
		var panel = hud && hud.FindChild("VoiceChat");
		if (!panel || !panel.FindChildTraverse("Captions") || !panel.ClearPropertyFromCode) return;
		voice = panel;
		voice.style.marginBottom = "10px";
		$("#CloseButton").SetPanelEvent("onactivate", function()
		{
			restoreCaptions();
			Game.FinishGame();
		});
	}

	function cancelFallback()
	{
		if (fallback !== undefined) $.CancelScheduled(fallback);
		fallback = undefined;
	}

	function resultRow(side, slot)
	{
		var id = "ResultSlot" + side + "_" + slot;
		var row = teams[side].FindChild(id);
		if (!row) row = $.CreatePanel("Panel", teams[side], id);
		if (!row) return null;
		if (row.retryLayout || !row.FindChildTraverse("BoardIdentity"))
		{
			row.visible = false;
			if (row.retryLayout) row.RemoveAndDeleteChildren();
			row.retryLayout = true;
			if (row.BLoadLayout("file://{resources}/layout/custom_game/end_screen_player.xml", false, false) === false)
				return null;
		}
		var cells = cfg.FindControls(row, columns);
		var player = cells && BindBoardPlayer(row);
		row.retryLayout = !player;
		if (!player) { row.visible = false; return null; }
		return { panel: row, cells: cells, player: player };
	}

	function showWinner()
	{
		var winner = Game.GetGameWinner();
		if (winner !== good && winner !== bad) return false;
		windowPanel.SetHasClass("DireVictory", winner === bad);
		victory.SetDialogVariable("team", $.Localize(winner === good ? "#Team1Name" : "#Team2Name"));
		victory.text = $.Localize("#WzTeamWins", victory);
		return true;
	}

	function showRow(row, data, i, count, side, ranked)
	{
		var panel = row.panel;
		function field(key) { return data[key] && data[key][i]; }
		function cell(id) { return row.cells[id]; }
		function number(id, key)
		{
			var value = field(key);
			cell(id).text = value == null ? "—" : value;
		}

		var pid = Number(field("playerid"));
		var localID = Players.GetLocalPlayer();
		panel.SetHasClass("BoardLocal", pid === localID);
		panel.SetHasClass("DireRow", side === 2);
		panel.SetHasClass("Ranked", ranked);
		row.player(pid, field("rankinglevel"), field("rankingappellation"), field("steamid"));

		var teamDamage = Number(side === 1 ? data.damagetoking1 : data.damagetoking2);
		var share = teamDamage === 0 ? 0 : Math.round(Number(field("damagetoking")) / teamDamage * 100);
		cell("KingShare").text = isFinite(share) ? share + "%" : "—";
		cell("DamageFill").style.width = (isFinite(share) ? Math.max(0, Math.min(100, share)) : 0) + "%";
		number("BreakReward", "breakgold");
		number("Kills", "killcount");
		number("Troops", "score");
		number("TotalGold", "gold");
		number("Crystals", "lumber");
		number("BonusIncome", "income");
		number("Armaments", "armaments");

		// One star per 5 × player count, with the winning MVP specified by the server.
		var rating = Number(field("mvp"));
		cell("Stars").visible = isFinite(rating) && rating >= 0;
		for (var star = 1; star <= 5; star++)
			cell("Star" + star).SetHasClass("Earned", rating >= star * 5 * count);
		cell("MVP").visible = Number(data.mvpplayerposition) === Number(field("playerposition"));

		var points = cell("MatchPoints");
		points.text = "";
		if (!ranked) return;
		var delta = Number(field("rankingaddscore"));
		if (!isFinite(delta))
		{
			points.text = "—";
			return;
		}
		var change = (delta >= 0 ? "+" : "") + delta;
		var showTotal = pid === localID || Players.IsSpectator(localID);
		points.text = showTotal && field("rankingscore") != null ? field("rankingscore") + " (" + change + ")" : change;
		points.SetHasClass("PointsGained", delta > 0);
		points.SetHasClass("PointsLost", delta < 0);
	}

	function render(data)
	{
		if (!windowPanel.IsValid() || !data) return;
		received = true;
		if (showWinner()) cancelFallback();
		var ranked = data.rank_mode === true || data.rank_mode === "true" || Number(data.rank_mode) === 1;
		var count = Math.min(8, Number(data.playercount) || 0);
		var used = [0, 0, 0];
		windowPanel.SetHasClass("Ranked", ranked);
		for (var i = 1; i <= count; i++)
		{
			var team = Number(data.team && data.team[i]);
			if ((team !== good && team !== bad) || !data.playerid || data.playerid[i] == null) continue;
			var side = team === good ? 1 : 2;
			if (used[side] >= 4) continue;
			var row = resultRow(side, used[side] + 1);
			if (!row) continue;
			showRow(row, data, i, count, side, ranked);
			row.panel.visible = true;
			used[side]++;
		}
		for (var sideID = 1; sideID <= 2; sideID++)
		{
			teams[sideID].visible = used[sideID] > 0;
			for (var slot = used[sideID] + 1; slot <= 4; slot++)
			{
				var extra = teams[sideID].FindChild("ResultSlot" + sideID + "_" + slot);
				if (extra) extra.visible = false;
			}
		}
		results.visible = used[1] + used[2] > 0;
		unavailable.visible = used[1] + used[2] === 0;
	}

	// The manifest may deliver cached results synchronously, before any row loads.
	cfg.BindHud(windowPanel, function()
	{
		cancelFallback();
		restoreCaptions();
	});
	results.visible = false;
	unavailable.visible = false;
	windowPanel.SetHasClass("Ready", true);
	fallback = $.Schedule(0.45, function()
	{
		fallback = undefined;
		if (!windowPanel.IsValid()) return;
		showWinner();
		if (!received) unavailable.visible = true;
	});
	cfg.RegisterEndScreen(render);
	placeCaptions();
})();
