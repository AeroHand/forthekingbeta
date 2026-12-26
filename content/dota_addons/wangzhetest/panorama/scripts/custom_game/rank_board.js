"use strict";

(function()
{
	var personal = $("#PersonalRank");
	var place = $("#LadderPlace");
	var points = $("#LadderPoints");
	var score = $("#LadderValue");
	var setPlayer = BindBoardPlayer(personal);
	var pid;

	// Global ladder HTTP is disabled. The only possible live rank is the local
	// player's server-issued value; a zero default does not represent a placing.
	function update(data)
	{
		var rank = data && Number(data.ranking_rank);
		var hasRank = !!setPlayer && rank > 0 && !GameUI.CustomUIConfig().IsLocalObserver();
		personal.visible = hasRank;
		if (!hasRank) return;
		personal.SetHasClass("Podium", rank <= 3);
		place.text = rank;
		points.visible = data.ranking_score != null;
		if (data.ranking_score != null) score.text = data.ranking_score;
		setPlayer(pid, data.ranking_level, data.ranking_appellation);
	}

	function readSnapshot()
	{
		pid = Players.GetLocalPlayer();
		update(CustomNetTables.GetTableValue("player_state", "p_" + pid));
	}

	function changed(tableName, key, data)
	{
		if (key === "p_" + pid) update(data);
	}

	$("#OpenPlayerStats").SetPanelEvent("onactivate", function()
	{
		GameUI.CustomUIConfig().OpenWindow("flyout_scoreboard");
	});
	RegisterBoardWindow("rank_board", $("#RankboardButton"), $("#Rankboard"),
		$("#RankClose"), "player_state", readSnapshot, changed);
})();
