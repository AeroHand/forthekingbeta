"use strict";

// Generals and mercenaries share the same server stock and purchase protocol.
function CreateRecruit(parent, item, general, commonRequirement, getRoute, bindAction)
{
	var panel = $.CreatePanel("Panel", parent, item.name);
	if (!panel) return null;
	panel.visible = false;
	if (panel.BLoadLayout("file://{resources}/layout/custom_game/" + (general ? "general.xml" : "hireshop_item.xml"), false, false) === false) return null;
	var button = panel.FindChildTraverse("Offer");
	var stockLabel = panel.FindChildTraverse("Stock");
	var timer = panel.FindChildTraverse("RestockTime");
	var fill = panel.FindChildTraverse("RestockFill");
	var title = $.Localize("#" + item.name);
	var directory = general ? "generals/" : "custom_game/hireshop/";
	var portrait = panel.FindChildTraverse("Portrait");
	if (!button || !stockLabel || !timer || !fill || !portrait) return null;
	portrait.SetImage("file://{images}/" + directory + item.name + ".png");
	panel.FindChildTraverse("UnitName").text = title;

	var gold = panel.FindChildTraverse("GoldCost");
	gold.visible = item.gold_cost > 0;
	gold.text = item.gold_cost;
	panel.FindChildTraverse("CrystalPrice").visible = item.lumber_cost > 0;
	panel.FindChildTraverse("CrystalCost").text = item.lumber_cost;
	if (general)
	{
		var gate = panel.FindChildTraverse("TroopGate");
		gate.visible = !commonRequirement && item.need_score > 0;
		gate.text = "≥" + item.need_score;
	}
	else
	{
		panel.FindChildTraverse("IncomeGain").visible = item.income > 0;
		panel.FindChildTraverse("IncomeValue").text = "+" + item.income;
	}

	button.SetDialogVariableInt("gold", item.gold_cost);
	button.SetDialogVariableInt("crystal", item.lumber_cost);
	button.SetDialogVariableInt("income", item.income);
	button.SetDialogVariableInt("needscore", item.need_score);
	button.SetDialogVariableInt("seconds", item.stock_time);

	var stock = -1;
	var nextRestock = 0;
	var lastTime = -1;
	var shortGold, shortCrystal, shortScore;
	var description;
	var refreshTip = bindAction(button, title, function()
	{
		if (!description)
		{
			description = $.Localize("#" + item.name + "_Description", button)
				.replace(/—{3,}<br>/g, "")
				.replace(/#4169E1/gi, "#8fcce8")
				.replace(/#088A29/gi, "#91cd8c")
				.replace(/#FF8000/gi, "#e7c47b")
				.replace(/#DC143C|#FA5858/gi, "#d7dcd8");
			description += "<br>" + $.Localize("#WzShopRestock", button);
		}
		var reason = stock <= 0 ? "#NoStock" : shortGold ? "#NoEnoughMoney" :
			shortCrystal ? "#NoEnoughLumber" : shortScore ? "#NoEnoughScore" : "";
		return reason ? description + "<br>" + $.Localize(reason) : description;
	}, function()
	{
		GameEvents.SendCustomGameEventToServer("item_purchased", {
			ItemName: item.name,
			Way: general ? 0 : getRoute()
		});
	});

	function updatePlayer(state)
	{
		var goldLow = state.gold < item.gold_cost;
		var crystalLow = state.crystal < item.lumber_cost;
		var scoreLow = state.score < item.need_score;
		if (goldLow === shortGold && crystalLow === shortCrystal && scoreLow === shortScore) return;
		shortGold = goldLow;
		shortCrystal = crystalLow;
		shortScore = scoreLow;
		button.SetHasClass("GoldShort", shortGold);
		button.SetHasClass("CrystalShort", shortCrystal);
		button.SetHasClass("ScoreShort", shortScore);
		button.SetHasClass("Unavailable", shortScore || shortCrystal || shortGold);
		refreshTip();
	}

	function updateStock(data, animate)
	{
		if (!data || (data.stock === stock && data.next_restock === nextRestock)) return;
		if (animate && stock > data.stock) button.TriggerClass("ShopPurchased");
		stock = data.stock;
		nextRestock = data.next_restock || 0;
		lastTime = -1;
		stockLabel.text = stock;
		stockLabel.visible = item.max_stock > 1 && stock > 0;
		button.SetHasClass("OutOfStock", stock <= 0);
		refreshTip();
	}

	function updateTime(now)
	{
		// A new snapshot can lead the local game clock by a fraction of a second.
		var seconds = nextRestock > 0 ? Math.max(0, Math.min(item.stock_time, Math.ceil(nextRestock - now))) : 0;
		if (seconds !== lastTime)
		{
			lastTime = seconds;
			timer.visible = stock <= 0;
			fill.visible = seconds > 0;
			if (seconds > 0) fill.style.width = Math.min(100, seconds * 100 / Math.max(1, item.stock_time)) + "%";
			if (stock <= 0) timer.text = seconds ? GameUI.CustomUIConfig().ClockText(seconds) : "…";
		}
		return seconds > 0;
	}

	panel.visible = true;
	return { updatePlayer: updatePlayer, updateStock: updateStock, updateTime: updateTime };
}
