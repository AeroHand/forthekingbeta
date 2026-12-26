"use strict";

// node scripts/tests/boards.cjs — run Panorama controllers offline, without simulating layout or rendering.
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");

const read = file => fs.readFileSync(path.resolve(__dirname, "../..", file), "utf8");
const addon = "dota_addons/wangzhetest";
const source = (folder, file) => read("content/" + addon + "/panorama/" + folder + "/custom_game/" + file);
const xml = name => source("layout", name + ".xml");
const scoreboard = xml("flyout_scoreboard");
const defaults = read("game/" + addon + "/addoninfo.txt");
const DOTA_GameState = {
  DOTA_GAMERULES_STATE_HERO_SELECTION: 4,
  DOTA_GAMERULES_STATE_PRE_GAME: 8,
  DOTA_GAMERULES_STATE_GAME_IN_PROGRESS: 10,
};

// Keep repeated XML IDs scoped to each row so the tests can catch stale bindings.
class Panel {
  children = [];
  classes = new Set();
  style = {};
  visible = true;
  hasLabel(text) { return this.text === text || this.children.some(child => child.hasLabel(text)); }
  add(id) {
    const child = new Panel();
    child.id = id;
    this.children.push(child);
    return child;
  }
  load(markup) {
    const stack = [this];
    for (const [, close, attrs, end] of markup.matchAll(/<(\/?)\w+\b([^>]*?)(\/?)>/g)) {
      if (close) { stack.pop(); continue; }
      const panel = stack.at(-1).add(attrs.match(/\bid="(\w+)"/)?.[1]);
      panel.text = attrs.match(/\btext="([^"]+)"/)?.[1];
      if (!end) stack.push(panel);
    }
    return this;
  }
  loadLayout(markup) {
    if (this.layoutFailed === true) return false;
    this.load(this.layoutFailed ? markup.replace('id="' + this.layoutFailed + '"', 'id="Missing"') : markup);
    return true;
  }
  BLoadLayoutSnippet(name) {
    const snippet = scoreboard.match(new RegExp('<snippet name="' + name + '">([\\s\\S]*?)</snippet>'));
    return this.loadLayout(snippet[1]);
  }
  BLoadLayout(url) {
    return this.loadLayout(source("layout", url.split("/").pop()));
  }
  FindChild(id) { return this.children.find(child => child.id === id); }
  RemoveAndDeleteChildren() { this.children = []; }
  FindChildTraverse(id) {
    for (const child of this.children) {
      const match = child.id === id ? child : child.FindChildTraverse(id);
      if (match) return match;
    }
  }
  MoveChildBefore(row, other) {
    this.children.splice(this.children.indexOf(row), 1);
    this.children.splice(this.children.indexOf(other), 0, row);
  }
  SetHasClass(key, on) { if (on) this.classes.add(key); else this.classes.delete(key); }
  SetPanelEvent(key, fn) { this[key] = fn; }
  SetDialogVariable(key, value) { this[key] = value; }
  IsValid() { return true; }
}

