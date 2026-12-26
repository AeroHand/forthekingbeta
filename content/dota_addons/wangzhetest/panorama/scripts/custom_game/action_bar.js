"use strict";

(function()
{
	var host = $.GetContextPanel();
	var cfg = GameUI.CustomUIConfig();
	if (host.disposeRoster) host.disposeRoster();
	// Panorama may retain the old root classes across a live layout reload.
	host.SetHasClass("WzPanel", false);
	host.SetHasClass("WzRoster", false);
	var root = $("#RosterSurface");
	if (!root) return;
	var showing = false;
	root.SetHasClass("RosterActive", false);

	var PRE_GAME = DOTA_GameState.DOTA_GAMERULES_STATE_PRE_GAME;
	var kinds = ["Q", "W", "E", "D", "F", "G", "R", "X"];
	// Generated from build_abilities.kv (AbilityGoldCost). Display only, never sent to the server.
	var openingPrices = {
		Q1_00: 125, Q2_00: 75, Q3_00: 70, Q4_00: 70, Q5_00: 80, Q6_00: 125, Q7_00: 75, Q8_00: 70,
		W1_00: 110, W2_00: 75, W3_00: 65, W4_00: 90, W5_00: 70, W6_00: 70, W7_00: 110,
		E1_00: 275, E2_00: 240, E3_00: 300, E4_00: 300, E5_00: 220, E6_00: 300, E7_00: 225,
		D1_00: 280, D2_00: 320, D3_00: 300, D4_00: 275, D5_00: 325, D6_00: 185, D7_00: 340, D8_00: 270,
		F1_00: 115, F2_00: 190, F3_00: 150, F4_00: 150, F5_00: 255, F6_00: 150, F7_00: 235, F8_00: 225, F9_00: 220,
		G1_00: 325, G2_00: 255, G3_00: 210, G4_00: 205, G5_00: 230, G6_00: 205, G7_00: 285, G8_00: 215,
		R1_00: 285, R2_00: 210, R3_00: 300, R4_00: 270, R5_00: 300, R6_00: 280, R7_00: 300, R8_00: 200,
		X1_00: 590, X2_00: 625, X3_00: 650, X4_00: 625, X5_00: 620, X6_00: 590, X7_00: 600, X8_00: 650
	};
	var maxPicks = 3;
	var discoveryLimit = 8;
	var list = $("#RosterSlots");
	var clock = $("#RosterTime");
	var countLabel = $("#RosterCount");
	var hint = $("#RosterHint");
	var confirm = $("#RosterConfirm");
	var confirmText = $("#ConfirmText");
	var slots = [];
	var subscriptions = [];
	var timer = null;
	var playerListener = null;
	var playerState;
	var player = -1;
	var base = -1;
	var attempts = 0;
	var choosing = false;
	var layoutDirty = true;
	var costsDirty = true;
	var seen = {};
	var syncedTime = -1;
	var choice = host.rosterChoice || { picks: {}, submitted: false };
	host.rosterChoice = choice;

	function ownsBase(unit)
	{
		return unit >= 0 && Entities.IsValidEntity(unit) &&
			Entities.GetUnitName(unit) === "npc_dummy_build_base" &&
			Entities.GetPlayerOwnerID(unit) === player &&
			Entities.IsControllableByPlayer(unit, player) && Entities.IsAlive(unit);
	}

	// Bases spawn unselected and all of a player's bases share the opening roster.
	// Discover one during initial replication only. Never change the player's selection.
	function findBase(portrait)
	{
		if (ownsBase(portrait)) return portrait;
		if (choice.submitted) return -1;
		if (ownsBase(base)) return base;
		if (attempts >= discoveryLimit) return -1;
		var units = Entities.GetAllCreatureEntities();
		for (var i = 0; i < units.length; i++)
			if (ownsBase(units[i])) return units[i];
		return -1;
	}

	function updateChoices()
	{
		var count = Object.keys(choice.picks).length;
		countLabel.text = count + " / " + maxPicks;
		hint.text = $.Localize(count === maxPicks ? "#WzRosterLimit" : "#WzRosterHint");
		confirmText.text = $.Localize(count ? "#WzRosterConfirm" : "#WzRosterKeep");
		root.SetHasClass("HasPicks", count > 0);
		for (var i = 0; i < slots.length; i++)
		{
			var picked = !!choice.picks[kinds[i]];
			slots[i].SetHasClass("Marked", choosing && picked);
			slots[i].SetHasClass("AtLimit", choosing && !picked && count === maxPicks);
		}
	}

	function usable(slot)
	{
		return !!(slot && slot.IsValid() && slot.BindBuild && slot.UpdateBuild && slot.HideBuildTooltip);
	}

	function slotsReady()
	{
		return slots.length === kinds.length && slots.every(usable);
	}

	function canChoose()
	{
		return showing && choosing && !choice.submitted && slotsReady() && !cfg.IsLocalObserver() && Game.GameStateIs(PRE_GAME) &&
			player === Players.GetLocalPlayer() && ownsBase(base) && Entities.IsStunned(base);
	}

	function toggle(kind)
	{
		if (!canChoose() || !seen[kind]) return;
		if (choice.picks[kind]) delete choice.picks[kind];
		else if (Object.keys(choice.picks).length < maxPicks) choice.picks[kind] = true;
		else return;
		updateChoices();
	}

	function submit()
	{
		if (!canChoose()) return;
		var payload = {};
		for (var i = 0; i < kinds.length; i++)
		{
			var kind = kinds[i];
			payload[kind] = seen[kind] && choice.picks[kind] ? 1 : 0;
		}
		// Only an explicit click consumes the one pre-game choice, including "keep all".
		choice.submitted = true;
		hide();
		GameEvents.SendCustomGameEventToServer("reroll", payload);
		invalidate();
	}

	function bindSlots()
	{
		// Entity layout includes a hidden ability and can lose X. Never map picks by index.
		seen = {};
		var count = Entities.GetAbilityCount(base);
		for (var i = 0; i < count; i++)
		{
			var ability = Entities.GetAbility(base, i);
			if (!(ability >= 0)) continue;
			var name = Abilities.GetAbilityName(ability);
			var match = /^([QWEDFGRX])\d+_00$/i.exec(name);
			if (match) seen[match[1].toUpperCase()] = { id: ability, name: name, gold: openingPrices[name.toUpperCase()] };
		}
		var ready = Object.keys(seen).length;
		if (!ready || (choosing && ready < kinds.length)) return false;
		for (var j = 0; j < kinds.length; j++)
		{
			var kind = kinds[j];
			if (!slots[j] || !slots[j].IsValid())
			{
				var id = "BuildSlot" + kind;
				// Removing a panel shifts every sibling after it. Bind by stable ID.
				var next = list.GetChildCount() > j ? list.GetChild(j) : null;
				var slot = list.FindChild(id);
				if (!slot) slot = $.CreatePanel("Panel", list, id);
				else if (!slot.BindBuild && slot.RemoveAndDeleteChildren) slot.RemoveAndDeleteChildren();
				if (!slot || !slot.IsValid()) return false;
				if (next && next !== slot) list.MoveChildBefore(slot, next);
				if (!slot.BindBuild) slot.BLoadLayout("file://{resources}/layout/custom_game/action_bar_ability.xml", false, false);
				if (!usable(slot)) return false;
				slots[j] = slot;
			}
			var slotPanel = slots[j];
			if (!usable(slotPanel)) { slots.length = j; return false; }
			// Keep the binding on the host even when the child still runs its previous script.
			slotPanel.buildBinding = [base, seen[kind], choosing, kind, toggle];
			slotPanel.BindBuild.apply(null, slotPanel.buildBinding);
		}
		root.SetHasClass("Choosing", choosing);
		updateChoices();
		layoutDirty = false;
		costsDirty = true;
		return true;
	}

	function updateClock()
	{
		var time = -Game.GetDOTATime(false, true);
		if (time <= 0) time = Game.GetStateTransitionTime() - Game.GetGameTime();
		var seconds = Math.max(0, Math.ceil(time));
		if (syncedTime === seconds) return;
		syncedTime = seconds;
		clock.text = GameUI.CustomUIConfig().ClockText(seconds);
		root.SetHasClass("EndingSoon", seconds <= 5);
	}

	function hide()
	{
		if (!showing) return;
		showing = false;
		root.SetHasClass("RosterActive", false);
		for (var i = 0; i < slots.length; i++)
			if (usable(slots[i])) slots[i].HideBuildTooltip();
	}

	function refresh()
	{
		timer = null;
		if (!Game.GameStateIs(PRE_GAME))
		{
			if (Game.GameStateIsAfter(PRE_GAME)) dispose();
			return;
		}
		if (cfg.IsLocalObserver() || player !== Players.GetLocalPlayer()) return enter();

		var portrait = Players.GetLocalPlayerPortraitUnit();
		var unit = findBase(portrait);
		// The server stuns bases with modifier_rerollbuilds until the roster is confirmed.
		// On reconnect an unlocked base is only a spell bar, never a second prompt.
		var locked = unit >= 0 && Entities.IsStunned(unit);
		var prompt = !choice.submitted && locked;
		// A child layout may reload independently without an ability or cost event.
		if (!layoutDirty && !slotsReady())
		{
			layoutDirty = true;
			attempts = 0;
		}
		if (unit !== base || prompt !== choosing) layoutDirty = true;
		base = unit;
		choosing = prompt;
		if (base < 0 || (!choosing && portrait !== base) || (layoutDirty && !bindSlots()))
		{
			hide();
			if (attempts < discoveryLimit && (!choice.submitted || base >= 0))
			{
				attempts++;
				timer = $.Schedule(0.3, refresh);
			}
			return;
		}

		if (!showing)
		{
			showing = true;
			root.SetHasClass("RosterActive", true);
		}
		if (choosing) updateClock();

		if (!choosing || costsDirty)
		{
			var active = choosing ? -1 : Abilities.GetLocalPlayerActiveAbility();
			var learning = !choosing && Game.IsInAbilityLearnMode();
			for (var i = 0; i < slots.length; i++)
			{
				if (!seen[kinds[i]]) continue;
				if (!slots[i].UpdateBuild(playerState, locked, active, learning)) layoutDirty = true;
			}
			costsDirty = false;
		}
		timer = $.Schedule(choosing ? 0.25 : 0.2, refresh);
	}

	function invalidate()
	{
		if (playerListener === null) return;
		if (layoutDirty && timer !== null) return;
		layoutDirty = true;
		if (timer !== null) $.CancelScheduled(timer);
		timer = $.Schedule(0, refresh);
	}

	function leave()
	{
		hide();
		if (timer !== null) $.CancelScheduled(timer);
		timer = null;
		if (playerListener !== null) CustomNetTables.UnsubscribeNetTableListener(playerListener);
		playerListener = null;
		base = -1;
		attempts = 0;
		layoutDirty = true;
	}

	function dispose()
	{
		leave();
		for (var i = 0; i < subscriptions.length; i++) GameEvents.Unsubscribe(subscriptions[i]);
		subscriptions = [];
	}

	function enter()
	{
		if (Game.GameStateIsAfter(PRE_GAME)) return dispose();
		if (!Game.GameStateIs(PRE_GAME)) return;
		var id = Players.GetLocalPlayer();
		if (cfg.IsLocalObserver()) return leave();
		if (playerListener !== null && player === id) return;
		leave();
		player = id;
		if (choice.player !== undefined && choice.player !== player)
			host.rosterChoice = choice = { picks: {}, submitted: false };
		choice.player = player;
		var playerKey = "p_" + player;
		playerListener = CustomNetTables.SubscribeNetTableListener("player_state", function(table, key, data)
		{
			if (key !== playerKey) return;
			playerState = data;
			costsDirty = true;
		});
		playerState = CustomNetTables.GetTableValue("player_state", playerKey);
		refresh();
	}

	host.disposeRoster = dispose;
	confirm.SetPanelEvent("onactivate", submit);
	subscriptions.push(GameEvents.Subscribe("game_rules_state_change", enter));
	subscriptions.push(GameEvents.Subscribe("player_team", enter));
	// A new selection may resolve a late player ID or base. Never restart the
	// initial eight-scan loop in response to global ability broadcasts.
	subscriptions.push(GameEvents.Subscribe("dota_player_update_selected_unit", function()
	{
		if (playerListener === null || cfg.IsLocalObserver() || player !== Players.GetLocalPlayer()) return enter();
		if (base < 0 && !choice.submitted && attempts >= discoveryLimit) attempts = discoveryLimit - 1;
		invalidate();
	}));
	["dota_portrait_ability_layout_changed", "dota_player_update_query_unit",
		"dota_ability_changed", "dota_hero_ability_points_changed"]
		.forEach(function(event) { subscriptions.push(GameEvents.Subscribe(event, invalidate)); });
	enter();
})();
