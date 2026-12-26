"use strict";

function CrystalShopShowTooltip()
{
	$.DispatchEvent("DOTAShowTextTooltip", $("#CrystalShop_Button_Open"), "#CrystalShopKey");
}
function CrystalShopHideTooltip()
{
	$.DispatchEvent("DOTAHideTextTooltip", $("#CrystalShop_Button_Open"));
}
function ShowCrystalshopPanel()
{
	if ($("#CrystalShop_Button_Open").visible)
	{
		$("#CrystalShop_Button_Open").visible = false;
		$("#CrystalShop_Button_Open").hittest = false;
		$("#CrystalShop_Button_Close").visible = true;
		$("#CrystalShop_Button_Close").hittest = true;
		$("#CrystalShop").visible = true;
		Game.EmitSound("Shop.PanelUp");
	}
}
function HideCrystalshopPanel()
{
	if (!$("#CrystalShop_Button_Open").visible)
	{
		$("#CrystalShop_Button_Open").visible = true;
		$("#CrystalShop_Button_Open").hittest = true;
		$("#CrystalShop_Button_Close").visible = false;
		$("#CrystalShop_Button_Close").hittest = false;
		$("#CrystalShop").visible = false;
		Game.EmitSound("Shop.PanelDown");
	}
}
function OpenCrystalshop()
{
	var cfg = GameUI.CustomUIConfig();
	if (cfg && typeof cfg.OpenWindow === "function")
		cfg.OpenWindow("crystal_shop", ShowCrystalshopPanel, HideCrystalshopPanel);
	else
		ShowCrystalshopPanel();
}
function CloseCrystalshop()
{
	var cfg = GameUI.CustomUIConfig();
	if (cfg && typeof cfg.CloseWindow === "function")
		cfg.CloseWindow("crystal_shop");
	else
		HideCrystalshopPanel();
}
function OnCrystalShopButtonPressed()
{
	var cfg = GameUI.CustomUIConfig();
	if (cfg && typeof cfg.ToggleWindow === "function")
		cfg.ToggleWindow("crystal_shop", ShowCrystalshopPanel, HideCrystalshopPanel);
	else if ($("#CrystalShop_Button_Open").visible)
		ShowCrystalshopPanel();
	else
		HideCrystalshopPanel();
}
function OnCrystalShopButtonReleased() {}

Game.AddCommand("+CrystalShop", OnCrystalShopButtonPressed, "", 0);
Game.AddCommand("-CrystalShop", OnCrystalShopButtonReleased, "", 0);

var m_HireShopPanelsByName = {};
var m_HireShopPanels = [];
var m_GeneralsShopPanelsByName = {};
var m_CatalogBuilt = false;
var m_BossCost = 58;
var m_BossMaxLevel = 20;
var adlevel = 0;
var hlevel = 0;
var hrlevel = 0;
var Lumber = 0;

function AttackDamageShowTooltip()
{
	$.DispatchEvent("DOTAShowTitleTextTooltip", $("#BossLevelup_AttackDamage"), "#BossLevelup_AttackDamage", "#BossLevelup_AttackDamage_Description");
}
function AttackDamageHideTooltip() { $.DispatchEvent("DOTAHideTitleTextTooltip", $("#BossLevelup_AttackDamage")); }
function HealthShowTooltip()
{
	$.DispatchEvent("DOTAShowTitleTextTooltip", $("#BossLevelup_Health"), "#BossLevelup_Health", "#BossLevelup_Health_Description");
}
function HealthHideTooltip() { $.DispatchEvent("DOTAHideTitleTextTooltip", $("#BossLevelup_Health")); }
function HealthRegenShowTooltip()
{
	$.DispatchEvent("DOTAShowTitleTextTooltip", $("#BossLevelup_HealthRegen"), "#BossLevelup_HealthRegen", "#BossLevelup_HealthRegen_Description");
}
function HealthRegenHideTooltip() { $.DispatchEvent("DOTAHideTitleTextTooltip", $("#BossLevelup_HealthRegen")); }

function LevelupAttackDamage()
{
	GameEvents.SendCustomGameEventToServer("boss_levelup", { LevelUpType: "attackdamage" });
}
function LevelupHealth()
{
	GameEvents.SendCustomGameEventToServer("boss_levelup", { LevelUpType: "health" });
}
function LevelupHealthRegen()
{
	GameEvents.SendCustomGameEventToServer("boss_levelup", { LevelUpType: "healthregen" });
}

function UpdateBossLevelUpPanel()
{
	$("#AttackDamage_Level").text = "Lv." + adlevel;
	$("#Health_Level").text = "Lv." + hlevel;
	$("#HealthRegen_Level").text = "Lv." + hrlevel;
	$("#BossLevelup_States").SetHasClass("not_enough_states", (Lumber < m_BossCost));
	$.GetContextPanel().SetHasClass("max_level1", (adlevel >= m_BossMaxLevel));
	$.GetContextPanel().SetHasClass("max_level2", (hlevel >= m_BossMaxLevel));
	$.GetContextPanel().SetHasClass("max_level3", (hrlevel >= m_BossMaxLevel));
}

