"use strict";

(function()
{
	var waiting = $("#ScoreWaiting");
	var teams = [null, $("#Team1"), $("#Team2")];
	var containers = [null, $("#Team1Rows"), $("#Team2Rows")];
	var rows = [];
	var entries = [];
	var reveal = false;

	// Positions 1–4 and 5–8 are the two server-assigned sides, independent of player IDs.
	function sideOf(position)
	{
		return position <= 4 ? 1 : 2;
	}

	function bindRow(panel)
	{
		if (!panel.FindChildTraverse("BoardIdentity") || !panel.FindChildTraverse("CommanderImage")) return null;
		var row = {
			panel: panel,
			player: BindBoardPlayer(panel),
			income: panel.FindChildTraverse("Income"),
			workers: panel.FindChildTraverse("Workers"),
			tech: panel.FindChildTraverse("Tech"),
			score: panel.FindChildTraverse("Score"),
			gear: panel.FindChildTraverse("Armaments")
		};
		return row.income && row.workers && row.tech && row.score && row.gear ? row : null;
	}

	function createRow(position)
	{
		var side = sideOf(position);
		var parent = containers[side];
		var id = "ScoreSlot" + position;
		var panel = parent.FindChild(id) || $.CreatePanel("Panel", parent, id);
		if (!panel) return null;
		panel.visible = false;
		if (panel.BLoadLayoutSnippet("ScoreLine") === false) return null;
		var row = bindRow(panel);
		if (!row) return null;
		// A reconnect can deliver a lower-numbered slot after its teammates.
		for (var next = position + 1; next <= side * 4; next++)
		{
			if (!rows[next]) continue;
			parent.MoveChildBefore(panel, rows[next].panel);
			break;
		}
		return row;
	}

	function refresh(changed)
	{
		var localID = Players.GetLocalPlayer();
		var allVisible = reveal || Players.IsSpectator(localID);
		var ownSide = 0;
		var counts = [0, 0, 0];
		for (var pos = 1; pos <= 8; pos++)
		{
			if (!entries[pos]) continue;
			// A missing snippet must not block the other team or recreate panels on every update.
			if (rows[pos] === undefined || (!changed && !rows[pos])) rows[pos] = createRow(pos);
			if (rows[pos]) counts[sideOf(pos)]++;
			if (Number(entries[pos].playerid) === localID) ownSide = sideOf(pos);
		}
		waiting.visible = counts[1] + counts[2] === 0;
		for (var side = 1; side <= 2; side++)
		{
			teams[side].visible = counts[side] > 0;
			teams[side].SetHasClass("StatsHidden", !allVisible && side !== ownSide);
		}
		for (var i = 1; i <= 8; i++)
		{
			var data = entries[i];
			var row = rows[i];
			if (!data)
			{
				if (row) row.panel.visible = false;
				continue;
			}
			var allowed = allVisible || ownSide === sideOf(i);
			if (!row || (changed && changed !== i && row.allowed === allowed)) continue;
			var pid = Number(data.playerid);
			row.panel.visible = true;
			row.panel.SetHasClass("BoardLocal", pid === localID);
			row.player(pid, data.ranking_level, data.ranking_appellation);
			row.allowed = allowed;
			row.income.text = allowed ? data.income : "";
			row.workers.text = allowed ? data.woker : "";
			row.tech.text = allowed ? data.tech : "";
			row.score.text = allowed ? data.score : "";
			row.gear.text = allowed ? data.armaments : "";
		}
	}

	function changed(tableName, key, data)
	{
		if (key === "meta")
		{
			var next = !!data && Number(data.showtoother) === 1;
			if (next !== reveal)
			{
				reveal = next;
				refresh();
			}
			return;
		}
		var pos = Number(data && data.position || key.slice(4));
		if (!(pos >= 1 && pos <= 8)) return;
		entries[pos] = data && data.playerid != null ? data : null;
		refresh(pos);
	}

	function readSnapshot()
	{
		entries = [];
		reveal = false;
		var snapshot = CustomNetTables.GetAllTableValues("scoreboard") || [];
		for (var i = 0; i < snapshot.length; i++)
		{
			var data = snapshot[i].value;
			if (!data) continue;
			if (snapshot[i].key === "meta") reveal = Number(data.showtoother) === 1;
			else if (data.position && data.playerid != null) entries[data.position] = data;
		}
		refresh();
	}

	// A script reload can leave panels for players no longer in the snapshot.
	for (var slot = 1; slot <= 8; slot++)
	{
		var previous = containers[sideOf(slot)].FindChild("ScoreSlot" + slot);
		if (previous) rows[slot] = bindRow(previous);
	}
	RegisterBoardWindow("flyout_scoreboard", $("#FlyoutScoreboardPanel"), $("#PlayerStates"),
		$("#ScoreClose"), "scoreboard", readSnapshot, changed);
})();
