"use strict";

// Exercise the real Panorama scripts. Layout and engine resource binding still need Workshop Tools.
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");
const base = path.resolve(__dirname, "../../content/dota_addons/wangzhetest/panorama");
const read = (folder, file) => fs.readFileSync(path.join(base, folder, "custom_game", file), "utf8");

class Panel {
  constructor(id, parent) {
    this.id = id;
    this.children = [];
    this.style = {};
    this.classes = new Set();
    this.visible = true;
    this.lookups = 0;
    if (parent) this.SetParent(parent);
  }
  GetParent() { return this.parent; }
  SetParent(parent) {
    if (this.parent) this.parent.children = this.parent.children.filter(p => p !== this);
    this.parent = parent;
    parent.children.push(this);
  }
  IsValid() { return !this.invalid; }
  FindChild(id) { return this.children.find(p => p.id === id && p.IsValid()); }
  FindChildTraverse(id) {
    this.lookups++;
    return this.FindChild(id) || this.children.map(p => p.FindChildTraverse(id)).find(Boolean);
  }
  MoveChildAfter(item, target) { assert.equal(item.parent, target.parent); }
  SetPanelEvent(name, fn) { this[name] = fn; }
  ClearPropertyFromCode(key) {
    if (key === "visibility") this.visible = true;
    if (key === "margin") {
      delete this.style.marginLeft;
      delete this.style.marginRight;
    } else delete this.style[key];
  }
  AddClass(key) { this.classes.add(key); }
  RemoveClass(key) { this.classes.delete(key); }
  BHasClass(key) { return this.classes.has(key); }
  SetHasClass(key, value) { if (value) this.AddClass(key); else this.RemoveClass(key); }
  Children() { return this.children; }
  GetChildCount() { return this.children.length; }
  GetChild(i) { return this.children[i]; }
}

function start(layout) {
  const hud = new Panel("Hud"), root = new Panel("CustomUIRoot", hud), host = new Panel(layout, root);
  const ui = {};
  const xml = read("layout", layout + ".xml");
  for (const [, id] of xml.matchAll(/\bid="([^"]+)"/g)) ui[id] = new Panel(id, host);
  // Previous versions left this marker on the config, without the HUD or keybinding APIs.
  const cfg = { __wzInitLoaded: true }, jobs = new Set(), commands = new Map(), keys = {}, disabled = [], sounds = [], sent = [];
  const state = { time: 80, stage: 5, portrait: 1, hp: 100, data: {}, player: 0 };
  const events = new Map(), tables = new Map();
  function subscribe(map, name, fn) {
    const id = Symbol(name);
    map.set(id, { name, fn });
    return id;
  }
  function emit(map, name, ...args) {
    for (const subscription of [...map.values()]) if (subscription.name === name) subscription.fn(...args);
  }
  const $ = Object.assign(selector => {
    const panel = ui[selector.slice(1)];
    assert.ok(panel, layout + " missing " + selector);
    return panel;
  }, {
    GetContextPanel: () => host, Localize: name => name,
    Schedule(delay, fn) { assert.ok(!jobs.has(fn)); jobs.add(fn); return fn; },
    CancelScheduled: fn => jobs.delete(fn),
    DispatchEvent(...args) { state.tooltip = args.at(-1); }
  });
  const context = vm.createContext({
    $, GameUI: { CustomUIConfig: () => cfg, SetMouseCallback() {}, SetDefaultUIEnabled: (...args) => disabled.push(args) },
    DotaDefaultUIElement_t: { DOTA_DEFAULT_UI_TOP_TIMEOFDAY: 0, DOTA_DEFAULT_UI_ENDGAME: 4 },
    DOTA_GameState: { DOTA_GAMERULES_STATE_PRE_GAME: 4, DOTA_GAMERULES_STATE_GAME_IN_PROGRESS: 5,
      DOTA_GAMERULES_STATE_POST_GAME: 6 },
    DOTATeam_t: { DOTA_TEAM_GOODGUYS: 2, DOTA_TEAM_BADGUYS: 3 },
    Game: {
      GetState: () => state.stage, GameStateIs: stage => stage === state.stage,
      GetGameTime: () => state.time, GetDOTATime: () => state.time,
      IsShopOpen: () => !!state.native, EmitSound: name => sounds.push(name),
      AddCommand(name, fn) { assert.ok(!commands.has(name)); commands.set(name, fn); },
      CreateCustomKeyBind(key, cmd) { keys[key] = cmd; }
    },
    Players: { GetLocalPlayer: () => state.player, GetTeam: () => 2, GetPlayerName: () => "<A&B>",
      IsSpectator: () => !!state.spectator,
      IsLocalPlayerLiveSpectating: () => !!state.liveSpectator,
      GetLocalPlayerPortraitUnit: () => state.portrait },
    Entities: { IsValidEntity: id => id > 0, GetHealth: () => state.hp, GetMaxHealth: () => 100,
      GetUnitName: id => id === 7 ? "npc_dummy_build_base" : "npc_unit" },
    GameEvents: { Subscribe: (...args) => subscribe(events, ...args), Unsubscribe: id => events.delete(id),
      SendCustomGameEventToServer: name => sent.push(name) },
    CustomNetTables: { SubscribeNetTableListener: (...args) => subscribe(tables, ...args),
      UnsubscribeNetTableListener: id => tables.delete(id),
      GetTableValue: (table, key) => state.data[table]?.[key],
      GetAllTableValues: table => Object.entries(state.data[table] || {}).map(([key, value]) => ({key, value})) }
  });
  function load(name) { vm.runInContext(read("scripts", name + ".js"), context, { filename: name }); }
  load("init");
  load("custom_ui_manifest");
  assert.deepEqual(disabled, [[0, false], [4, false]]);
  return { ui, cfg, state, hud, root, sent, jobs, sounds, load, tables,
    event: (...args) => emit(events, ...args),
    change: (name, key, data) => emit(tables, name, name, key, data),
    tick() { for (const job of [...jobs]) if (jobs.delete(job)) job(); },
    key(name, release = false) { commands.get(release ? keys[name].replace("+", "-") : keys[name])(); }
  };
}

