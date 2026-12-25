var PlayerPanels = [];

function OnClickRankboardButton()
{
	$.GetContextPanel().SetHasClass("show_rank_board", ! $.GetContextPanel().BHasClass("show_rank_board"));
	if ($.GetContextPanel().BHasClass("show_rank_board"))
	{
		$("#PlayersRank").SetFocus();
		RefreshRankboard();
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
		var PlayerPanel = $.CreatePanel("Panel", $("#PlayersRank"), "top_"+(i+1));
		PlayerPanel.BLoadLayoutSnippet("PlayerRank");
		PlayerPanels.push(PlayerPanel);
	}
	RefreshRankboard();
})();