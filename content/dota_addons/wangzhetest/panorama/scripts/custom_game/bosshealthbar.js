var bool = false;
var boss1 = -1;
var boss2 = -1;
var lifecount1 = 0;
var lifecount2 = 0;
var playerid = [];
var playercount = 0;
var playerscore = [];
var playeradlevel = [];
var playerhlevel = [];
var playerhrlevel = [];
var playerteam = [];
var showtoenemy = false;
var teamscore1 = "";
var teamscore2 = "";
var bosslevel1 = 0;
var bosslevel2 = 0;
var playerlevel1 = "";
var playerlevel2 = "";

function UpdateTeamScore(team)
{
	var lines = "";
	var score = 0;
	for (var i = 1; i <= playercount; i++)
	{
		var pid = playerid[i];
		if (playerteam[pid] == team)
		{
			score += (playerscore[pid] || 0);
			if (lines !== "") lines += "<br>";
			lines += "<font color='#" + (4294967295 - Players.GetPlayerColor(pid)).toString(16) + "'>" + Players.GetPlayerName(pid) + "</font>:" + (playerscore[pid] || 0);
		}
	}
	if (lines !== "") lines = "<br>" + lines;
	var text = $.Localize("#AllScore") + ":" + score + lines;
	return text.replace(/'/g, "\\'");
}

function UpdateBossLevelForTeam(team)
{
	var total = 0;
	var ad = 0, h = 0, hr = 0;
	for (var i = 1; i <= playercount; i++)
	{
		var pid = playerid[i];
		if (playerteam[pid] == team)
		{
			var pad = playeradlevel[pid] || 0;
			var ph = playerhlevel[pid] || 0;
			var phr = playerhrlevel[pid] || 0;
			ad += pad; h += ph; hr += phr;
			total += pad + ph + phr;
		}
	}
	var text = $.Localize("#BossLevelup_AttackDamage") + "(<font color='white'>Lv." + ad + "</font>);"
		+ $.Localize("#BossLevelup_Health") + "(<font color='white'>Lv." + h + "</font>);"
		+ $.Localize("#BossLevelup_HealthRegen") + "(<font color='white'>Lv." + hr + "</font>)";
	if (playerteam[Players.GetLocalPlayer()] == team)
	{
		for (var i = 1; i <= playercount; i++)
		{
			var pid = playerid[i];
			if (playerteam[pid] == team)
			{
				text += "<br>" + Players.GetPlayerName(pid) + ":"
					+ $.Localize("#BossLevelup_AttackDamage") + "(<font color='white'>" + (playeradlevel[pid] || 0) + "/" + ad + "</font>);"
					+ $.Localize("#BossLevelup_Health") + "(<font color='white'>" + (playerhlevel[pid] || 0) + "/" + h + "</font>);"
					+ $.Localize("#BossLevelup_HealthRegen") + "(<font color='white'>" + (playerhrlevel[pid] || 0) + "/" + hr + "</font>)";
			}
		}
	}
	return { total: total, text: text.replace(/'/g, "\\'") };
}

function GetTeamAllScore(team)
{
	var score = 0;
	for (var i = 1; i <= playercount; i++)
	{
		var pid = playerid[i];
		if (playerteam[pid] == team)
			score += (playerscore[pid] || 0);
	}
	return score;
}

function UpdateBossBarsOnly()
{
	if (!bool) return;
	if (boss1 > 0)
	{
		var max1 = Entities.GetMaxHealth(boss1);
		if (max1 > 0)
		{
			$("#BossHealth1").style.width = ((Entities.GetHealth(boss1) / max1) * 98.0392156862745) + "%";
		}
	}
	if (boss2 > 0)
	{
		var max2 = Entities.GetMaxHealth(boss2);
		if (max2 > 0)
		{
			$("#BossHealth2").style.width = ((Entities.GetHealth(boss2) / max2) * 98.0392156862745) + "%";
		}
	}
}

function UpdateBossHealth()
{
	teamscore1 = UpdateTeamScore(DOTATeam_t.DOTA_TEAM_GOODGUYS);
	teamscore2 = UpdateTeamScore(DOTATeam_t.DOTA_TEAM_BADGUYS);
	var lv1 = UpdateBossLevelForTeam(DOTATeam_t.DOTA_TEAM_GOODGUYS);
	var lv2 = UpdateBossLevelForTeam(DOTATeam_t.DOTA_TEAM_BADGUYS);
	bosslevel1 = lv1.total; playerlevel1 = lv1.text;
	bosslevel2 = lv2.total; playerlevel2 = lv2.text;
	if (bool)
	{
		$("#BossHealthBarPanel").visible = true;
		$("#LifeCount1").text = lifecount1;
		$("#LifeCount2").text = lifecount2;
		$("#LevelNumber1").text = bosslevel1;
		$("#LevelNumber2").text = bosslevel2;
		$("#TeamName1").text = $.Localize("#Team1Name");
		$("#TeamName2").text = $.Localize("#Team2Name");
		$("#TeamScore1").text = "(" + GetTeamAllScore(DOTATeam_t.DOTA_TEAM_GOODGUYS) + ")";
		$("#TeamScore2").text = "(" + GetTeamAllScore(DOTATeam_t.DOTA_TEAM_BADGUYS) + ")";
		var localTeam = playerteam[Players.GetLocalPlayer()];
		$("#TeamScore1").visible = (localTeam == DOTATeam_t.DOTA_TEAM_GOODGUYS || showtoenemy);
		$("#TeamScore2").visible = (localTeam == DOTATeam_t.DOTA_TEAM_BADGUYS || showtoenemy);
		UpdateBossBarsOnly();
	}
	else
	{
		$("#BossHealthBarPanel").visible = false;
	}
}

function TickBossBars()
{
	UpdateBossBarsOnly();
	$.Schedule(0.2, TickBossBars);
}

function TeamAllScore1ShowTooltip()
{
	if (playerteam[Players.GetLocalPlayer()] == DOTATeam_t.DOTA_TEAM_GOODGUYS || showtoenemy)
		$.DispatchEvent("DOTAShowTextTooltip", $("#TeamAllScore1"), teamscore1);
	else
		$.DispatchEvent("DOTAShowTextTooltip", $("#TeamAllScore1"), $.Localize("#ShowToEnemy"));
}
function TeamAllScore1HideTooltip() { $.DispatchEvent("DOTAHideTextTooltip", $("#TeamAllScore1")); }
function TeamAllScore2ShowTooltip()
{
	if (playerteam[Players.GetLocalPlayer()] == DOTATeam_t.DOTA_TEAM_BADGUYS || showtoenemy)
		$.DispatchEvent("DOTAShowTextTooltip", $("#TeamAllScore2"), teamscore2);
	else
		$.DispatchEvent("DOTAShowTextTooltip", $("#TeamAllScore2"), $.Localize("#ShowToEnemy"));
}
function TeamAllScore2HideTooltip() { $.DispatchEvent("DOTAHideTextTooltip", $("#TeamAllScore2")); }
function BossLevel1ShowTooltip()
{
	var s = ($.Localize("#BossLevel") + ":<font color='#fbf365'>Lv." + bosslevel1 + "</font>").replace(/'/g, "\\'");
	$.DispatchEvent("DOTAShowTitleTextTooltip", $("#BossLevel1"), s, playerlevel1);
}
function BossLevel1HideTooltip() { $.DispatchEvent("DOTAHideTitleTextTooltip", $("#BossLevel1")); }
function BossLevel2ShowTooltip()
{
	var s = ($.Localize("#BossLevel") + ":<font color='#c6f0f5'>Lv." + bosslevel2 + "</font>").replace(/'/g, "\\'");
	$.DispatchEvent("DOTAShowTitleTextTooltip", $("#BossLevel2"), s, playerlevel2);
}
function BossLevel2HideTooltip() { $.DispatchEvent("DOTAHideTitleTextTooltip", $("#BossLevel2")); }

function ApplyScoreboardEntry(key, data)
{
	if (!data) return;
	if (key === "meta")
	{
		boss1 = data.boss1 || -1;
		boss2 = data.boss2 || -1;
		lifecount1 = data.bosslife1 || 0;
		lifecount2 = data.bosslife2 || 0;
		bool = (data.bossbool == 1);
		showtoenemy = (data.showtoother == 1);
		return;
	}
	var pid = data.playerid;
	if (pid === undefined || pid === null) return;
	var found = false;
	for (var i = 1; i <= playercount; i++)
	{
		if (playerid[i] == pid)
		{
			found = true;
			break;
		}
	}
	if (!found)
	{
		playercount += 1;
		playerid[playercount] = pid;
	}
	playerscore[pid] = data.score || 0;
	playerteam[pid] = data.playerteam;
	playeradlevel[pid] = data.adlevel || 0;
	playerhlevel[pid] = data.hlevel || 0;
	playerhrlevel[pid] = data.hrlevel || 0;
}

function OnScoreboardChanged(tableName, key, data)
{
	ApplyScoreboardEntry(key, data);
	UpdateBossHealth();
}

(function()
{
	$.GetContextPanel().SetHasClass("Russian", ($.Language()=="russian"));
	var all = CustomNetTables.GetAllTableValues("scoreboard");
	if (all)
	{
		for (var i = 0; i < all.length; i++)
		{
			ApplyScoreboardEntry(all[i].key, all[i].value);
		}
	}
	UpdateBossHealth();
	CustomNetTables.SubscribeNetTableListener("scoreboard", OnScoreboardChanged);
	TickBossBars();
})();