{
  const t = start("playerstates");
  const { hud, root, ui, cfg, state } = t;
  assert.deepEqual([0, 9, 60, 61].map(cfg.ClockText), ["0:00", "0:09", "1:00", "1:01"]);
  const crystal = new Panel("CrystalShop", root);
  const chat = new Panel("HudChat", hud);
  const gold = new Panel("GoldLabel", new Panel("ShopButton", hud));
  const box = new Panel("PortraitContainer", new Panel("lower_hud", hud));
  new Panel("portraitHUD", box);
  Object.assign(crystal, { actuallayoutwidth: 365, actualuiscale_x: 0.75 });
  const row = { crystal: 480, income: 3, baseincome: 45, woker: 6, tech: 2, score: 150, gold: 900,
    food_count: 8, food_max: 8, ranking_level: 2, ranking_appellation: 1, ranking_rank: 0 };
  state.data.player_state = { p_0: row };
  for (const name of ["init", "native_shop", "native_portrait", "playerstates"]) t.load(name);
  assert.equal(ui.Income_count.text, "48");
  assert.equal(ui.Worker_count.text, "6");
  assert.equal(ui.Food.BHasClass("AtCap"), true);
  assert.equal(gold.text, "900");
  assert.equal(ui.FallbackGold.visible, false);
  t.change("player_state", "p_1", { ...row, gold: 10 });
  assert.equal(gold.text, "900");
  gold.invalid = true;
  t.change("player_state", "p_0", { ...row, gold: 111, food_count: 6 });
  assert.equal(ui.Gold_count.text, "111");
  assert.equal(ui.FallbackGold.visible, true);
  assert.equal(ui.Food.BHasClass("AtCap"), false);
  gold.invalid = false;
  t.tick();
  assert.equal(ui.FallbackGold.visible, false, "the native gold label can return without a phase change");
  t.event("game_rules_state_change");
  state.portrait = 7;
  t.event("dota_player_update_selected_unit");
  t.event("dota_player_update_query_unit");
  t.tick();
  assert.equal(gold.text, "111");
  assert.equal(ui.WzFoundation.parent, box);
  assert.equal(ui.WzFoundation.visible, true);
  state.portrait = 2;
  t.event("dota_player_update_selected_unit");
  t.tick();
  assert.equal(ui.WzFoundation.visible, false);

  cfg.RegisterWindow("crystal_shop");
  cfg.RegisterWindow("flyout_scoreboard");
  t.key("K");
  assert.deepEqual(chat.style, {marginRight: "511px"});
  const lookups = hud.lookups;
  hud.AddClass("HUDFlipped");
  t.tick();
  assert.deepEqual(chat.style, {marginLeft: "511px"});
  crystal.actualuiscale_x = 1;
  t.tick();
  assert.deepEqual(chat.style, {marginLeft: "389px"});
  assert.equal(hud.lookups, lookups, "a stable HUD must not be re-scanned on every tick");
  t.load("native_shop");
  t.load("playerstates");
  assert.equal(t.tables.size, 1);
  assert.equal(t.jobs.size, 1);
  t.key("J");
  assert.deepEqual(chat.style, {});
  assert.equal(cfg.IsWindowOpen("flyout_scoreboard"), true);
  t.key("J", true);
  assert.equal(cfg.IsWindowOpen("flyout_scoreboard"), false);

  let shop = new Panel("shop", hud);
  shop.AddClass("NewHeroShop");
  const guide = new Panel("GridNewShopCategory", shop);
  const category = new Panel("GridBasicItemsCategory", shop);
  const basic = new Panel("GridBasicItems", category);
  function addRow(id) {
    const row = new Panel("row", basic);
    const items = new Panel("ShopItemsContainer", row);
    new Panel("ItemImage", new Panel("item", items)).itemname = "item_armament_" + id;
    new Panel("ShopItemsHeader", row).text = "native";
  }
  [14, 34, 28].forEach(addRow);
  t.key("K");
  state.native = true;
  t.tick();
  assert.deepEqual(guide.style, {}, "unknown grid must keep stock UI");
  assert.deepEqual(chat.style, {});
  addRow(23);
  t.tick();
  assert.equal(guide.style.visibility, "collapse", "recover rows created after native shop opened");
  assert.equal(basic.GetChild(0).FindChild("ShopItemsHeader").text, "#WzOffensePassive");
  shop.invalid = true;
  shop = new Panel("shop", hud);
  shop.AddClass("NewHeroShop");
  guide.SetParent(shop);
  category.SetParent(shop);
  t.tick();
  assert.equal(guide.style.visibility, "collapse", "reapply overrides when the shop root itself is replaced");
  for (const row of basic.children) row.invalid = true;
  basic.children = [];
  t.tick();
  assert.deepEqual(guide.style, {}, "a partial rebuild must restore the guide until the new grid is recognized");
  [14, 34, 28, 23].forEach(addRow);
  t.tick();
  assert.equal(guide.style.visibility, "collapse");
  assert.equal(basic.GetChild(0).style.visibility, "visible");
  assert.equal(basic.GetChild(0).FindChild("ShopItemsHeader").text, "#WzOffensePassive");
  const scans = shop.lookups;
  for (let i = 0; i < 20; i++) t.tick();
  assert.equal(shop.lookups, scans, "an intact grid should only check cached panels");
  shop.AddClass("ShopV2");
  t.tick();
  assert.deepEqual(guide.style, {});
  assert.equal(basic.GetChild(0).FindChild("ShopItemsHeader").text, "native");
  state.spectator = true;
  t.event("player_team");
  assert.equal(root.BHasClass("WzSpectator"), true);
  assert.equal(ui.ResourceDock.BHasClass("HasState"), false);
  state.spectator = false;
  t.event("player_team");
  assert.equal(ui.ResourceDock.BHasClass("HasState"), true);
  state.stage = 6;
  t.tick();
  assert.equal(t.jobs.size, 0);
}

