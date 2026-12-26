"use strict";

var PlayerPanels = [];

function OpenRankboard()
{
	$.GetContextPanel().SetHasClass("show_rank_board", true);
	$("#PlayersRank").SetFocus();
	RefreshRankboard();
}

function CloseRankboard()
{
	$.GetContextPanel().SetHasClass("show_rank_board", false);
}

function OnClickRankboardButton()
{
	var cfg = GameUI.CustomUIConfig();
	if (cfg && typeof cfg.ToggleWindow === "function")
	{
		cfg.ToggleWindow("rank_board", OpenRankboard, CloseRankboard);
	}
	else if ($.GetContextPanel().BHasClass("show_rank_board"))
	{
		CloseRankboard();
	}
	else
	{
		OpenRankboard();
	}
}

function RefreshRankboard()
{
	// $.AsyncWebRequest was removed in modern Dota 2 Panorama and the legacy dota2rpg.com endpoint is offline.
	return;
}

(function()
{
	for (var i = 0; i < 50; i++)
	{
		var PlayerPanel = $.CreatePanel("Panel", $("#PlayersRank"), "top_" + (i + 1));
		PlayerPanel.BLoadLayoutSnippet("PlayerRank");
		PlayerPanels.push(PlayerPanel);
	}
	var cfg = GameUI.CustomUIConfig();
	if (cfg && typeof cfg.RegisterWindow === "function")
	{
		cfg.RegisterWindow("rank_board", OpenRankboard, CloseRankboard);
	}
	RefreshRankboard();
})();
