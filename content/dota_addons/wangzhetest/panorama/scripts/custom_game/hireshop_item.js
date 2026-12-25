var m_ItemName = "";
var m_ItemGoldCost = 0;
var m_ItemLumberCost = 0;
var m_ItemNeedScore = 0;
var m_ItemIncome = 0;
var m_ItemStock = 0;
var m_ItemMaxStock = 1;
var m_ItemStockTime = 6;
var m_NextRestock = 0;
var m_ItemId = -1;
var m_way = 0;
var m_Gold = 0;
var m_Crystal = 0;
var m_CooldownRunning = false;

function RenderItem()
{
	$("#ItemStock").text = m_ItemStock;
	$("#ItemGoldCost").text = m_ItemGoldCost;
	$("#ItemLumberCost").text = m_ItemLumberCost;
	$("#ItemGoldCost").visible = (m_ItemGoldCost > 0);
	$("#ItemLumberCost").visible = (m_ItemLumberCost > 0);

	$.GetContextPanel().SetHasClass("not_enough_states", (m_Gold < m_ItemGoldCost || m_Crystal < m_ItemLumberCost));
	$.GetContextPanel().SetHasClass("no_stock", (m_ItemStock <= 0));

	var remaining = Math.max(0, m_NextRestock - Game.GetGameTime());
	if (m_ItemStock <= 0 && remaining > 0)
	{
		$("#Cooldown").visible = true;
		var denom = m_ItemStockTime > 0 ? m_ItemStockTime : 1;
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
	if (m_ItemStock <= 0 && m_NextRestock > Game.GetGameTime())
	{
		RenderItem();
	}
	else
	{
		$("#Cooldown").visible = false;
	}
}

function ItemShowTooltip()
{
	var Panel = $("#ItemButton");
	Panel.SetDialogVariableInt("gold", m_ItemGoldCost);
	Panel.SetDialogVariableInt("crystal", m_ItemLumberCost);
	Panel.SetDialogVariableInt("income", m_ItemIncome);
	var str = $.Localize("#" + m_ItemName + "_Description", Panel);
	str = str.replace(/'/g, "\\'");
	$.DispatchEvent("DOTAShowTitleTextTooltip", $.GetContextPanel(), $.Localize("#" + m_ItemName), str);
}

function ItemHideTooltip()
{
	$.DispatchEvent("DOTAHideTitleTextTooltip", $.GetContextPanel());
}

function SetWay(way)
{
	m_way = way;
}

function BuyItem()
{
	GameEvents.SendCustomGameEventToServer("item_purchased", { ItemName: m_ItemName, Way: m_way });
}

function UpdateStock(stock, nextRestock)
{
	m_ItemStock = (stock !== undefined) ? stock : m_ItemStock;
	m_NextRestock = nextRestock || 0;
	RenderItem();
}

function UpdatePlayerState(data)
{
	if (!data) return;
	m_Gold = data.gold || 0;
	m_Crystal = data.crystal || 0;
	RenderItem();
}

function SetItemState(ItemName, ItemGoldCost, ItemLumberCost, ItemNeedScore, ItemIncome, ItemStock, ItemMaxStock, ItemStockTime, ItemId)
{
	m_ItemName = ItemName;
	m_ItemGoldCost = ItemGoldCost;
	m_ItemLumberCost = ItemLumberCost;
	m_ItemNeedScore = ItemNeedScore;
	m_ItemIncome = ItemIncome;
	m_ItemStock = ItemStock;
	m_ItemMaxStock = ItemMaxStock;
	m_ItemStockTime = ItemStockTime;
	m_ItemId = ItemId;
	m_way = 0;
	if (m_ItemName)
	{
		$("#ItemImage").SetImage("file://{images}/custom_game/hireshop/" + m_ItemName + ".png");
	}
	RenderItem();
}

(function()
{
	$.GetContextPanel().SetItemState = SetItemState;
	$.GetContextPanel().UpdateStock = UpdateStock;
	$.GetContextPanel().UpdatePlayerState = UpdatePlayerState;
	$.GetContextPanel().SetWay = SetWay;
})();
