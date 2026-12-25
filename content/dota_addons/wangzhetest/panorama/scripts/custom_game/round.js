var RoundProgressBarPanel;
var g_RoundNumber = 0;
var g_RoundStartTime = 0;
var g_RoundPeriod = 38;
var g_TimerScheduled = false;

function ApplyRoundState(data)
{
	if (!data) return;
	g_RoundNumber = data.round || 0;
	g_RoundStartTime = data.start_time || 0;
	g_RoundPeriod = data.period || 38;
	$("#RoundNumber").text = g_RoundNumber;
	RenderRoundProgress();
}

function RenderRoundProgress()
{
	if (!RoundProgressBarPanel) return;
	var elapsed = Math.max(0, Game.GetGameTime() - g_RoundStartTime);
	var period = g_RoundPeriod > 0 ? g_RoundPeriod : 38;
	var clamped = Math.min(elapsed, period);
	var percent = clamped / period;
	$("#RoundProgressBarTime").text = $.Localize("#QuestTimer") + Math.floor(clamped) + "/" + period;
	RoundProgressBarPanel.style.width = (percent * 100) + "%";
	RoundProgressBarPanel.style.backgroundSize = (percent <= 0 ? "100% 100%" : (1 / percent) * 100 + "% 100%");
	$("#RoundProgressBar").SetHasClass("full", percent >= 0.99);
}

function TickRoundProgress()
{
	RenderRoundProgress();
	$.Schedule(0.2, TickRoundProgress);
}

function OnRoundStateChanged(tableName, key, data)
{
	if (key === "current")
	{
		ApplyRoundState(data);
	}
}

(function()
{
	RoundProgressBarPanel = $("#RoundProgressBarOverlay");
	$.GetContextPanel().SetHasClass("Russian", ($.Language()=="russian"));
	var initial = CustomNetTables.GetTableValue("round_state", "current");
	if (initial)
	{
		ApplyRoundState(initial);
	}
	CustomNetTables.SubscribeNetTableListener("round_state", OnRoundStateChanged);
	if (!g_TimerScheduled)
	{
		g_TimerScheduled = true;
		TickRoundProgress();
	}
})();
