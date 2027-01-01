import { execFileSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const REPO_ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const NPC_REL = "game/dota_addons/wangzhetest/scripts/npc";
const args = process.argv.slice(2);
const contractsOnly = args.length === 1 && args[0] === "--contracts";
const commit = /^[0-9a-f]{7,40}$/i;
if (!contractsOnly && args.length && (args[0] !== "--from" || !commit.test(args[1] ?? "") ||
    !(args.length === 2 || (args.length === 4 && args[2] === "--to" && commit.test(args[3]))))) {
  throw new Error("Usage: node scripts/verify-kv-split.mjs [--contracts | --from <hash> [--to <hash>]]");
}
const baseline = args[1] || "HEAD";
const targetRef = args[3];

const TARGETS = [
  { file: "npc_units_custom.txt", rootKey: "DOTAUnits", expectDatadriven: 0 },
  { file: "npc_abilities_custom.txt", rootKey: "DOTAAbilities", expectDatadriven: 477 },
  { file: "npc_items_custom.txt", rootKey: "DOTAAbilities", expectDatadriven: 0 },
  { file: "npc_abilities_override.txt", rootKey: "DOTAAbilities", expectDatadriven: 0 },
];

function tokenizeKV(text, sourceLabel) {
  const tokens = [];
  let i = 0;
  let line = 1;
  const len = text.length;

  while (i < len) {
    const ch = text[i];
    if (ch === "\n") {
      line++;
      i++;
      continue;
    }
    if (ch === " " || ch === "\t" || ch === "\r" || ch === "\ufeff") {
      i++;
      continue;
    }
    if (ch === "/" && text[i + 1] === "/") {
      while (i < len && text[i] !== "\n") i++;
      continue;
    }
    if (ch === "{" || ch === "}") {
      tokens.push({ type: ch, value: ch, line });
      i++;
      continue;
    }
    if (ch === "#" && text.startsWith("#base", i) && /\s/.test(text[i + 5] ?? "")) {
      const start = i;
      while (i < len && text[i] !== "\n") i++;
      const raw = text.slice(start, i).trim();
      const m = raw.match(/^#base\s+(?:"([^"]+)"|(\S+))$/);
      if (!m) {
        throw new Error(`Invalid #base directive at ${sourceLabel}:${line}: ${raw}`);
      }
      tokens.push({ type: "base", value: m[1] ?? m[2], line });
      continue;
    }
    if (ch === '"') {
      const startLine = line;
      i++;
      let val = "";
      while (i < len) {
        const c = text[i];
        if (c === "\\" && i + 1 < len && (text[i + 1] === '"' || text[i + 1] === "\\")) {
          val += c + text[i + 1];
          i += 2;
          continue;
        }
        if (c === '"') {
          i++;
          break;
        }
        if (c === "\n") line++;
        val += c;
        i++;
      }
      tokens.push({ type: "str", value: val, line: startLine });
      continue;
    }
    const start = i;
    while (i < len && !" \t\r\n{}\"/".includes(text[i])) i++;
    if (i === start) {
      throw new Error(`Unexpected character ${JSON.stringify(ch)} at ${sourceLabel}:${line}`);
    }
    tokens.push({ type: "str", value: text.slice(start, i), line });
  }
  return tokens;
}

function parseBlock(tokens, state, sourceLabel) {
  const entries = [];
  while (state.idx < tokens.length && tokens[state.idx].type !== "}") {
    const keyTok = tokens[state.idx++];
    if (keyTok.type !== "str") {
      throw new Error(`Expected key at ${sourceLabel}:${keyTok.line}, got ${keyTok.type}`);
    }
    const valTok = tokens[state.idx++];
    if (!valTok) {
      throw new Error(`Unexpected EOF after key ${JSON.stringify(keyTok.value)} at ${sourceLabel}:${keyTok.line}`);
    }
    if (valTok.type === "str") {
      entries.push([keyTok.value, valTok.value]);
    } else if (valTok.type === "{") {
      const child = parseBlock(tokens, state, sourceLabel);
      entries.push([keyTok.value, child]);
    } else {
      throw new Error(`Expected value or '{' after key ${JSON.stringify(keyTok.value)} at ${sourceLabel}:${valTok.line}`);
    }
  }
  if (state.idx >= tokens.length || tokens[state.idx].type !== "}") {
    throw new Error(`Unclosed '{' in ${sourceLabel}`);
  }
  state.idx++;
  return entries;
}

function parseKVDocument(text, sourceLabel, expectedRoot) {
  const tokens = tokenizeKV(text, sourceLabel);
  const state = { idx: 0 };
  const bases = [];
  while (state.idx < tokens.length && tokens[state.idx].type === "base") {
    bases.push(tokens[state.idx++].value);
  }
  const rootTok = tokens[state.idx++];
  if (!rootTok || rootTok.type !== "str") {
    throw new Error(`Missing root key in ${sourceLabel}`);
  }
  if (rootTok.value !== expectedRoot) {
    throw new Error(`Expected root key ${expectedRoot} in ${sourceLabel}, got ${rootTok.value}`);
  }
  const openTok = tokens[state.idx++];
  if (!openTok || openTok.type !== "{") {
    throw new Error(`Expected '{' after root key in ${sourceLabel}`);
  }
  const entries = parseBlock(tokens, state, sourceLabel);
  if (state.idx !== tokens.length) {
    throw new Error(`Unexpected trailing tokens at ${sourceLabel}:${tokens[state.idx].line}`);
  }
  return { bases, rootKey: rootTok.value, entries };
}

function loadWithBases(relPosixPath, expectedRoot, readText, seen = new Set(), stack = []) {
  const normalized = path.posix.normalize(relPosixPath);
  if (stack.includes(normalized)) {
    throw new Error(`Cyclic #base detected: ${[...stack, normalized].join(" -> ")}`);
  }
  if (seen.has(normalized)) {
    return { entries: [], fileCount: 0 };
  }
  seen.add(normalized);
  const text = readText(normalized);
  const doc = parseKVDocument(text, normalized, expectedRoot);
  const dir = path.posix.dirname(normalized);
  const merged = [];
  let fileCount = 1;

  for (const base of doc.bases) {
    const baseRel = path.posix.normalize(path.posix.join(dir, base.replace(/\\/g, "/")));
    const sub = loadWithBases(baseRel, expectedRoot, readText, seen, [...stack, normalized]);
    merged.push(...sub.entries);
    fileCount += sub.fileCount;
  }
  merged.push(...doc.entries);
  return { entries: merged, fileCount, rootBases: doc.bases };
}

function readAt(ref, relPosixPath) {
  const buf = execFileSync("git", ["show", `${ref}:${relPosixPath}`], {
    cwd: REPO_ROOT,
    maxBuffer: 64 * 1024 * 1024,
  });
  if (buf.includes(0)) throw new Error(`NUL byte in ${ref}:${relPosixPath}`);
  return new TextDecoder("utf-8", { fatal: true }).decode(buf);
}

function readDiskText(relPosixPath) {
  const fullPath = path.join(REPO_ROOT, relPosixPath);
  const buf = fs.readFileSync(fullPath);
  if (buf.includes(0)) throw new Error(`NUL byte in ${relPosixPath}`);
  return new TextDecoder("utf-8", { fatal: true }).decode(buf);
}

function groupByKey(entries) {
  const map = new Map();
  for (const [k, v] of entries) {
    let arr = map.get(k);
    if (!arr) {
      arr = [];
      map.set(k, arr);
    }
    arr.push(v);
  }
  return map;
}

function countDatadriven(entries) {
  let count = 0;
  for (const [, val] of entries) {
    if (Array.isArray(val)) {
      if (val.some(([k, v]) => k === "BaseClass" && v === "ability_datadriven")) {
        count++;
      }
    }
  }
  return count;
}

function compareNode(a, b, keyPath) {
  if (typeof a === "string" && typeof b === "string") {
    if (a !== b) {
      return `Value mismatch at ${keyPath}: HEAD=${JSON.stringify(a)} vs WORK=${JSON.stringify(b)}`;
    }
    return null;
  }
  if (Array.isArray(a) && Array.isArray(b)) {
    if (a.length !== b.length) {
      return `Entry count mismatch at ${keyPath}: HEAD=${a.length} vs WORK=${b.length}`;
    }
    for (let i = 0; i < a.length; i++) {
      if (a[i][0] !== b[i][0]) {
        return `Key order/name mismatch at ${keyPath}[${i}]: HEAD=${JSON.stringify(a[i][0])} vs WORK=${JSON.stringify(b[i][0])}`;
      }
      const err = compareNode(a[i][1], b[i][1], `${keyPath}.${a[i][0]}[${i}]`);
      if (err) return err;
    }
    return null;
  }
  return `Type mismatch at ${keyPath}: HEAD=${typeof a} vs WORK=${typeof b}`;
}

// 只转换旧基线。保留同名技能、事件顺序、大小写、各等级原始字符串；
// banner_remana 的两个旧块必须合为一个。当前文件永远按实际内容比较。
function projectLegacyFields(entries) {
  return entries.map(([name, body]) => {
    if (!Array.isArray(body) || !body.some(([key]) => key === "AbilitySpecial")) return [name, body];
    const values = [], projected = [];
    for (const [key, block] of body) {
      if (key !== "AbilitySpecial") {
        projected.push([key, block]);
        continue;
      }
      if (!values.length) projected.push(["AbilityValues", values]);
      for (const [slot, fields] of block) {
        if (fields.length !== 2 || fields[0][0] !== "var_type" || !["FIELD_INTEGER", "FIELD_FLOAT"].includes(fields[0][1])) {
          throw new Error(`Cannot convert ${name}.AbilitySpecial.${slot}`);
        }
        values.push(fields[1]);
      }
    }
    return [name, projected];
  });
}

function validateValues(entries) {
  let fields = 0, levels = 0;
  for (const [name, body] of entries) {
    if (!Array.isArray(body)) continue;
    if (body.some(([k]) => k === "AbilitySpecial")) throw new Error(`${name}: use AbilityValues`);
    const blocks = body.filter(([k]) => k === "AbilityValues");
    if (blocks.length > 1) throw new Error(`${name}: duplicate AbilityValues`);
    const keys = new Set();
    for (const [key, value] of blocks[0]?.[1] || []) {
      if (keys.has(key.toLowerCase())) throw new Error(`${name}: duplicate value ${key}`);
      keys.add(key.toLowerCase());
      const parts = value.trim().split(/\s+/);
      if (!value.trim() || parts.some(v => !Number.isFinite(Number(v)))) throw new Error(`${name}: invalid ${key}`);
      fields++;
      levels += parts.length;
    }
  }
  return { fields, levels };
}

// In addition to strict split comparisons, validate the active engine interfaces
// even when the requested change intentionally modifies KV data.
const builtins = new Set(["attack_damage", "AbilityCastPoint", "AbilityDamage", "AbilityDuration", "AbilityManaCost"]);
const scriptFunctions = new Map();
// channel_cost.lua uses the cooldown started by the engine to distinguish a
// newly paid cast from another delivery of an already refunded OnSpellStart.
const upgradeStarts = new Set([
  "UpTechLevelStart1", "UpTechLevelStart2", "UpFoodStart", "UpTechStart", "UpFarmerStart",
  "ReRollBuildsStart", "bannaer_remanaStart", "banner_lvlupStart"
]);
function checkScript(file, fn, owner) {
  if (!/^scripts\/vscripts\/[\w/]+\.lua$/.test(file) || !/^\w+$/.test(fn)) {
    throw new Error(owner + ": invalid RunScript");
  }
  if (!scriptFunctions.has(file)) {
    const pathParts = ["game", "dota_addons", "wangzhetest", ...file.split("/")];
    let dir = REPO_ROOT;
    for (const part of pathParts) {
      if (!fs.readdirSync(dir).includes(part)) throw new Error(owner + ": check case and path " + file);
      dir = path.join(dir, part);
    }
    const source = fs.readFileSync(dir, "utf8");
    const names = [...source.matchAll(/^(?:function\s+(\w+)\s*\(|(\w+)\s*=\s*[\w.]+)/gm)];
    scriptFunctions.set(file, new Set(names.map(m => m[1] ?? m[2])));
  }
  if (!scriptFunctions.get(file).has(fn)) throw new Error(owner + ": missing " + fn + " in " + file);
}

// These invisible thinkers have no model attachments. Even after their own effect
// expires, an unbounded modifier_phased would keep the entity alive.
function verifyPointThinker(name, record, values) {
  if (name !== "legion_liejiu" && !name.startsWith("item_armament_")) return;
  const cleanupLimit = 40;
  const modifiers = new Map(record.Modifiers ?? []);
  const seconds = value => Number(value?.startsWith("%") ? values.get(value.slice(1)) : value);
  for (const [action, args] of record.OnSpellStart ?? []) {
    if (action !== "CreateThinker") continue;
    const id = new Map(args).get("ModifierName");
    const thinker = new Map(modifiers.get(id) ?? []);
    const duration = seconds(thinker.get("Duration"));
    if (!Number.isFinite(duration) || duration <= 0 || duration > cleanupLimit) {
      throw new Error(name + ": check thinker lifetime " + id);
    }
    for (const [event, fields] of thinker.get("OnCreated") ?? []) {
      if (!Array.isArray(fields)) continue;
      const spec = new Map(fields);
      if (event === "ApplyModifier" && spec.get("ModifierName") === "modifier_phased" && spec.get("Target") === "TARGET") {
        const phased = seconds(spec.get("Duration"));
        if (!Number.isFinite(phased) || phased < duration || phased > cleanupLimit) {
          throw new Error(name + ": check thinker phasing duration");
        }
      }
      for (const [role, point] of spec.get("ControlPointEntities") ?? []) {
        if (role === "TARGET" && point) throw new Error(name + ": missing thinker attachment " + point);
      }
    }
  }
}

function verifyContracts(target, entries) {
  let calls = 0, references = 0;
  const dd = countDatadriven(entries);
  if (dd !== target.expectDatadriven) throw new Error(target.file + ": unexpected DataDriven count " + dd);
  if (target.rootKey === "DOTAUnits") {
    let unitCount = 0;
    for (const [name, pairs] of entries) {
      if (!Array.isArray(pairs)) continue;
      unitCount++;
      for (const [key, val] of pairs) {
        if (/^Ability\d+$/.test(key) && (val === "AandD" || val === "jn_hwd_shanbi")) {
          throw new Error(`${name}: ${key} must not prebind ${val}`);
        }
      }
    }
    console.log(`PASS unit KV contracts: ${unitCount} units, 0 prebound AandD/jn_hwd_shanbi`);
  }
  for (const [name, pairs] of entries) {
    if (!Array.isArray(pairs)) continue;
    const record = Object.fromEntries(pairs);
    const values = new Map(record.AbilityValues ?? []);
    verifyPointThinker(name, record, values);
    if (record.BaseClass === "ability_lua") {
      if (!record.ScriptFile) throw new Error(name + ": ability_lua missing ScriptFile");
      const luaRel = "scripts/vscripts/" + record.ScriptFile + (record.ScriptFile.endsWith(".lua") ? "" : ".lua");
      if (!/^scripts\/vscripts\/[\w/]+\.lua$/.test(luaRel)) {
        throw new Error(name + ": invalid ability_lua ScriptFile " + record.ScriptFile);
      }
      let dir = REPO_ROOT;
      for (const part of ["game", "dota_addons", "wangzhetest", ...luaRel.split("/")]) {
        if (!fs.readdirSync(dir).includes(part)) throw new Error(name + ": check case and path " + luaRel);
        dir = path.join(dir, part);
      }
    }
    if (record.BaseClass === "item_datadriven" && record.AbilityBehavior === "DOTA_ABILITY_BEHAVIOR_PASSIVE") {
      for (const [modifier, body] of record.Modifiers ?? []) {
        const root = Object.fromEntries(body);
        if (root.Aura && root.Passive !== "1") {
          throw new Error(name + ": " + modifier + " must follow the equipped item when upgraded or sold");
        }
      }
    }
    for (const key of ["AbilityGoldCost", "AbilityManaCost"]) {
      if (pairs.filter(([k]) => k === key).length > 1) throw new Error(name + ": duplicate " + key);
    }
    for (const key of ["GoldCost", "money"]) {
      if (values.has(key) && record.AbilityGoldCost && values.get(key) !== record.AbilityGoldCost) {
        throw new Error(name + ": displayed " + key + " disagrees with AbilityGoldCost");
      }
    }
    function visit(fields) {
      // Source 2 dispatches each repeated action using the last sibling's data.
      // Identical actions (e.g. X5's five stacks) and scalar control points are intentional.
      const actions = new Map();
      for (const [key, value] of fields) {
        if (Array.isArray(value)) {
          if (actions.has(key) && JSON.stringify(actions.get(key)) !== JSON.stringify(value)) {
            throw new Error(name + ": conflicting " + key + " actions need separate scopes");
          }
          actions.set(key, value);
        }
        if (key === "RunScript") {
          const call = Object.fromEntries(value);
          checkScript(call.ScriptFile, call.Function, name);
          if (upgradeStarts.has(call.Function) && record.AbilityGoldCost?.split(/\s+/).some(v => Number(v) > 0)) {
            if (!record.AbilityCooldown?.trim().split(/\s+/).every(v => Number(v) > 0)) {
              throw new Error(name + ": paid upgrade requires a positive cooldown at every level");
            }
          }
          calls++;
        }
        if (Array.isArray(value)) visit(value);
        else if (target.rootKey === "DOTAAbilities") {
          for (const [, token] of value.matchAll(/%(\w+)/g)) {
            if (!values.has(token) && !builtins.has(token)) throw new Error(name + ": undefined %" + token);
            references++;
          }
        }
      }
    }
    visit(pairs);
  }
  console.log("PASS KV contracts " + target.file + ": " + dd + " DataDriven, " + calls + " callbacks, " + references + " references");
}

let allOk = true;
if (!contractsOnly) console.log("KV comparison:", baseline, "->", targetRef || "worktree");
for (const target of TARGETS) {
  const relPath = `${NPC_REL}/${target.file}`;
  const read = targetRef ? p => readAt(targetRef, p) : readDiskText;
  const work = loadWithBases(relPath, target.rootKey, read);

  const values = validateValues(work.entries);
  if (!targetRef) verifyContracts(target, work.entries);
  if (contractsOnly) continue;
  const head = loadWithBases(relPath, target.rootKey, p => readAt(baseline, p));
  const headMap = groupByKey(projectLegacyFields(head.entries));
  const workMap = groupByKey(work.entries);

  const missing = [...headMap.keys()].filter((k) => !workMap.has(k));
  const extra = [...workMap.keys()].filter((k) => !headMap.has(k));
  const diffs = [];

  for (const [k, headVals] of headMap) {
    if (!workMap.has(k)) continue;
    const workVals = workMap.get(k);
    if (headVals.length !== workVals.length) {
      diffs.push(`Occurrence count mismatch for ${k}: HEAD=${headVals.length} vs WORK=${workVals.length}`);
      continue;
    }
    for (let i = 0; i < headVals.length; i++) {
      const err = compareNode(headVals[i], workVals[i], `${k}#${i}`);
      if (err) diffs.push(err);
    }
  }

  const headDD = countDatadriven(head.entries);
  const workDD = countDatadriven(work.entries);
  const ddOk = headDD === workDD && workDD === target.expectDatadriven;
  const ok = missing.length === 0 && extra.length === 0 && diffs.length === 0 && ddOk;

  if (!ok) allOk = false;

  console.log(
    `${ok ? "PASS" : "FAIL"} ${target.file}: root=${target.rootKey}, ` +
      `files=${head.fileCount}->${work.fileCount}, ` +
      `entries=${head.entries.length}/${work.entries.length}, ` +
      `unique=${headMap.size}/${workMap.size}, ` +
      `datadriven=${headDD}/${workDD}, fields=${values.fields}, levels=${values.levels}`
  );
  if (missing.length) console.log(`  missing (${missing.length}): ${missing.slice(0, 20).join(", ")}`);
  if (extra.length) console.log(`  extra (${extra.length}): ${extra.slice(0, 20).join(", ")}`);
  if (diffs.length) {
    for (const d of diffs.slice(0, 20)) console.log(`  diff: ${d}`);
  }
  if (!ddOk) console.log(`  datadriven mismatch: expected ${target.expectDatadriven}, HEAD=${headDD}, WORK=${workDD}`);
}

if (!allOk) process.exit(1);
if (!contractsOnly) console.log("PASS KV comparison including event order, repeated keys and every AbilityValues level");