function ApplyPlayerState(data)
{
	if (!data) return;
	Lumber = data.crystal || 0;
	adlevel = data.bossadlevel || 0;
	hlevel = data.bosshlevel || 0;
	hrlevel = data.bosshrlevel || 0;
	UpdateBossLevelUpPanel();
	for (var name in m_HireShopPanelsByName)
	{
		m_HireShopPanelsByName[name].UpdatePlayerState(data);
	}
	for (var gname in m_GeneralsShopPanelsByName)
	{
		m_GeneralsShopPanelsByName[gname].UpdatePlayerState(data);
	}
}

function SortedEntries(mapObj)
{
	var list = [];
	if (!mapObj) return list;
	for (var name in mapObj)
	{
		list.push(mapObj[name]);
	}
	list.sort(function(a, b) { return (a.order || 99) - (b.order || 99); });
	return list;
}

function BuildCatalog(catalog)
{
	if (!catalog || m_CatalogBuilt) return;
	m_CatalogBuilt = true;
	if (catalog.boss_levelup)
	{
		m_BossCost = catalog.boss_levelup.lumber_cost || 58;
		m_BossMaxLevel = catalog.boss_levelup.max_level || 20;
	}

	var generals = SortedEntries(catalog.generals);
	for (var i = 0; i < generals.length; i++)
	{
		var g = generals[i];
		var colId = (g.col == 2) ? "#generals_column_2" : "#generals_column_1";
		var panel = $.CreatePanel("Panel", $(colId), "");
		panel.BLoadLayout("file://{resources}/layout/custom_game/general.xml", false, false);
		panel.SetGeneralState(g.name, g.gold_cost, g.lumber_cost, g.need_score, g.income, g.max_stock, g.max_stock, g.stock_time, i + 1);
		m_GeneralsShopPanelsByName[g.name] = panel;
	}

	var hires = SortedEntries(catalog.hires);
	for (var j = 0; j < hires.length; j++)
	{
		var h = hires[j];
		var hColId = (h.col == 2) ? "#hireshop_items_column_2" : "#hireshop_items_column_1";
		var hPanel = $.CreatePanel("Panel", $(hColId), "");
		hPanel.BLoadLayout("file://{resources}/layout/custom_game/hireshop_item.xml", false, false);
		hPanel.SetItemState(h.name, h.gold_cost, h.lumber_cost, h.need_score, h.income, h.max_stock, h.max_stock, h.stock_time, j + 1);
		m_HireShopPanelsByName[h.name] = hPanel;
		m_HireShopPanels.push(hPanel);
	}

	var localPid = Players.GetLocalPlayer();
	var ps = CustomNetTables.GetTableValue("player_state", "p_" + localPid);
	if (ps) ApplyPlayerState(ps);
	var st = CustomNetTables.GetTableValue("crystal_shop", "stock_" + localPid);
	if (st) ApplyStocks(st);
}

function ApplyStocks(stockTable)
{
	if (!stockTable) return;
	for (var name in stockTable)
	{
		var st = stockTable[name];
		if (m_HireShopPanelsByName[name])
		{
			m_HireShopPanelsByName[name].UpdateStock(st.stock, st.next_restock);
		}
		if (m_GeneralsShopPanelsByName[name])
		{
			m_GeneralsShopPanelsByName[name].UpdateStock(st.stock, st.next_restock);
		}
	}
}

function ChangeWay()
{
	var selected = $("#hireshop_chooseway").GetSelected();
	if (!selected) return;
	var wayid = selected.id;
	var way = 0;
	if (wayid == "hire_way1") way = 1;
	else if (wayid == "hire_way2") way = 2;
	else if (wayid == "hire_way3") way = 3;
	else if (wayid == "hire_way4") way = 4;
	for (var i = 0; i < m_HireShopPanels.length; i++)
	{
		m_HireShopPanels[i].SetWay(way);
	}
}

(function()
{
	$("#CrystalShop_Button_Open").visible = true;
	$("#CrystalShop_Button_Open").hittest = true;
	$("#CrystalShop_Button_Close").visible = false;
	$("#CrystalShop_Button_Close").hittest = false;
	$("#CrystalShop").visible = false;

	var cfg = GameUI.CustomUIConfig();
	if (cfg && typeof cfg.RegisterWindow === "function")
	{
		cfg.RegisterWindow("crystal_shop", ShowCrystalshopPanel, HideCrystalshopPanel);
	}

	UpdateBossLevelUpPanel();
	$.GetContextPanel().SetHasClass("Russian", ($.Language()=="russian"));

	var catalog = CustomNetTables.GetTableValue("crystal_shop", "catalog");
	if (catalog) BuildCatalog(catalog);

	var localPid = Players.GetLocalPlayer();
	var initialPs = CustomNetTables.GetTableValue("player_state", "p_" + localPid);
	if (initialPs) ApplyPlayerState(initialPs);

	CustomNetTables.SubscribeNetTableListener("crystal_shop", function(tableName, key, data)
	{
		if (key === "catalog") BuildCatalog(data);
		else if (key === "stock_" + Players.GetLocalPlayer()) ApplyStocks(data);
	});
	CustomNetTables.SubscribeNetTableListener("player_state", function(tableName, key, data)
	{
		if (key === "p_" + Players.GetLocalPlayer()) ApplyPlayerState(data);
	});
})();
