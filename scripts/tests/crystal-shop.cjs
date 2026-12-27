"use strict";

// node scripts/tests/crystal-shop.cjs — run the real input and shop scripts without Dota.
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");

const base = path.resolve(__dirname, "../../content/dota_addons/wangzhetest/panorama");
const read = (folder, file) => fs.readFileSync(path.join(base, folder, "custom_game", file), "utf8");
const layout = read("layout", "crystal_shop.xml");
const commands = {}, bindings = {}, cfg = {}, sent = [];
const listeners = new Set(), timers = new Set();
let nativeOpen = true, now = 10, worldClick, tip, missing;

// Only IDs and input targets matter here. Use the actual layouts to catch stale IDs.
function targets(xml) {
  return Object.fromEntries([...xml.matchAll(/\bid="(\w+)"/g)].map(([, id]) => [id, {
    visible: true, style: {}, classes: new Set(),
    AddClass(key) { this.classes.add(key); },
    RemoveClass(key) { this.classes.delete(key); },
    SetHasClass(key, on) { if (on) this.AddClass(key); else this.RemoveClass(key); },
    TriggerClass(key) { this.pulse = key; },
    SetPanelEvent(key, fn) { this[key] = fn; },
    SetImage() {}, SetDialogVariableInt() {}, RemoveAndDeleteChildren() {},
  }]));
}
const ui = targets(layout);
ui.HireRoutes.Children = () => Object.keys(ui).filter(id => id.startsWith("hire_way")).map(id => ui[id]);
const $ = Object.assign(selector => ui[selector.slice(1)], {
  GetContextPanel: () => ui, Localize: key => key,
  DispatchEvent(event, target, title, text) { tip = text; },
  Schedule(delay, fn) {
    const task = { fn };
    timers.add(task);
    return task;
  },
  CancelScheduled: task => timers.delete(task),
  CreatePanel(type, parent, id) {
    return {
      BLoadLayout(url) {
        if (id === missing) return false;
        ui[id] = targets(read("layout", url.split("/").pop()));
        if (missing === "UnitName" && id === "general_1") delete ui[id].UnitName;
        return true;
      },
      FindChildTraverse(key) { return ui[id][key]; },
    };
  },
});

// Deliberately non-default prices. A player's slot on Dire is offset by four.
const unit = { order: 1, col: 1, gold_cost: 0, lumber_cost: 23, income: 1, stock_time: 6 };
const catalog = {
  boss_levelup: { lumber_cost: 37, max_level: 4, income: 2 },
  hires: { item_hire_1: { ...unit, name: "item_hire_1", need_score: 0, max_stock: 2 } },
  generals: { general_1: { ...unit, name: "general_1", need_score: 75, max_stock: 1 } },
};
const poor = { gold: 0, crystal: 22, score: 0 };
const stock = { item_hire_1: { stock: 2, next_restock: 0 }, general_1: { stock: 1, next_restock: 0 } };
const tables = { crystal_shop: { catalog }, player_state: { p_7: poor }, scoreboard: { pos_6: { playerteam: 3 } } };
function publish(table, key, value) {
  tables[table][key] = value;
  for (const sub of listeners) if (sub.table === table) sub.fn(table, key, value);
}

