var bool = [];
var playerid = [];
var player_income = [];
var player_worker_count = [];
var player_tech = [];
var player_score = [];
var player_armaments = [];
var player_ranking_level = [];
var player_ranking_appellation = [];
var showtoother = false;

function UpdatePlayer()
{
	var localPid = Players.GetLocalPlayer();
	var isSpec = Players.IsSpectator(localPid);
	for (var i = 1; i <= 8; i++)
	{
		var avatarRow = $("#player"+i+"_avatarimageandname");
		if (!avatarRow) continue;
		avatarRow.GetChild(0).steamid = 0;
		avatarRow.GetChild(1).GetChild(0).text = "";
		avatarRow.GetChild(1).GetChild(1).text = "";
		$("#player"+i+"_income").text = "";
		$("#player"+i+"_worker_count").text = "";
		$("#player"+i+"_worker_virgule").text = "";
		$("#player"+i+"_tech").text = "";
		$("#player"+i+"_score").text = "";
		$("#player"+i+"_armaments").text = "";
		if (bool[i])
		{
			var info = Game.GetPlayerInfo(playerid[i]);
			if (info) avatarRow.GetChild(0).steamid = info.player_steamid;
			avatarRow.GetChild(1).GetChild(0).text = Players.GetPlayerName(playerid[i]);
			avatarRow.GetChild(1).GetChild(1).text = $.Localize("#Level")+player_ranking_level[i]+" "+$.Localize("#ranking_level_appellation_"+player_ranking_appellation[i]);
			var sameSide = (localPid == playerid[1] || localPid == playerid[2] || localPid == playerid[3] || localPid == playerid[4]);
			if (i > 4)
			{
				sameSide = (localPid == playerid[5] || localPid == playerid[6] || localPid == playerid[7] || localPid == playerid[8]);
			}
			if (sameSide || isSpec || showtoother)
			{
				$("#player"+i+"_income").text = player_income[i];
				$("#player"+i+"_worker_count").text = player_worker_count[i];
				$("#player"+i+"_worker_virgule").text = "|";
				$("#player"+i+"_tech").text = player_tech[i];
				$("#player"+i+"_score").text = player_score[i];
				$("#player"+i+"_armaments").text = player_armaments[i];
			}
		}
	}
}

function ApplyScoreboardEntry(key, data)
{
	if (!data) return;
	if (key === "meta")
	{
		showtoother = (data.showtoother == 1);
		return;
	}
	var pos = data.position;
	if (!pos || pos < 1 || pos > 8) return;
	playerid[pos] = data.playerid;
	player_income[pos] = data.income;
	player_score[pos] = data.score;
	player_worker_count[pos] = data.woker;
	player_tech[pos] = data.tech;
	player_armaments[pos] = data.armaments;
	player_ranking_level[pos] = data.ranking_level;
	player_ranking_appellation[pos] = data.ranking_appellation;
	bool[pos] = true;
}

function OnScoreboardChanged(tableName, key, data)
{
	ApplyScoreboardEntry(key, data);
	UpdatePlayer();
}

function FlyoutScoreboardButtonShowTooltip()
{
	$.DispatchEvent( "DOTAShowTextTooltip",$("#FlyoutScoreboardPanel"),"#FlyoutScoreboardKey");
}
function FlyoutScoreboardButtonHideTooltip()
{
	$.DispatchEvent( "DOTAHideTextTooltip",$("#FlyoutScoreboardPanel"));
}
function OnFlyoutScoreboardButtonPressed()
{
	$.GetContextPanel().SetHasClass("flyout_scoreboard_visible", true);
}
function OnFlyoutScoreboardButtonReleased()
{
	$.GetContextPanel().SetHasClass("flyout_scoreboard_visible", false);
}
function OnClickFlyoutScoreboardButton()
{
	if ($.GetContextPanel().BHasClass("flyout_scoreboard_visible")) OnFlyoutScoreboardButtonReleased();
	else OnFlyoutScoreboardButtonPressed();
}

(function()
{
	for (var i = 1; i <= 8; i++)
	{
		bool[i] = false;
	}
	var all = CustomNetTables.GetAllTableValues("scoreboard");
	if (all)
	{
		for (var idx = 0; idx < all.length; idx++)
		{
			ApplyScoreboardEntry(all[idx].key, all[idx].value);
		}
	}
	UpdatePlayer();
	$.GetContextPanel().SetHasClass("Russian", ($.Language()=="russian"));
	CustomNetTables.SubscribeNetTableListener("scoreboard", OnScoreboardChanged);
})();
Game.AddCommand( "+FlyoutScoreboard", OnFlyoutScoreboardButtonPressed, "", 0 );
Game.AddCommand( "-FlyoutScoreboard", OnFlyoutScoreboardButtonReleased, "", 0 );