{
  const t = start("playerstates");
  t.load("native_portrait");
  t.load("playerstates");
  for (let i = 0; i < 12; i++) t.tick();
  assert.equal(t.jobs.size, 0, "a client without the native inventory must stop scanning");
  assert.equal(t.ui.FallbackGold.visible, true);
  const gold = new Panel("GoldLabel", new Panel("ShopButton", t.hud));
  t.event("dota_player_update_selected_unit");
  t.change("player_state", "p_0", { gold: 333 });
  assert.equal(t.ui.FallbackGold.visible, false);
  assert.equal(gold.text, "333");
}

{
  const t = start("playerstates");
  t.load("native_portrait");
  t.load("playerstates");
  for (let i = 0; i < 12; i++) t.tick();
  t.event("dota_player_update_selected_unit");
  t.tick();
  t.state.time += 0.4;
  const gold = new Panel("GoldLabel", new Panel("ShopButton", t.hud));
  gold.text = "111";
  const scans = t.hud.lookups;
  for (let i = 0; i < 50; i++) {
    t.event("dota_inventory_changed");
    t.change("player_state", "p_0", { gold: 839 + i });
  }
  assert.equal(t.hud.lookups, scans, "inventory bursts must not rescan immediately");
  assert.equal(t.jobs.size, 1, "coalesce throttled inventory events into one trailing lookup");
  t.state.time += 0.6;
  t.tick();
  assert.equal(t.ui.FallbackGold.visible, false);
  assert.equal(gold.text, "888");
  assert.equal(t.jobs.size, 0);
  gold.invalid = true;
  t.event("dota_inventory_changed");
  assert.equal(t.jobs.size, 1);
  t.state.spectator = true;
  t.event("player_team");
  assert.equal(t.jobs.size, 0, "role changes cancel the pending lookup");
}

