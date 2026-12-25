var m_GeneralName = "";
var m_GeneralGoldCost = 0;
var m_GeneralLumberCost = 0;
var m_GeneralNeedScore = 0;
var m_GeneralIncome = 0;
var m_GeneralStock = 0;
var m_GeneralMaxStock = 1;
var m_GeneralStockTime = 180;
var m_NextRestock = 0;
var m_GeneralId = -1;
var m_way = 0;
var m_Gold = 0;
var m_Crystal = 0;
var m_CooldownRunning = false;

function RenderGeneral()
{
	$("#GeneralStock").text = m_GeneralStock;
	$("#GeneralGoldCost").text = m_GeneralGoldCost;
	$("#GeneralLumberCost").text = m_GeneralLumberCost;
	$("#GeneralGoldCost").visible = (m_GeneralGoldCost > 0);
	$("#GeneralLumberCost").visible = (m_GeneralLumberCost > 0);

	$.GetContextPanel().SetHasClass("not_enough_states", (m_Gold < m_GeneralGoldCost || m_Crystal < m_GeneralLumberCost));
	$.GetContextPanel().SetHasClass("no_stock", (m_GeneralStock <= 0));

	var remaining = Math.max(0, m_NextRestock - Game.GetGameTime());
	if (m_GeneralStock <= 0 && remaining > 0)
	{
		$("#Cooldown").visible = true;
		var denom = m_GeneralStockTime > 0 ? m_GeneralStockTime : 1;
		$("#CooldownTimer").text = Math.ceil(remaining);
		$("#CooldownOverlay").style.width = Math.min(100, Math.ceil(100 * remaining / denom)) + "%";
		if (!m_CooldownRunning)
		{
			m_CooldownRunning = true;
			$.Schedule(0.25, CooldownTick);
		}
	}
	else
	{
		$("#Cooldown").visible = false;
	}
}

function CooldownTick()
{
	m_CooldownRunning = false;
	if (m_GeneralStock <= 0 && m_NextRestock > Game.GetGameTime())
	{
		RenderGeneral();
	}
	else
	{
		$("#Cooldown").visible = false;
	}
}

function GeneralShowTooltip()
{
	var Panel = $("#GeneralButton");
	Panel.SetDialogVariableInt("gold", m_GeneralGoldCost);
	Panel.SetDialogVariableInt("crystal", m_GeneralLumberCost);
	Panel.SetDialogVariableInt("needscore", m_GeneralNeedScore);
	Panel.SetDialogVariableInt("income", m_GeneralIncome);
	var str = $.Localize("#" + m_GeneralName + "_Description", Panel);
	str = str.replace(/'/g, "\\'");
	$.DispatchEvent("DOTAShowTitleTextTooltip", $.GetContextPanel(), $.Localize("#" + m_GeneralName), str);
}

function GeneralHideTooltip()
{
	$.DispatchEvent("DOTAHideTitleTextTooltip", $.GetContextPanel());
}

function SetWay(way)
{
	m_way = way;
}

function BuyGeneral()
{
	GameEvents.SendCustomGameEventToServer("item_purchased", { ItemName: m_GeneralName, Way: m_way });
}

function UpdateStock(stock, nextRestock)
{
	m_GeneralStock = (stock !== undefined) ? stock : m_GeneralStock;
	m_NextRestock = nextRestock || 0;
	RenderGeneral();
}

function UpdatePlayerState(data)
{
	if (!data) return;
	m_Gold = data.gold || 0;
	m_Crystal = data.crystal || 0;
	RenderGeneral();
}

function SetGeneralState(GeneralName, GeneralGoldCost, GeneralLumberCost, GeneralNeedScore, GeneralIncome, GeneralStock, GeneralMaxStock, GeneralStockTime, GeneralId)
{
	m_GeneralName = GeneralName;
	m_GeneralGoldCost = GeneralGoldCost;
	m_GeneralLumberCost = GeneralLumberCost;
	m_GeneralNeedScore = GeneralNeedScore;
	m_GeneralIncome = GeneralIncome;
	m_GeneralStock = GeneralStock;
	m_GeneralMaxStock = GeneralMaxStock;
	m_GeneralStockTime = GeneralStockTime;
	m_GeneralId = GeneralId;
	m_way = 0;
	if (m_GeneralName)
	{
		$("#GeneralImage").SetImage("file://{images}/generals/" + m_GeneralName + ".png");
	}
	RenderGeneral();
}

(function()
{
	$.GetContextPanel().SetGeneralState = SetGeneralState;
	$.GetContextPanel().UpdateStock = UpdateStock;
	$.GetContextPanel().UpdatePlayerState = UpdatePlayerState;
	$.GetContextPanel().SetWay = SetWay;
})();
