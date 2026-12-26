"use strict";

// The king's levels are team-wide. General requirements use the local player's troop score.
function CreateKingUpgrades(config, generals, bindAction)
{
	var requirement = $("#GeneralRequirement");
	var score = $("#GeneralScore");
	var scoreLow;
	var threshold = generals.length ? generals[0].need_score : 0;
	for (var i = 1; i < generals.length; ++i)
	{
		if (generals[i].need_score !== threshold) threshold = 0;
	}
	requirement.visible = threshold > 0;
	score.text = "≥ " + threshold;
	$("#KingIncome").text = "+" + config.income;

	function bindUpgrade(id, field, label, detail)
	{
		var button = $("#BossLevelup_" + id);
		var level = $("#" + id + "_Level");
		var fill = $("#" + id + "_Fill");
		var cost = config.lumber_cost;
		var max = config.max_level;
		var current = -1;
		var shortfall;
		var name = $.Localize(label);
		$("#" + id + "_Cost").text = cost;

		var refreshTip = bindAction(button, name, function()
		{
			var text = $.Localize(detail) + "<br>" + $.Localize("#Level") + " " + current + " / " + max;
			if (current >= max) return text + "<br>" + $.Localize("#WzShopMax");
			text += "<br>" + $.Localize("#Crystal") + " " + cost + " · " + $.Localize("#Income") + " +" + config.income;
			return shortfall ? text + "<br>" + $.Localize("#NoEnoughLumber") : text;
		}, function()
		{
			GameEvents.SendCustomGameEventToServer("boss_levelup", { LevelUpType: id.toLowerCase() });
		});

		return function(state, animate)
		{
			var next = state[field] || 0;
			var lack = state.crystal < cost && next < max;
			if (next === current && lack === shortfall) return;
			if (next !== current)
			{
				if (animate && current >= 0 && next > current) button.TriggerClass("ShopPurchased");
				current = next;
				level.text = current + " / " + max;
				fill.style.width = Math.min(100, current * 100 / Math.max(1, max)) + "%";
				button.SetHasClass("AtCap", current >= max);
			}
			shortfall = lack;
			button.SetHasClass("CrystalShort", lack);
			refreshTip();
		};
	}

	var upgrades = [
		bindUpgrade("AttackDamage", "bossadlevel", "#WzShopAttack", "#WzKingAttack"),
		bindUpgrade("Health", "bosshlevel", "#WzShopHealth", "#WzKingHealth"),
		bindUpgrade("HealthRegen", "bosshrlevel", "#WzShopRegen", "#WzKingRegen")
	];

	return {
		commonRequirement: threshold,
		update: function(state, animate)
		{
			if (scoreLow !== (state.score < threshold))
			{
				scoreLow = state.score < threshold;
				requirement.SetHasClass("ScoreShort", scoreLow);
			}
			for (var i = 0; i < upgrades.length; ++i) upgrades[i](state, animate);
		}
	};
}
