"use strict";

// node scripts/tests/localization.cjs
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");

function tokens(folder, language) {
  const source = path.resolve(__dirname, "../../game/dota_addons/wangzhetest", folder, "addon_" + language + ".txt");
  const bytes = fs.readFileSync(source);
  const text = bytes.toString(bytes.readUInt16LE() === 0xfeff ? "utf16le" : "utf8");
  const values = new Map();
  for (const [, key, value] of text.matchAll(/^[ \t]*"([^"\r\n]+)"[ \t]*"([^"\r\n]*)"/gm)) {
    values.set(key.toLowerCase(), value);
  }
  return values;
}

// An English fallback in resource/ can shadow a translated Panorama message in another locale.
for (const language of ["english", "schinese", "russian", "japanese"]) {
  const hud = tokens("panorama/localization", language);
  const game = tokens("resource", language);
  for (const key of ["PurchaseFail", "WzArmamentLocked", "BannerManaMax", "CantGushou", "ShowToEnemy"]) {
    assert.ok(!game.has(key.toLowerCase()), language + " resource/ shadows " + key);
    assert.ok(hud.get(key.toLowerCase())?.trim(), language + " missing HUD message " + key);
  }
  assert.notEqual(hud.get("purchasefail"), hud.get("wzarmamentlocked"));

  // commander-compat.lua checks the actual spawn count. Both tooltips must describe the same squad.
  for (const ability of ["q7_21", "jn_q7_21"]) {
    const tooltip = game.get("dota_tooltip_ability_" + ability + "_description");
    assert.match(tooltip, /\b3\b[^<]*\b4\b/, language + " " + ability + " needs 3 extra, 4 total");
    assert.doesNotMatch(tooltip, /\+4\s*[x×]\s*3/);
  }

  function message(key) {
    const value = game.get(key);
    assert.ok(value?.trim(), language + " missing game token " + key);
    assert.ok(!hud.has(key), language + " duplicate HUD token " + key);
    assert.equal(value.match(/<font /g)?.length, value.match(/<\/font>/g)?.length, key);
    return value;
  }
  function ability(name, ...fields) {
    const key = "dota_tooltip_ability_" + name;
    message(key);
    for (const field of fields) message(key + "_" + field);
    return message(key + "_description");
  }

  message("selecttime");
  for (const [side, team] of [["left", "team1name"], ["right", "team2name"]]) {
    const text = message("firstblood_" + side);
    assert.ok(text.includes(hud.get(team)) && text.includes("28"), language + " first breakthrough " + side);
  }
  message("npc_dummy_banner");
  assert.match(ability("banner_remana", "crycost"), /\b1000\b/);
  ability("banner_lvlup");
  for (const effect of ["haste", "slow"]) {
    message("dota_tooltip_modifier_banner_" + effect + "_buff");
    const description = ability("banner_" + effect);
    assert.ok(description.includes("30%%") && description.includes("1200"), language + " " + effect);
  }
  ability("item_armament_34", "health_value", "extra_gold");
  ability("item_armament_35", "mana");
  assert.match(ability("item_armament_36", "count"), /\b80\b/);
  message("npc_unit_armament_36_bz");
  ability("item_armament_37");
  ability("item_armament_38", "perdamage", "period", "radius", "duration");
  assert.notEqual(ability("item_armament_39"), ability("item_armament_40"));

  for (const tier of ["00", "10"]) {
    const unit = "x8_" + tier;
    message("npc_unit_" + unit + "_lh");
    // Devour searches 500 units in race_x.lua. Its separate KV cast range is 300.
    assert.match(ability("jn_" + unit + "a", "radius"), /\b500\b/);
    const build = ability(unit);
    assert.ok(build.includes(tier === "00" ? "1450" : "2250") && build.includes("+20"), language + " " + unit);
  }
}
console.log("Four-language HUD messages, armaments, banners, Q7 and X8 descriptions passed.");