function check(language, { dynamicKeys, earlyResults }) {
  const kv = read("game/" + addon + "/panorama/localization/addon_" + language + ".txt");
  const words = Object.fromEntries([...kv.matchAll(/^\s*"(\w+)"\s*"([^"\r\n]*)"/gm)].map(m => m.slice(1)));
  for (const token of ["WzEnemyLocked", "WzLadderEmpty", "WzTeamWins", "Team1Name", "Team2Name"])
    assert.ok(words[token]?.trim(), language + " missing #" + token);
  assert.match(words.WzTeamWins, /\{s:team\}/);

  const cfg = {}, events = {}, commands = {}, keys = {};
  const tables = { scoreboard: {}, player_state: {} }, listeners = new Set(), timers = [];
  let state = DOTA_GameState.DOTA_GAMERULES_STATE_HERO_SELECTION;
  let localPlayer = 7, spectator = false, liveSpectator = false, worldClick, tooltip, layoutFailed = false;
  const api = {
    $: { Schedule(delay, fn) { assert.equal(delay, 0); timers.push(fn); } },
    DOTA_GameState,
    DOTATeam_t: { DOTA_TEAM_GOODGUYS: 2, DOTA_TEAM_BADGUYS: 3 },
    CLICK_BEHAVIORS: { DOTA_CLICK_BEHAVIOR_NONE: 0 },
    GameUI: { CustomUIConfig: () => cfg, SetMouseCallback(fn) { worldClick = fn; }, GetClickBehaviors: () => 0 },
    Game: {
      GetState: () => state, GetGameWinner: () => 3,
      GetPlayerInfo: id => id === 0 ? {player_steamid: "0", player_selected_hero: "npc_dota_hero_kunkka"} : null,
      AddCommand(name, fn) { assert.ok(!commands[name], "duplicate command " + name); commands[name] = fn; },
    },
    Players: {
      GetLocalPlayer: () => localPlayer,
      IsSpectator: () => spectator,
      IsLocalPlayerLiveSpectating: () => liveSpectator,
      GetPlayerName: id => "<p>&" + id,
    },
    GameEvents: {
      Subscribe(name, fn) { assert.ok(!events[name], "duplicate event " + name); events[name] = fn; return name; },
      Unsubscribe(name) { delete events[name]; },
    },
    CustomNetTables: {
      GetAllTableValues: table => Object.entries(tables[table]).map(([key, value]) => ({ key, value })),
      GetTableValue: (table, key) => tables[table][key],
      SubscribeNetTableListener(table, fn) {
        const sub = { table, fn };
        listeners.add(sub);
        return sub;
      },
      UnsubscribeNetTableListener(sub) { assert.ok(listeners.delete(sub), "stale listener"); },
    },
  };
  if (dynamicKeys) {
    api.Game.CreateCustomKeyBind = (key, command) => {
      assert.ok(!keys[key.toUpperCase()], "duplicate key binding " + key);
      keys[key.toUpperCase()] = command;
    };
  } else {
    for (const [, key, command] of defaults.matchAll(/"Key"\s*"(\w)"\s*"Command"\s*"([^"]+)"/g))
      keys[key] = command;
  }
  const press = key => commands[keys[key]]();
  const release = key => commands["-" + keys[key].slice(1)]();
  function publish(table, key, value) {
    if (value) tables[table][key] = value;
    else delete tables[table][key];
    for (const sub of [...listeners]) if (sub.table === table) sub.fn(table, key, value);
  }
  function load(name, root = new Panel().load(xml(name).replace(/<snippets>[\s\S]*?<\/snippets>/, ""))) {
    const find = id => root.FindChildTraverse(id);
    const $ = Object.assign(selector => find(selector.slice(1)), {
      GetContextPanel: () => root, CreatePanel(type, parent, id) {
        const panel = parent.add(id);
        panel.layoutFailed = layoutFailed;
        return panel;
      },
      DispatchEvent(event, target, text) { tooltip = text; },
      Localize: (key, target) => words[key.slice(1)].replace("{s:team}", target?.team),
      Schedule(delay, fn) { timers.push(fn); return fn; },
      CancelScheduled(fn) {
        const index = timers.indexOf(fn);
        assert.notEqual(index, -1, "cancelled an expired timer");
        timers.splice(index, 1);
      },
    });
    const context = vm.createContext({ ...api, $ });
    for (const [, filename] of xml(name).matchAll(/scripts\/custom_game\/(\w+\.js)"/g))
      vm.runInContext(source("scripts", filename), context, { filename });
    return { root, find };
  }

  const init = vm.createContext(api);
  for (let i = 0; i < 2; i++) vm.runInContext(source("scripts", "init.js"), init, { filename: "init.js" });
  for (const key of ["J", "K"]) assert.ok(commands[keys[key]], "unbound " + key);
  if (dynamicKeys) {
    const initial = { ...keys }, registered = Object.keys(commands);
    events.game_rules_state_change();
    assert.equal(timers.length, 0, "no binding work during hero selection");
    for (const next of [DOTA_GameState.DOTA_GAMERULES_STATE_PRE_GAME, DOTA_GameState.DOTA_GAMERULES_STATE_GAME_IN_PROGRESS]) {
      state = next;
      events.game_rules_state_change();
      // Dota can clear the active bindings after dispatching the state event.
      delete keys.J;
      delete keys.K;
      assert.equal(timers.length, 1, "expect one deferred key refresh");
      timers.shift()();
      assert.deepEqual(keys, initial);
      assert.deepEqual(Object.keys(commands), registered, "rebinding must reuse the original commands");
    }
  }
  cfg.RegisterWindow("crystal_shop", () => {}, () => {});
  const { root, find } = load("flyout_scoreboard");
  const rank = load("rank_board").find;
  const cell = (slot, id) => find("ScoreSlot" + slot).FindChildTraverse(id);
  const join = (position, playerid) => publish("scoreboard", "pos_" + position, {
    position, playerid, income: 100 * position, woker: 3, tech: 2, score: 1234567, armaments: 55,
  });
  press("J");
  for (const team of ["Team1", "Team2"])
    assert.ok(find(team).hasLabel("#WzEnemyLocked"), team + " missing #WzEnemyLocked");
  assert.ok(find("PlayerStates").classes.has("BoardOpen"));
  assert.ok(find("ScoreWaiting").visible);
  join(5, 7); join(1, 0); // Local player 7 occupies the first Dire slot.
  assert.equal(cell(5, "BoardAvatar").steamid, "local");
  assert.equal(cell(5, "CommanderImage").visible, false);
  api.Players.GetPlayerSelectedHero = pid => pid === 7 ? "npc_dota_hero_furion" : "";
  join(5, 7);
  assert.equal(cell(5, "CommanderImage").heroname, "npc_dota_hero_furion");
  assert.ok(cell(5, "BoardIdentity").classes.has("HasBothPortraits"));
  assert.equal(cell(1, "CommanderImage").heroname, "npc_dota_hero_kunkka");
  assert.equal(cell(1, "BoardAvatar").visible, false);
  join(1, 6);
  assert.equal(cell(1, "CommanderImage").visible, false, "no stale portrait for an unknown player");
  join(1, 0);
  assert.ok(!find("ScoreWaiting").visible);
  assert.ok(find("Team1").classes.has("StatsHidden"));
  for (const id of ["Income", "Workers", "Tech", "Score", "Armaments"]) assert.equal(cell(1, id).text, "");
  assert.equal(cell(5, "Income").text, 500);
  cell(5, "BoardIdentity").onmouseover();
  assert.match(tooltip, /&lt;p&gt;&amp;7/);
  join(3, 4); join(2, 1); join(6, 2); join(7, 3);
  assert.deepEqual(find("Team1Rows").children.map(p => p.id), ["ScoreSlot1", "ScoreSlot2", "ScoreSlot3"]);
  publish("scoreboard", "meta", { showtoother: 1 });
  assert.equal(cell(1, "Score").text, 1234567);
  publish("scoreboard", "meta", { showtoother: 0 });
  assert.equal(cell(1, "Score").text, "");
  liveSpectator = true;
  load("flyout_scoreboard", root);
  assert.ok(!find("Team1").classes.has("StatsHidden"));
  assert.equal(cell(1, "Score").text, 1234567);
  liveSpectator = false;
  localPlayer = -1;
  load("flyout_scoreboard", root);
  assert.ok(find("Team1").classes.has("StatsHidden"));
  assert.equal(cell(1, "Score").text, "");
  assert.equal(cell(6, "Score").text, "");
  localPlayer = 7;
  load("flyout_scoreboard", root);
  publish("scoreboard", "pos_5", null);
  assert.equal(cell(6, "Score").text, "", "hide stats until the reconnecting player's side is known");
  join(5, 7);
  assert.equal(cell(6, "Income").text, 600);
  load("flyout_scoreboard", root);
  assert.equal(listeners.size, 1);
  press("K"); release("K"); release("J");
  assert.ok(cfg.IsWindowOpen("crystal_shop"));
  assert.ok(!find("PlayerStates").classes.has("BoardOpen"));
  assert.equal(listeners.size, 0);
  publish("scoreboard", "pos_2", null);
  load("flyout_scoreboard", root);
  spectator = true;
  press("J");
  assert.ok(!cfg.IsWindowOpen("crystal_shop"));
  assert.equal(find("ScoreSlot2").visible, false, "stale row after closed-window reload");
  assert.equal(cell(1, "Income").text, 100);
  join(2, 1);
  release("J");
  const row = find("ScoreSlot2");
  for (let i = 0; i < 10; i++) { press("J"); release("J"); }
  assert.equal(find("ScoreSlot2"), row);
  assert.equal(find("Team1Rows").children.length, 3);
  assert.equal(listeners.size, 0);
  layoutFailed = dynamicKeys ? true : "BoardAvatar";
  press("J");
  join(4, 3);
  assert.equal(find("ScoreSlot4").visible, false);
  assert.equal(find("ScoreSlot2").visible, true);
  release("J");
  layoutFailed = false;
  find("ScoreSlot4").layoutFailed = false;
  press("J");
  assert.equal(cell(4, "Income").text, 400);
  release("J");

  spectator = false;
  rank("RankboardButton").onactivate();
  assert.equal(rank("LadderMessage").text, "#WzLadderEmpty");
  assert.equal(rank("PersonalRank").visible, false);
  publish("player_state", "p_7", { ranking_rank: 0, ranking_score: 0 });
  assert.equal(rank("PersonalRank").visible, false);
  publish("player_state", "p_7", { ranking_rank: 2, ranking_score: 422 });
  assert.equal(rank("PersonalRank").visible, true);
  assert.equal(rank("LadderValue").text, 422);
  rank("OpenPlayerStats").onactivate();
  assert.ok(cfg.IsWindowOpen("flyout_scoreboard") && !cfg.IsWindowOpen("rank_board"));
  worldClick("pressed", 0);
  assert.equal(listeners.size, 0);

  // Lua sends 1-based fields in the same frame it creates the dynamic results panel.
  const results = {
    playercount: 2, playerid: { 1: 7, 2: 0 }, playerposition: { 1: 5, 2: 1 }, team: { 1: 3, 2: 2 },
    rank_mode: true, rankingscore: { 1: 422, 2: 700 }, rankingaddscore: { 1: 22, 2: -15 },
    mvpplayerposition: 5, mvp: { 1: 50, 2: 0 }, damagetoking: { 1: 80, 2: 0 }, damagetoking1: 0, damagetoking2: 80,
  };
  const finish = events.end_screen_player_states;
  press("K");
  assert.ok(cfg.IsWindowOpen("crystal_shop"));
  if (earlyResults) finish(results);
  const { root: resultRoot, find: end } = load("end_screen");
  assert.ok(!cfg.IsWindowOpen("crystal_shop"));
  load("end_screen", resultRoot);
  if (!earlyResults) {
    assert.equal(timers.length, 1, "only the current results panel may schedule a fallback");
    if (dynamicKeys) {
      timers.shift()();
      assert.ok(end("NoResults").visible);
    }
    finish(results);
  }
  assert.equal(timers.length, 0, "a complete result must release its fallback timer");
  assert.ok(end("MatchResults").visible && !end("NoResults").visible);
  assert.ok(end("EndScreenVictory").text.includes(words.Team2Name));
  const mine = id => end("ResultSlot2_1").FindChildTraverse(id);
  const other = id => end("ResultSlot1_1").FindChildTraverse(id);
  assert.equal(mine("MatchPoints").text, "422 (+22)");
  assert.equal(other("MatchPoints").text, "-15");
  assert.equal(other("KingShare").text, "0%");
  assert.ok(mine("MVP").visible && !other("MVP").visible);
  assert.ok(mine("Star5").classes.has("Earned"));
  spectator = true;
  finish(results);
  assert.equal(other("MatchPoints").text, "700 (-15)");
  spectator = false;
  liveSpectator = true;
  finish(results);
  assert.equal(other("MatchPoints").text, "700 (-15)");
  liveSpectator = false;
  localPlayer = -1;
  finish(results);
  assert.equal(mine("MatchPoints").text, "+22");
  assert.equal(other("MatchPoints").text, "-15");
  localPlayer = 7;
  finish({ ...results, rank_mode: "0", playercount: 1 });
  assert.equal(mine("MatchPoints").text, "");
  assert.equal(end("Team1").visible, false);
  press("J"); press("K");
  assert.ok(!cfg.IsWindowOpen("flyout_scoreboard") && !cfg.IsWindowOpen("crystal_shop"));
  // A client missing the separately compiled row layout must still be able to exit.
  for (layoutFailed of [true, "BoardAvatar", "BoardName", "KingShare", "Star5"]) {
    const failed = load("end_screen").find;
    assert.ok(failed("EndScreenWindow").classes.has("Ready"));
    assert.ok(failed("CloseButton").visible);
    assert.ok(!failed("MatchResults").visible && failed("NoResults").visible);
  }
  layoutFailed = false;
  const hud = new Panel(), voice = hud.add("VoiceChat");
  voice.add("Captions");
  voice.ClearPropertyFromCode = prop => {
    assert.equal(prop, "margin");
    delete voice.style.marginBottom;
  };
  let exits = 0;
  cfg.GetNativeHud = () => hud;
  api.Game.FinishGame = () => exits++;
  const restored = load("end_screen");
  load("end_screen", restored.root);
  assert.equal(voice.style.marginBottom, "10px");
  restored.find("CloseButton").onactivate();
  assert.equal(exits, 1);
  assert.deepEqual(voice.style, {});
}

check("schinese", { dynamicKeys: true, earlyResults: true });
check("english", { dynamicKeys: true, earlyResults: false });
check("russian", { dynamicKeys: false, earlyResults: true });
check("japanese", { dynamicKeys: false, earlyResults: false });
console.log("Boards passed in four languages: privacy, roster changes, reload, ladder, J/K rebinding and result timing.");
