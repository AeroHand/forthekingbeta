"use strict";

function OpenPlayerTools()
{
	$.GetContextPanel().SetHasClass("show_tools", true);
}

function ClosePlayerTools()
{
	$.GetContextPanel().SetHasClass("show_tools", false);
}

function ShowPlayerTools()
{
	var cfg = GameUI.CustomUIConfig();
	if (cfg && typeof cfg.ToggleWindow === "function")
	{
		cfg.ToggleWindow("player_tools", OpenPlayerTools, ClosePlayerTools);
	}
	else
	{
		$.GetContextPanel().SetHasClass("show_tools", !$.GetContextPanel().BHasClass("show_tools"));
	}
}

function ShowRealDamage(i)
{
	GameEvents.SendCustomGameEventToServer("update_player_settings", { show_damage_message: i });
}

(function()
{
	$.GetContextPanel().visible = !Players.IsSpectator(Players.GetLocalPlayer());
	var cfg = GameUI.CustomUIConfig();
	if (cfg && typeof cfg.RegisterWindow === "function")
	{
		cfg.RegisterWindow("player_tools", OpenPlayerTools, ClosePlayerTools);
	}
})();
