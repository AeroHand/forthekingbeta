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
}
console.log("Four-language HUD messages and Q7 squad descriptions passed.");