const context = vm.createContext({
  $, DOTATeam_t: { DOTA_TEAM_BADGUYS: 3 }, DOTA_GameState: { DOTA_GAMERULES_STATE_POST_GAME: 11 },
  CLICK_BEHAVIORS: { DOTA_CLICK_BEHAVIOR_NONE: 0 },
  GameUI: { CustomUIConfig: () => cfg, GetClickBehaviors: () => 0, SetMouseCallback(fn) { worldClick = fn; } },
  Game: {
    IsShopOpen: () => nativeOpen, GetState: () => 7, GetGameTime: () => now, EmitSound() {},
    AddCommand(name, fn) { commands[name] = fn; },
    CreateCustomKeyBind(key, command) { bindings[key.toUpperCase()] = command; },
  },
  Players: { GetLocalPlayer: () => 7, GetTeam: () => 3, IsSpectator: () => false, IsLocalPlayerLiveSpectating: () => false },
  GameEvents: {
    Subscribe() {}, Unsubscribe() {},
    SendCustomGameEventToServer(name, data) { sent.push([name, { ...data }]); },
  },
  CustomNetTables: {
    GetTableValue: (table, key) => tables[table][key],
    SubscribeNetTableListener(table, fn) {
      const sub = { table, fn };
      listeners.add(sub);
      return sub;
    },
    UnsubscribeNetTableListener: sub => listeners.delete(sub),
  },
});
function run(filename) {
  vm.runInContext(read("scripts", filename), context, { filename });
}
run("init.js");
for (const [, name] of layout.matchAll(/scripts\/custom_game\/(\w+\.js)"/g)) run(name);
function pressK() {
  const key = bindings.K;
  assert.ok(key, "init.js must register K");
  commands[key]();
  commands["-" + key.slice(1)]();
}

pressK();
assert.equal(cfg.IsWindowOpen("crystal_shop"), false, "native shop blocks K without consuming the next press");
nativeOpen = false;
pressK();
assert.equal(ui.ShopWaiting.visible, true);
publish("crystal_shop", "stock_7", stock);
assert.equal(ui.ShopContent.visible, true);
const hire = ui.item_hire_1, general = ui.general_1;
hire.Offer.onactivate();
assert.equal(sent.length, 0, "left click must not purchase");
assert.equal(ui.PurchaseHint.pulse, "ShopHintPulse");
assert.equal(Number(ui.AttackDamage_Cost.text), 37);
hire.Offer.onmouseover();
assert.match(tip, /#NoEnoughLumber/);
assert.ok(general.Offer.classes.has("ScoreShort"));
assert.equal(ui.hire_way2.visible, true);
ui.hire_way2.onactivate();
hire.Offer.oncontextmenu();
assert.equal(Number(hire.Stock.text), 2, "only server snapshots can change stock");
assert.equal(hire.Offer.pulse, undefined, "no purchase feedback before server confirmation");
publish("player_state", "p_7", { ...poor, crystal: 37, score: 75 });
assert.ok(!general.Offer.classes.has("Unavailable"));
general.Offer.oncontextmenu();
for (const id of ["AttackDamage", "Health", "HealthRegen"]) ui["BossLevelup_" + id].oncontextmenu();
assert.deepEqual(sent.splice(0), [
  ["item_purchased", { ItemName: "item_hire_1", Way: 2 }],
  ["item_purchased", { ItemName: "general_1", Way: 0 }],
  ["boss_levelup", { LevelUpType: "attackdamage" }],
  ["boss_levelup", { LevelUpType: "health" }],
  ["boss_levelup", { LevelUpType: "healthregen" }],
]);

publish("crystal_shop", "stock_7", { ...stock, item_hire_1: { stock: 0, next_restock: now + 6.15 } });
assert.equal(hire.RestockTime.text, "0:06", "network skew should not add a seventh second");
publish("crystal_shop", "stock_7", { ...stock, item_hire_1: { stock: 0, next_restock: now + 6 } });
assert.ok(hire.Offer.classes.has("OutOfStock"));
assert.equal(hire.Offer.pulse, "ShopPurchased");
assert.equal(hire.RestockTime.text, "0:06");
assert.equal(timers.size, 1);
const [task] = timers;
timers.delete(task);
now++;
task.fn();
assert.equal(hire.RestockTime.text, "0:05");
worldClick("pressed", 0);
assert.equal(ui.CrystalShop.hittestchildren, false);
publish("crystal_shop", "stock_7", stock);
publish("player_state", "p_7", poor);
publish("scoreboard", "pos_6", null);
hire.Offer.oncontextmenu();
assert.equal(sent.length, 0);
assert.equal(Number(hire.Stock.text), 0, "hidden shop ignores stock notifications");
assert.ok(!hire.Offer.classes.has("Unavailable"));
pressK(); // Before the close animation ends, re-read the current balance, roster and stock.
assert.equal(timers.size, 0, "no stale close or restock timer");
assert.equal(ui.item_hire_1, hire);
assert.equal(Number(hire.Stock.text), 2);
assert.ok(hire.Offer.classes.has("Unavailable"));
assert.equal(ui.hire_way2.visible, false);
hire.Offer.oncontextmenu();
assert.deepEqual(sent, [["item_purchased", { ItemName: "item_hire_1", Way: 0 }]]);
pressK();
assert.equal(cfg.IsWindowOpen("crystal_shop"), false);
ui.CrystalShop_Button.onactivate();
assert.equal(cfg.IsWindowOpen("crystal_shop"), true);
missing = "general_1";
publish("crystal_shop", "catalog", catalog);
assert.equal(ui.ShopContent.visible, true);
missing = "UnitName";
publish("crystal_shop", "catalog", catalog);
assert.equal(ui.general_1.Offer.oncontextmenu, undefined);
ui.item_hire_1.Offer.oncontextmenu();
assert.equal(sent.at(-1)[1].ItemName, "item_hire_1");
pressK();
missing = undefined;
pressK();
ui.general_1.Offer.oncontextmenu();
assert.equal(sent.at(-1)[1].ItemName, "general_1");
publish("player_state", "p_7", null);
assert.equal(ui.ShopContent.visible, false, "lost player state must invalidate stale prices and input");
publish("player_state", "p_7", poor);
assert.equal(ui.ShopContent.visible, true);
const before = sent.length;
publish("crystal_shop", "catalog", null);
assert.equal(ui.ShopWaiting.visible, true);
ui.general_1.Offer.oncontextmenu();
assert.equal(sent.length, before);
publish("crystal_shop", "catalog", catalog);
assert.equal(ui.ShopContent.visible, true);
console.log("Crystal shop input, server payloads, stock and reopen checks passed.");
