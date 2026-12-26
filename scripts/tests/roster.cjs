"use strict";

// node scripts/tests/roster.cjs — exercise the actual Panorama scripts without launching Dota.
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");

const repo = path.resolve(__dirname, "../..");
const addon = "dota_addons/wangzhetest";
const game = path.join(repo, "game", addon);
const read = (dir, file) => fs.readFileSync(path.join(repo, "content", addon, "panorama", dir, "custom_game", file), "utf8");
const kinds = [..."QWEDFGRX"];
const PRE = 7;
const init = new vm.Script(read("scripts", "init.js"), { filename: "init.js" });
const templates = {};
for (const name of ["action_bar", "action_bar_ability"]) {
  const xml = read("layout", name + ".xml");
  const [, script] = xml.match(/scripts\/custom_game\/(\w+\.js)"/);
  templates[name] = {
    ids: [...xml.matchAll(/\bid="(\w+)"/g)].map(m => m[1]),
    script: new vm.Script(read("scripts", script), { filename: script }),
  };
}

// Check fallback prices against the server's KV, independently of the generated JS lookup.
const kv = fs.readFileSync(path.join(game, "scripts/npc/kv/abilities/build_abilities.kv"), "utf8");
const costs = {};
for (const [, name, fields] of kv.matchAll(/^\s*"([QWEDFGRX]\d+_00)"\s*\{([^{}]*)/gm)) {
  costs[name] = {
    gold: Number(fields.match(/"AbilityGoldCost"\s*"(\d+)"/)[1]),
    food: Number(fields.match(/"AbilityManaCost"\s*"(\d+)"/)[1]),
  };
}

function start(options = {}) {
  const state = {
    phase: PRE, seconds: 30, player: 1, base: 100, portrait: 0, locked: true, cooldown: 0,
    // The engine may interleave hidden abilities and unused indices in a different order.
    names: ["W5_00", "kexuanmajia", "Q7_00", null, "E3_00", "R6_00", "D6_00", "G8_00", "F2_00", "X1_00"],
    ...options,
  };
  const sent = [], casts = [], listeners = new Set(), net = new Set(), timers = new Set();
  const stats = { scans: 0, lists: 0, images: 0, writes: 0 };
  const api = {
    DOTA_GameState: { DOTA_GAMERULES_STATE_PRE_GAME: PRE },
    Game: {
      GameStateIs: v => state.phase === v, GameStateIsAfter: v => state.phase > v,
      GetDOTATime: () => -state.seconds, GetGameTime: () => 10, GetStateTransitionTime: () => 10 + state.seconds,
      IsInAbilityLearnMode: () => false,
    },
    GameEvents: {
      Subscribe(name, fn) { const sub = { name, fn }; listeners.add(sub); return sub; },
      Unsubscribe: sub => listeners.delete(sub),
      SendCustomGameEventToServer: (name, data) => sent.push([name, { ...data }]),
    },
    CustomNetTables: {
      GetTableValue: () => ({ gold: 700, food_count: 1, food_max: 16 }),
      SubscribeNetTableListener(table, fn) { net.add(fn); return fn; },
      UnsubscribeNetTableListener: fn => net.delete(fn),
    },
    Players: {
      GetLocalPlayer: () => state.player, IsValidPlayerID: i => i >= 0 && i < 10,
      IsSpectator: () => state.spectator, IsLocalPlayerLiveSpectating: () => state.live,
      GetLocalPlayerPortraitUnit: () => state.portrait,
    },
    Entities: {
      GetAllCreatureEntities() { stats.scans++; return [101, 0, state.base]; },
      IsValidEntity: i => i >= 0 && (i === 101 || i === state.base || !!state.names[i]),
      GetUnitName: i => i >= 100 ? "npc_dummy_build_base" : "hero",
      GetPlayerOwnerID: i => i === state.base ? 1 : 2, IsControllableByPlayer: () => !state.blocked,
      IsAlive: () => true, IsStunned: () => state.locked,
      GetAbilityCount() { stats.lists++; return state.names.length; },
      GetAbility: (unit, i) => state.names[i] ? i : -1, GetAbilityByName: (unit, name) => state.names.indexOf(name),
    },
    Abilities: {
      GetAbilityName: i => state.names[i], GetKeybind: i => state.names[i][0],
      GetManaCost: i => costs[state.names[i]].food, GetCustomValueFor: () => state.price || 0,
      GetLocalPlayerActiveAbility: () => -1, GetLevel: () => 1, IsPassive: () => false,
      GetAutoCastState: () => false, GetToggleState: () => false, IsOwnersManaEnough: () => true,
      IsCooldownReady: () => !state.cooldown, GetCooldownTimeRemaining: () => state.cooldown, GetCooldownLength: () => 4,
      ExecuteAbility: (i, unit) => casts.push([state.names[i], unit]),
    },
  };

  class Panel {
    constructor() { this.ids = {}; this.classes = {}; this.style = {}; this.visible = true; }
    IsValid() { return !this.invalid; }
    SetHasClass(key, on) { this.classes[key] = on; stats.writes++; }
    SetPanelEvent(name, fn) { this[name] = fn; }
    SetImage(src) { this.src = src; stats.images++; }
    GetChildCount() { return Object.keys(this.ids).length; }
    GetChild(i) { return Object.values(this.ids)[i]; }
    FindChild(id) { return this.ids[id]; }
    MoveChildBefore(panel, other) {
      const entries = Object.entries(this.ids).filter(([, p]) => p !== panel);
      entries.splice(entries.findIndex(([, p]) => p === other), 0, [panel.id, panel]);
      this.ids = Object.fromEntries(entries);
    }
    RemoveAndDeleteChildren() { this.ids = {}; }
    BLoadLayout(url) {
      if (state.missingSlot && url.includes("action_bar_ability")) return false;
      this.template = templates[path.basename(url, ".xml")];
      for (const id of this.template.ids) {
        if (id !== state.missingField) this.ids[id] = new Panel();
      }
      this.reload();
    }
    reload() {
      const $ = Object.assign(selector => this.ids[selector.slice(1)], {
        GetContextPanel: () => this, Localize: key => key,
        Schedule(delay, fn) { const task = { fn }; timers.add(task); return task; },
        CancelScheduled: task => timers.delete(task),
        CreatePanel(type, parent, id) { assert.ok(!parent.ids[id]); return parent.ids[id] = Object.assign(new Panel(), { id }); },
        DispatchEvent(event, button, name, unit) { state.tip = name && [name, unit]; },
      });
      this.template.script.runInNewContext({ ...api, $ });
    }
  }

  // The manifest owns the observer predicate and its own listeners, outside the roster layout.
  const cfg = {};
  api.GameUI = { CustomUIConfig: () => cfg, SetMouseCallback() {} };
  init.runInNewContext({ ...api, Game: { AddCommand() {} }, GameEvents: { Subscribe() {} } });
  const host = new Panel();
  host.BLoadLayout("action_bar.xml");
  const ui = host.ids, active = () => ui.RosterSurface.classes.RosterActive;
  const slot = kind => ui.RosterSlots.ids["BuildSlot" + kind];
  const pick = kind => slot(kind).ids.BuildButton.onactivate();
  const confirm = () => ui.RosterConfirm.onactivate();
  function emit(name) { for (const sub of [...listeners]) if (sub.name === name) sub.fn(); }
  function phase(value) { state.phase = value; emit("game_rules_state_change"); }
  function tick() {
    assert.equal(timers.size, 1, "expected exactly one pending roster refresh");
    const [task] = timers;
    timers.delete(task);
    task.fn();
  }
  function finish() {
    phase(PRE + 1);
    assert.equal(active(), false);
    assert.equal(timers.size + listeners.size + net.size, 0, "roster work survived PRE_GAME");
    assert.ok(!state.tip);
  }
  return { state, host, ui, active, slot, pick, confirm, tick, emit, phase, finish, stats, sent, casts, timers, listeners, net };
}

{
  const t = start({ phase: PRE - 1 });
  assert.equal(t.active(), false);
  assert.equal(t.timers.size, 0);
  t.phase(PRE);
  assert.ok(t.active());
  assert.equal(t.ui.RosterTime.text, "0:30");
  assert.equal(t.ui.RosterSlots.GetChildCount(), 8);
  for (const [index, kind] of kinds.entries()) {
    const name = t.state.names.find(n => n && n[0] === kind);
    const { BuildGold, BuildFood, BuildImage, BuildHotkey } = t.slot(kind).ids;
    assert.equal(t.ui.RosterSlots.GetChild(index), t.slot(kind), "slot order");
    assert.equal(Number(BuildGold.text), costs[name].gold, name);
    assert.equal(Number(BuildFood.text), costs[name].food, name);
    const icon = name.toLowerCase() + "_png.vtex";
    assert.equal(BuildImage.src, "s2r://panorama/images/spellicons/" + icon);
    assert.ok(fs.statSync(path.join(game, "panorama/images/spellicons", icon + "_c")).size);
    assert.equal(BuildHotkey.visible, false);
  }
  const initial = { ...t.stats };
  for (let i = 0; i < 50; ++i) t.tick();
  assert.deepEqual(t.stats, initial, "no idle rebinds or redundant class writes");
  for (let i = 0; i < 50; ++i) t.emit("dota_ability_changed");
  t.tick();
  assert.equal(t.stats.lists, initial.lists + 1);
  assert.equal(t.stats.images, 8);
  const [update] = t.net;
  const poor = { gold: 0, food_count: 16, food_max: 16 };
  update("player_state", "p_2", poor);
  t.tick();
  assert.equal(t.slot("X").classes.ShortGold, false);
  update("player_state", "p_1", poor);
  t.tick();
  assert.ok(t.slot("X").classes.ShortGold && t.slot("X").classes.ShortFood);
  t.pick("W");
  t.state.seconds = 0;
  t.tick();
  assert.equal(t.ui.RosterTime.text, "0:00");
  t.slot("W").ids.BuildButton.onmouseover();
  assert.deepEqual(t.state.tip, ["W5_00", 100]);
  t.finish();
  t.confirm();
  assert.deepEqual(t.sent, [], "timeout must not consume a reroll");
}

// All 93 legal decisions, including keep-all, with attempts to add a fourth unit and confirm twice.
let decisions = 0;
for (let mask = 0; mask < 256; mask++) {
  const selected = kinds.filter((kind, i) => mask & (1 << i));
  if (selected.length > 3) continue;
  const t = start({ seconds: 5 });
  for (const kind of selected) t.pick(kind);
  if (selected.length === 3) {
    const other = kinds.find(kind => !selected.includes(kind));
    assert.equal(t.slot(other).classes.AtLimit, true);
    t.pick(other);
    assert.equal(t.slot(other).classes.Marked, false);
  }
  assert.equal(t.ui.RosterCount.text, selected.length + " / 3");
  assert.equal(t.ui.ConfirmText.text, selected.length ? "#WzRosterConfirm" : "#WzRosterKeep");
  assert.equal(t.sent.length + t.casts.length, 0);
  t.confirm();
  assert.equal(t.active(), false, "confirmation must hide the inner surface synchronously");
  t.confirm();
  t.tick();
  const expected = Object.fromEntries(kinds.map(kind => [kind, Number(selected.includes(kind))]));
  assert.deepEqual(t.sent, [["reroll", expected]]);
  t.finish();
  decisions++;
}
assert.equal(decisions, 93);

{
  const t = start({ base: -1 });
  t.state.base = 100;
  const last = t.state.names.pop();
  t.tick();
  assert.ok(!t.active(), "partial roster must not accept a decision");
  t.state.names.push(last);
  t.tick();
  assert.ok(t.active());
  t.finish();
}

{
  const t = start({ portrait: 100, locked: false, price: "321" });
  assert.equal(t.ui.RosterSurface.classes.Choosing, false, "no second reroll after reconnect");
  assert.equal(t.slot("W").ids.BuildGold.text, "321", "a positive engine price takes precedence");
  t.confirm();
  assert.equal(t.sent.length, 0);
  t.finish();
}

{
  const t = start({ base: -1 });
  assert.ok(!t.active());
  t.state.base = 100;
  t.tick();
  t.pick("Q");
  t.pick("R");
  t.pick("Q");
  const listeners = t.listeners.size;
  t.host.classes.WzPanel = true;
  t.host.reload();
  assert.equal(t.host.classes.WzPanel, false);
  assert.equal(t.listeners.size, listeners);
  assert.equal(t.net.size, 1);
  assert.equal(t.ui.RosterSlots.GetChildCount(), 8);
  assert.equal(t.ui.RosterCount.text, "1 / 3");
  assert.equal(t.slot("R").classes.Marked, true);
  t.confirm();
  t.tick();
  t.host.reload();
  assert.ok(!t.active());
  assert.equal(t.sent.length, 1);

  t.state.locked = false;
  t.state.portrait = 100;
  t.state.names[t.state.names.indexOf("R6_00")] = "R3_00";
  t.emit("dota_player_update_selected_unit");
  t.tick();
  assert.equal(t.ui.RosterSurface.classes.Choosing, false);
  assert.equal(t.slot("R").ids.BuildHotkey.text, "R");
  assert.equal(Number(t.slot("R").ids.BuildGold.text), costs.R3_00.gold);
  t.pick("R");
  assert.deepEqual(t.casts, [["R3_00", 100]]);
  t.state.cooldown = 1.5;
  t.state.names.pop();
  t.emit("dota_ability_changed");
  t.tick();
  assert.equal(t.slot("X").visible, false);
  assert.equal(t.slot("R").ids.BuildCooldownTime.text, "2");
  t.state.portrait = 101;
  t.pick("R");
  assert.equal(t.casts.length, 1, "stale selection must not issue a cast");
  t.emit("dota_player_update_query_unit");
  t.tick();
  assert.ok(!t.active());
  t.finish();
}

{
  const t = start({ player: -1 });
  assert.equal(t.active(), false);
  t.state.player = 1;
  t.emit("dota_player_update_selected_unit");
  assert.equal(t.active(), true);
  t.slot("W").reload();
  t.pick("W");
  assert.equal(t.slot("W").classes.Marked, true);
  t.state.live = true;
  t.confirm();
  assert.equal(t.sent.length, 0);
  t.tick();
  assert.equal(t.active(), false);
  assert.equal(t.net.size + t.timers.size, 0);
  t.state.live = false;
  t.emit("player_team");
  assert.equal(t.active(), true);
  t.confirm();
  assert.equal(t.sent[0][1].W, 1);
  t.finish();
}
{
  const t = start({ missingSlot: true });
  assert.equal(t.active(), false);
  t.state.missingSlot = false;
  t.tick();
  assert.equal(t.active(), true);
  assert.equal(t.ui.RosterSlots.GetChildCount(), 8);
  t.finish();
}
{
  const t = start({ missingField: "BuildImage" });
  assert.equal(t.active(), false);
  t.state.missingField = null;
  t.tick();
  assert.equal(t.active(), true);
  const slot = t.slot("E");
  t.pick("E");
  delete slot.ids.BuildFood;
  slot.reload();
  t.confirm();
  assert.deepEqual(t.sent, [], "a missing child cannot submit a hidden pick between refreshes");
  t.tick();
  assert.equal(t.active(), false, "a child reload must be noticed without an ability event");
  t.tick();
  assert.equal(t.active(), true);
  assert.equal(t.ui.RosterSlots.GetChildCount(), 8);
  assert.equal(t.slot("E"), slot);
  assert.equal(slot.classes.Marked, true);
  assert.equal(Number(slot.ids.BuildFood.text), costs.E3_00.food);
  t.finish();
}
{
  const t = start();
  t.pick("E");
  t.state.missingField = "BuildFood";
  delete t.slot("E").ids.BuildFood;
  t.slot("E").reload();
  for (let i = 0; i < 12 && t.timers.size; i++) t.tick();
  assert.equal(t.active(), false);
  assert.equal(t.timers.size, 0, "a damaged child layout has a finite retry budget");
  t.confirm();
  assert.deepEqual(t.sent, []);
  t.state.missingField = null;
  t.emit("dota_player_update_selected_unit");
  t.tick();
  assert.equal(t.active(), true);
  t.confirm();
  assert.equal(t.sent[0][1].E, 1);
  t.finish();
}
{
  const t = start();
  t.pick("E");
  const next = t.slot("D");
  t.slot("E").invalid = true;
  delete t.ui.RosterSlots.ids.BuildSlotE;
  t.confirm();
  assert.deepEqual(t.sent, []);
  t.tick();
  assert.equal(t.ui.RosterSlots.GetChildCount(), 8, "a removed slot must not reuse its neighbor");
  assert.equal(t.ui.RosterSlots.GetChild(2), t.slot("E"));
  assert.equal(t.ui.RosterSlots.GetChild(3), next);
  assert.equal(t.slot("E").classes.Marked, true);
  t.pick("D");
  t.confirm();
  assert.equal(t.sent[0][1].E + t.sent[0][1].D, 2);
  t.finish();
}
for (const options of [{ phase: PRE + 1 }, { player: -1 }, { player: 15 }, { spectator: true }, { live: true },
                       { blocked: true }, { base: -1 }, { locked: false }]) {
  const t = start(options);
  for (let i = 0; i < 15 && t.timers.size; i++) t.tick();
  assert.equal(t.timers.size, 0, "hidden roster kept polling");
  assert.equal(t.active(), false);
  t.confirm();
  assert.equal(t.sent.length, 0);
  t.finish();
}

{
  const t = start({ base: -1 });
  for (let i = 0; i < 15 && t.timers.size; i++) t.tick();
  t.state.base = 100;
  t.emit("dota_ability_changed");
  t.tick();
  assert.equal(t.active(), false, "global broadcasts should not rescan the map");
  t.emit("dota_player_update_selected_unit");
  t.tick();
  assert.equal(t.active(), true, "a selection change should recover a late base without selecting it");
  t.finish();
}

// Exercise the actual shop class publishers and check the matching rules. Pixel layout needs Dota.
{
  const cfg = {}, classes = {};
  const root = { id: "CustomUIRoot", IsValid: () => true, SetHasClass(key, on) { classes[key] = on; } };
  const ctx = { GetParent: () => root };
  let nativeOpen = false, checkShop;
  const context = vm.createContext({
    $: { GetContextPanel: () => ctx, Schedule(delay, fn) { checkShop = fn; return fn; } },
    GameUI: { CustomUIConfig: () => cfg, SetMouseCallback() {} },
    GameEvents: { Subscribe() {} },
    Game: { AddCommand() {}, GetState: () => PRE, IsShopOpen: () => nativeOpen },
    DOTA_GameState: { DOTA_GAMERULES_STATE_POST_GAME: PRE + 2 },
    Players: { GetLocalPlayer: () => 1, IsSpectator: () => false },
  });
  for (const filename of ["init.js", "native_shop.js"]) vm.runInContext(read("scripts", filename), context, { filename });
  assert.equal(classes.WzSpectator, false);
  context.Players.IsSpectator = () => true;
  assert.equal(cfg.IsLocalObserver(), true);
  context.Players.IsSpectator = () => false;
  context.Players.IsLocalPlayerLiveSpectating = () => true;
  assert.equal(cfg.IsLocalObserver(), true);
  context.Players.IsLocalPlayerLiveSpectating = () => false;
  const css = read("styles", "action_bar.css").replace(/\/\*[\s\S]*?\*\//g, "");
  const hidden = [...css.matchAll(/([^{}]+)\{[^{}]*visibility:\s*collapse\s*;[^{}]*\}/g)]
    .flatMap(m => m[1].split(",").map(s => s.trim().replace(/\s+/g, " ")));
  for (const cls of ["WzNativeShopOpen", "WzCrystalShopOpen"]) {
    assert.ok(hidden.includes("." + cls + " #RosterSurface.RosterActive"), cls);
  }
  cfg.OpenWindow("crystal_shop");
  assert.equal(classes.WzCrystalShopOpen, true);
  nativeOpen = true;
  checkShop();
  assert.equal(classes.WzNativeShopOpen, true);
  assert.equal(classes.WzCrystalShopOpen, false);
  nativeOpen = false;
  checkShop();
  assert.equal(classes.WzNativeShopOpen, false);
}
console.log("PASS roster: 8 slots, 93 decisions, timer, ownership, hot reload, casting, shop visibility rules and cleanup");
