var Ps_Gold = 0;
var Ps_Crystal = 0;
var Ps_BaseIncome = 0;
var Ps_Income = 0;
var Ps_Score = 0;
var Ps_Worker = 0;
var Ps_Tech = 0;
var Ps_Food_count = 0;
var Ps_Food_max = 0;
var Ps_Ranking_level = 1;
var Ps_Ranking_appellation = 1;
var Ps_Ranking_score = 0;
var Ps_Ranking_rank = 0;

function PlayerRandkInfoShowTooltip()
{
	$.DispatchEvent( "DOTAShowTitleTextTooltip",$("#PlayerRandkInfo"),Players.GetPlayerName(Players.GetLocalPlayer()),"<font color=\\'#ffffff\\'>"+$.Localize("#Level")+Ps_Ranking_level+"("+$.Localize("#ranking_level_appellation_"+Ps_Ranking_appellation)+")<br>"+$.Localize("#Ranking_score")+Ps_Ranking_score+"<br>"+$.Localize("#Ranking_rank")+Ps_Ranking_rank);
}
function PlayerRandkInfoHideTooltip()
{
	$.DispatchEvent( "DOTAHideTitleTextTooltip",$("#PlayerRandkInfo"));
}
function MapInfoShowTooltip()
{
	$.DispatchEvent( "DOTAShowTitleTextTooltip",$("#MapInfo_button"),"#MapInfo","#MapInfo_Description");
}
function MapInfoHideTooltip()
{
	$.DispatchEvent( "DOTAHideTitleTextTooltip",$("#MapInfo_button"));
}
function CrystalShowTooltip()
{
	$.DispatchEvent( "DOTAShowTitleTextTooltip",$("#Crystal"),"#Crystal","<font color=\\'#4294f8\\'>"+Ps_Crystal+"</font>");
}
function CrystalHideTooltip()
{
	$.DispatchEvent( "DOTAHideTitleTextTooltip",$("#Crystal"));
}
function IncomeShowTooltip()
{
	var Panel = $("#Income");
	Panel.SetDialogVariableInt( "baseincome", Ps_BaseIncome );
	Panel.SetDialogVariableInt( "extraincome", Ps_Income );
	var str = $.Localize("#Income_Description",Panel);
	str = str.replace(/'/g,"\\'");
	$.DispatchEvent( "DOTAShowTitleTextTooltip",$("#Income"),"#Income",str);
}
function IncomeHideTooltip()
{
	$.DispatchEvent( "DOTAHideTitleTextTooltip",$("#Income"));
}
function ScoreShowTooltip()
{
	$.DispatchEvent( "DOTAShowTitleTextTooltip",$("#Score"),"#Score","<font color=\\'#ff7eac\\'>"+Ps_Score+"</font>");
}
function ScoreHideTooltip()
{
	$.DispatchEvent( "DOTAHideTitleTextTooltip",$("#Score"));
}
function WorkerShowTooltip()
{
	$.DispatchEvent( "DOTAShowTitleTextTooltip",$("#Worker"),"#Worker","<font color=\\'#1E90FF\\'>"+Ps_Worker+"</font>"+"|<font color=\\'#1E90FF\\'>"+Ps_Tech+"</font>");
}
function WorkerHideTooltip()
{
	$.DispatchEvent( "DOTAHideTitleTextTooltip",$("#Worker"));
}
function FoodShowTooltip()
{
	$.DispatchEvent( "DOTAShowTitleTextTooltip",$("#Food"),"#Food","<font color=\\'#ac704f\\'>"+Ps_Food_count+"</font>"+"/<font color=\\'#ac704f\\'>"+Ps_Food_max+"</font>");
}
function FoodHideTooltip()
{
	$.DispatchEvent( "DOTAHideTitleTextTooltip",$("#Food"));
}

function ApplyPlayerState(data)
{
	if (!data) return;
	Ps_Gold = data.gold || 0;
	Ps_Crystal = data.crystal || 0;
	Ps_BaseIncome = data.baseincome || 0;
	Ps_Income = data.income || 0;
	Ps_Score = data.score || 0;
	Ps_Worker = data.woker || 0;
	Ps_Tech = data.tech || 0;
	Ps_Food_count = data.food_count || 0;
	Ps_Food_max = data.food_max || 0;
	Ps_Ranking_level = data.ranking_level || 1;
	Ps_Ranking_appellation = data.ranking_appellation || 1;
	Ps_Ranking_score = data.ranking_score || 0;
	Ps_Ranking_rank = data.ranking_rank || 0;
	$("#Gold_count").text = Ps_Gold;
	$("#Crystal_count").text = Ps_Crystal;
	$("#Income_count").text = Ps_Income + Ps_BaseIncome;
	$("#Score_count").text = Ps_Score;
	$("#Worker_count").text = Ps_Worker;
	$("#Tech_count").text = Ps_Tech;
	$("#Food_count").text = Ps_Food_count;
	$("#Food_max").text = Ps_Food_max;
	$("#LevelNumber").text = Ps_Ranking_level;
	$("#RankingAppellation").text = $.Localize("#ranking_level_appellation_"+Ps_Ranking_appellation);
	$("#RankingScore").text = $.Localize("#Ranking_score")+Ps_Ranking_score;
	$("#Rank").text = $.Localize("#Ranking_rank")+Ps_Ranking_rank;
}

function OnPlayerStateChanged(tableName, key, data)
{
	var localPid = Players.GetLocalPlayer();
	if (key === "p_" + localPid)
	{
		ApplyPlayerState(data);
	}
}

function ChangeSelectedUnit()
{
	var queryunit = Players.GetLocalPlayerPortraitUnit();
	var name = Entities.GetUnitName(queryunit);
	$.GetContextPanel().SetHasClass("is_not_commander", name !== "npc_dota_hero_legion_commander" && name !== "npc_dota_hero_furion" && name !== "npc_dota_hero_kunkka");
}

(function()
{
	var localPid = Players.GetLocalPlayer();
	var initial = CustomNetTables.GetTableValue("player_state", "p_" + localPid);
	if (initial)
	{
		ApplyPlayerState(initial);
	}
	CustomNetTables.SubscribeNetTableListener("player_state", OnPlayerStateChanged);
	GameEvents.Subscribe("dota_player_update_selected_unit", ChangeSelectedUnit);
	GameEvents.Subscribe("dota_player_update_query_unit", ChangeSelectedUnit);
})();
