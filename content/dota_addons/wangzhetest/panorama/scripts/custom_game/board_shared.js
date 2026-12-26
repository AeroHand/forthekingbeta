"use strict";

// Bind once per open window. Persist handles across script reloads so a replaced
// script never keeps its previous handler running in the background.
function RegisterBoardWindow(name, button, drawer, closeButton, tableName, readSnapshot, onChange)
{
	var cfg = GameUI.CustomUIConfig();
	var handles = cfg.boardListeners || (cfg.boardListeners = {});
	function unsubscribe()
	{
		if (handles[name] == null) return;
		CustomNetTables.UnsubscribeNetTableListener(handles[name]);
		delete handles[name];
	}

	function open()
	{
		handles[name] = CustomNetTables.SubscribeNetTableListener(tableName, onChange);
		readSnapshot();
		drawer.SetHasClass("BoardOpen", true);
		button.SetHasClass("Selected", true);
	}

	function close()
	{
		unsubscribe();
		drawer.SetHasClass("BoardOpen", false);
		button.SetHasClass("Selected", false);
	}

	button.SetPanelEvent("onactivate", function() { cfg.ToggleWindow(name); });
	closeButton.SetPanelEvent("onactivate", function() { cfg.CloseWindow(name); });
	unsubscribe();
	cfg.RegisterWindow(name, open, close);
	if (cfg.IsWindowOpen(name)) open();
}

// The ladder, live scoreboard and result rows use the same commander identity.
function BindBoardPlayer(row)
{
	var identity = row.FindChildTraverse("BoardIdentity");
	var parts = GameUI.CustomUIConfig().FindControls(identity, ["BoardAvatar", "CommanderImage", "BoardName", "BoardTitle"]);
	if (!parts) return null;
	var avatar = parts.BoardAvatar;
	var commander = parts.CommanderImage;
	var name = parts.BoardName;
	var title = parts.BoardTitle;
	var lastSteamID, lastHero, lastName = "", lastLevel, lastTitle;
	identity.SetPanelEvent("onmouseover", function()
	{
		var safeName = GameUI.CustomUIConfig().EscapePlayerName(lastName);
		$.DispatchEvent("DOTAShowTextTooltip", identity, "<b>" + safeName + "</b>");
	});
	identity.SetPanelEvent("onmouseout", function() { $.DispatchEvent("DOTAHideTextTooltip", identity); });

	return function(pid, level, appellation, fallbackSteamID)
	{
		// The disabled legacy rank service can leave the result's steamid array empty.
		var info = Game.GetPlayerInfo(pid);
		var steamID = (info && info.player_steamid) || fallbackSteamID;
		if (!steamID || steamID === "0" || steamID === "76561197960265728")
			steamID = pid === Players.GetLocalPlayer() ? "local" : "";
		// Players without a Steam picture still have a recognizable in-game commander.
		var hero = info && info.player_selected_hero;
		if (!hero && typeof Players.GetPlayerSelectedHero === "function") hero = Players.GetPlayerSelectedHero(pid);
		if (!hero || !/^npc_dota_hero_/.test(hero)) hero = "";
		if (hero !== lastHero || steamID !== lastSteamID)
			identity.SetHasClass("HasBothPortraits", !!(steamID && hero));
		if (hero !== lastHero)
		{
			commander.visible = !!hero;
			if (hero) commander.heroname = hero;
			lastHero = hero;
		}
		if (steamID !== lastSteamID)
		{
			avatar.visible = !!steamID;
			if (steamID) avatar.steamid = steamID;
			lastSteamID = steamID;
		}
		var playerName = Players.GetPlayerName(pid) || "—";
		if (playerName !== lastName)
		{
			name.text = playerName;
			lastName = playerName;
		}
		if (level !== lastLevel || appellation !== lastTitle)
		{
			var text = level == null ? "" : $.Localize("#Level") + " " + level;
			if (appellation >= 1 && appellation <= 10)
				text += "   " + $.Localize("#ranking_level_appellation_" + appellation);
			title.text = text;
			lastLevel = level;
			lastTitle = appellation;
		}
	};
}