{
  const t = start("round");
  t.state.stage = 4;
  t.state.time = -9.5;
  t.load("round");
  assert.equal(t.ui.RoundProgressBarTime.text, "0:10");
  assert.equal(t.ui.RoundNumber.visible, false);
  t.state.stage = 5;
  t.state.time = 106;
  const clock = { round: 9, start_time: 100, period: 40 };
  t.state.data.round_state = { current: clock };
  t.change("round_state", "current", clock);
  t.load("round");
  assert.equal(t.jobs.size, 1);
  t.tick();
  assert.equal(t.ui.RoundProgressBarTime.text, "0:34");
  assert.equal(t.ui.RoundProgressBarOverlay.style.width, "15.0%");
  t.state.time = 135;
  t.tick();
  assert.equal(t.ui.WaveClock.BHasClass("Urgent"), true);
  t.state.time = 141;
  t.tick();
  assert.equal(t.ui.RoundProgressBarTime.text, "0:00");
  assert.equal(t.jobs.size, 0);
  t.change("round_state", "current", { ...clock, round: 10, start_time: 140 });
  assert.equal(t.ui.WaveClock.BHasClass("Urgent"), false);
  t.state.stage = 6;
  t.tick();
  assert.equal(t.jobs.size, 0);
}

{
  const t = start("bosshealthbar");
  const meta = { bossbool: 1, boss1: 10, boss2: 12, bosslife1: 3, bosslife2: 2, showtoother: 0 };
  const ally = { playerteam: 2, playerid: 0, score: 1200, adlevel: 3, hlevel: 2, hrlevel: 1 };
  t.state.data.scoreboard = { meta, pos_1: ally, pos_5: { ...ally, playerteam: 3, playerid: 1, score: 640 } };
  t.load("bosshealthbar");
  assert.equal(t.ui.TeamScore1.text, "1200");
  assert.equal(t.ui.TeamScore2.text, "");
  t.ui.TeamAllScore1.onmouseover();
  assert.match(t.state.tooltip, /&lt;A&amp;B&gt;/);
  assert.equal(t.ui.LevelNumber1.text, "#WzUpgrades 6");
  assert.equal(t.ui.LifeCount2.text, "×2");
  t.state.hp = 23;
  t.tick();
  assert.equal(t.ui.BossHealthBar1.BHasClass("Critical"), true);
  assert.equal(t.ui.Damage1.style.width, "23.00%");
  // A replicated entity can remain valid while fog freezes its last damaged HP.
  for (let i = 0; i < 16; i++) t.tick();
  assert.equal(t.ui.HealthValue2.text, "23 / 100", "pause must not age the last update");
  t.state.time += 2;
  t.tick();
  assert.equal(t.ui.HealthValue1.text, "23 / 100");
  assert.equal(t.ui.HealthValue2.text, "#WzLastKnown 23 / 100");
  assert.ok(t.ui.BossHealthBar2.BHasClass("Recorded"));
  assert.equal(t.ui.BossHealth2.style.width, "23.00%", "never simulate hidden regeneration");
  t.state.spectator = true;
  t.event("player_team");
  t.tick();
  assert.equal(t.ui.HealthValue2.text, "23 / 100");
  assert.equal(t.ui.TeamScore1.text, "1200");
  assert.equal(t.ui.TeamScore2.text, "640", "spectators see both team totals before round 8");
  t.ui.BossLevel2.onmouseover();
  assert.match(t.state.tooltip, /&lt;A&amp;B&gt;/);
  t.state.spectator = false;
  t.event("player_team");
  t.tick();
  assert.equal(t.ui.HealthValue2.text, "23 / 100", "changing roles starts a fresh measurement");
  assert.equal(t.ui.TeamScore2.text, "");
  t.state.liveSpectator = true;
  t.event("player_team");
  assert.equal(t.ui.TeamScore1.text, "1200");
  assert.equal(t.ui.TeamScore2.text, "640", "live spectators see both team totals before round 8");
  t.state.liveSpectator = false;
  t.event("player_team");
  t.state.player = -1;
  t.event("player_team");
  assert.equal(t.ui.TeamScore1.text, "");
  assert.equal(t.ui.TeamScore2.text, "", "unassigned reconnect must not reveal team totals");
  t.state.player = 0;
  t.event("player_team");
  t.state.time += 2;
  t.tick();
  assert.ok(t.ui.BossHealthBar2.BHasClass("Recorded"));
  t.state.hp = 28;
  t.tick();
  assert.equal(t.ui.HealthValue2.text, "28 / 100");
  assert.ok(!t.ui.BossHealthBar2.BHasClass("Recorded"));
  t.state.hp = 100;
  t.tick();
  t.state.time += 3;
  t.tick();
  assert.equal(t.ui.HealthValue2.text, "100 / 100", "full HP can remain unchanged indefinitely");
  t.change("scoreboard", "meta", { ...meta, boss2: -1 });
  t.tick();
  assert.equal(t.ui.HealthValue2.text, "—", "old values cannot belong to another entity");
  t.change("scoreboard", "meta", { ...meta, showtoother: 1 });
  assert.equal(t.ui.TeamScore2.text, "640");
  t.change("scoreboard", "pos_5", null);
  assert.equal(t.ui.TeamScore2.text, "0");
  t.change("scoreboard", "meta", { ...meta, bossbool: 0 });
  t.tick();
  assert.equal(t.jobs.size, 0);
}

