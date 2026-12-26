"use strict";

(function()
{
	var root = $.GetContextPanel();
	if (root.HideBuildTooltip) root.HideBuildTooltip();
	var button = $("#BuildButton");
	var image = $("#BuildImage");
	var hotkey = $("#BuildHotkey");
	var gold = $("#BuildGold");
	var food = $("#BuildFood");
	var timer = $("#BuildCooldownTime");
	var fill = $("#BuildCooldownFill");
	if (!button || !image || !hotkey || !gold || !food || !timer || !fill)
	{
		root.visible = false;
		root.BindBuild = undefined;
		root.UpdateBuild = function() { return false; };
		return;
	}
	var unit = -1;
	var ability = -1;
	var name = "";
	var kind;
	var toggle;
	var choosing;
	var goldCost;
	var foodCost;
	var hovered = false;
	var lastPercent = -1;
	var flags = {};

	function flag(key, value)
	{
		if (flags[key] === value) return;
		flags[key] = value;
		root.SetHasClass(key, value);
	}

	function current()
	{
		return ability >= 0 && Entities.IsValidEntity(unit) && Entities.GetAbilityByName(unit, name) === ability;
	}

	function hideTooltip()
	{
		if (hovered) $.DispatchEvent("DOTAHideAbilityTooltip", button);
		hovered = false;
	}

	function showTooltip()
	{
		if (!current()) return;
		hovered = true;
		$.DispatchEvent("DOTAShowAbilityTooltipForEntityIndex", button, name, unit);
	}

	function bind(base, skill, isChoosing, slotKind, toggleChoice)
	{
		kind = slotKind;
		toggle = toggleChoice;
		choosing = isChoosing;
		if (!skill)
		{
			hideTooltip();
			ability = -1;
			root.visible = false;
			return;
		}

		var changed = unit !== base || ability !== skill.id || name !== skill.name;
		var reshow = changed && hovered;
		if (changed) hideTooltip();
		if (name !== skill.name)
		{
			// The addon's compiled spell icons use lower-case filenames without the legacy KV "custom/" prefix.
			image.SetImage("s2r://panorama/images/spellicons/" + skill.name.toLowerCase() + "_png.vtex");
		}
		root.visible = true;
		ability = skill.id;
		unit = base;
		name = skill.name;
		if (reshow) showTooltip();

		var key = choosing ? "" : Abilities.GetKeybind(ability);
		hotkey.visible = !!key;
		if (key) hotkey.text = key;
		// Current DataDriven abilities return zero via both custom and special values.
		var price = typeof Abilities.GetCustomValueFor === "function" ? Number(Abilities.GetCustomValueFor(ability, "AbilityGoldCost")) : 0;
		goldCost = price > 0 ? price : skill.gold;
		// building/construction.lua reserves population using AbilityManaCost.
		foodCost = Abilities.GetManaCost(ability);
		gold.text = goldCost === undefined ? "—" : String(goldCost);
		food.text = foodCost;
	}

	function updateCooldown()
	{
		var ready = Abilities.IsCooldownReady(ability);
		flag("Cooling", !ready);
		if (ready) return;
		var remaining = Abilities.GetCooldownTimeRemaining(ability);
		var length = Abilities.GetCooldownLength(ability);
		var percent = length > 0 ? Math.min(100, Math.ceil(100 * remaining / length)) : 0;
		if (lastPercent !== percent)
		{
			fill.style.height = percent + "%";
			lastPercent = percent;
		}
		var seconds = String(Math.ceil(remaining));
		if (timer.text !== seconds) timer.text = seconds;
	}

	function update(state, locked, active, learning)
	{
		if (!Entities.IsValidEntity(ability)) return false;
		flag("ShortGold", !!state && state.gold < goldCost);
		flag("ShortFood", !!state && state.food_max - state.food_count < foodCost);
		if (choosing) return true;

		var canLearn = learning && Abilities.CanAbilityBeUpgraded(ability, false) === AbilityLearnResult_t.ABILITY_CAN_BE_UPGRADED;
		flag("Learnable", canLearn);
		flag("Unavailable", !canLearn && (locked || Abilities.GetLevel(ability) === 0 ||
			Abilities.IsPassive(ability) || !Abilities.IsOwnersManaEnough(ability)));
		flag("CastActive", ability === active || Abilities.GetAutoCastState(ability) || Abilities.GetToggleState(ability));
		updateCooldown();
		return true;
	}

	function controlsUnit()
	{
		return Game.GameStateIs(DOTA_GameState.DOTA_GAMERULES_STATE_PRE_GAME) && !GameUI.CustomUIConfig().IsLocalObserver() && current() &&
			Players.GetLocalPlayerPortraitUnit() === unit && Entities.IsControllableByPlayer(unit, Players.GetLocalPlayer()) &&
			!Entities.IsStunned(unit);
	}

	function cast()
	{
		if (!controlsUnit()) return;
		if (Game.IsInAbilityLearnMode()) Abilities.AttemptToUpgrade(ability);
		else if (!Abilities.IsPassive(ability) && Abilities.GetLevel(ability) > 0) Abilities.ExecuteAbility(ability, unit, false);
	}

	button.SetPanelEvent("onmouseover", showTooltip);
	button.SetPanelEvent("onmouseout", hideTooltip);
	button.SetPanelEvent("onactivate", function()
	{
		if (choosing) toggle(kind);
		else cast();
	});
	button.SetPanelEvent("ondblclick", function()
	{
		if (!choosing) cast();
	});
	button.SetPanelEvent("oncontextmenu", function()
	{
		if (choosing || !controlsUnit() || Game.IsInAbilityLearnMode() || !Abilities.IsAutocast(ability)) return;
		Game.PrepareUnitOrders({ OrderType: dotaunitorder_t.DOTA_UNIT_ORDER_CAST_TOGGLE_AUTO, AbilityIndex: ability });
	});
	root.BindBuild = bind;
	root.UpdateBuild = update;
	root.HideBuildTooltip = hideTooltip;
	// Tools can reload a child independently while the parent's roster is unchanged.
	if (root.buildBinding) bind.apply(null, root.buildBinding);
})();