{
  const t = start("BossControl");
  t.state.player = -1;
  t.load("BossControl");
  t.event("updatebosscontrollable", { team: 2, player: 0 });
  t.event("updatebosscontrollable", { team: 3, player: 3 });
  t.state.player = 0;
  t.event("player_team");
  assert.equal(t.ui.BossControlButton.BHasClass("Selected"), true);
}

{
  const t = start("BossControl");
  t.cfg.bossController = 0;
  t.load("BossControl");
  const button = t.ui.BossControlButton;
  assert.equal(button.BHasClass("Selected"), true);
  button.onactivate();
  assert.deepEqual(t.sent, []);
  t.change("scoreboard", "meta", { bossbool: 1 });
  button.onactivate();
  assert.deepEqual(t.sent, ["set_boss_controllable"]);
  t.event("updatebosscontrollable", { team: 2, player: 0 });
  button.onmouseover();
  assert.match(t.state.tooltip, /&lt;A&amp;B&gt;/);
  t.event("updatebosscontrollable", { team: 3, player: 1 });
  t.load("BossControl");
  assert.equal(button.BHasClass("Selected"), true);
  button.invalid = true;
  const replacement = t.ui.BossControlButton = new Panel("BossControlButton", button.parent);
  t.load("BossControl");
  assert.equal(t.tables.size, 1, "the host must release subscriptions owned by a replaced button");
  t.change("scoreboard", "meta", { bossbool: 1 });
  assert.equal(replacement.enabled, true);
  assert.equal(button.enabled, false, "the old button must not receive new state");
  t.state.spectator = true;
  replacement.onactivate();
  assert.equal(t.sent.length, 1);
  t.event("player_team");
  assert.equal(replacement.visible, false);
  assert.equal(t.tables.size, 0);
}

{
  const t = start("PlayerTools");
  t.state.player = -1;
  t.ui.PlayerTools.visible = false;
  t.load("PlayerTools");
  assert.equal(t.ui.PlayerToolsButton.visible, false);
  t.state.player = 0;
  t.event("dota_player_update_selected_unit");
  t.ui.PlayerToolsButton.onactivate();
  assert.equal(t.ui.PlayerTools.visible, true);
  assert.equal(t.ui.PlayerTools.BHasClass("Open"), true);
  t.ui.ShowRealDamageToggle.onselect();
  t.state.spectator = true;
  t.ui.ShowRealDamageToggle.ondeselect();
  t.event("player_team");
  assert.equal(t.ui.PlayerTools.BHasClass("Open"), false);
  assert.deepEqual(t.sent, ["update_player_settings"]);
}

{
  const t = start("showmessage");
  t.load("showmessage");
  const error = { Message: "#Low", SoundName: "General.NoGold" };
  t.event("showmessage", error);
  t.event("showmessage", error);
  t.event("showmessage", { SoundName: "General.Buy" });
  assert.deepEqual(t.sounds, ["General.NoGold", "General.Buy"]);
  assert.equal(t.ui.Notice.BHasClass("Error"), true);
  assert.equal(t.ui.Message.text, "#Low");
  t.load("showmessage");
  assert.equal(t.jobs.size, 0);
  t.event("showmessage", { Message: "#Ok", SoundName: "General.Buy" });
  assert.equal(t.ui.Notice.BHasClass("Success"), true);
  assert.equal(t.jobs.size, 1);
  t.tick();
  assert.equal(t.ui.Notice.BHasClass("Show"), false);
}
console.log("PASS combat HUD: native fallback, portrait, hot reload, chat, shops, keys, pause, visibility, king controls and notices");
