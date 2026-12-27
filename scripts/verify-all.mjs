// Repository checks only. Never compile, launch Tools or write to Steam.
import { spawnSync } from "node:child_process";
import { readdirSync } from "node:fs";
import { extname, join } from "node:path";
import { fileURLToPath } from "node:url";

const cwd = fileURLToPath(new URL("../", import.meta.url));
const extra = process.argv.slice(2);
if (extra.length && (extra[0] !== "--compiled" || extra.length > 2 || extra[1]?.startsWith("-"))) {
  console.error("Usage: node scripts/verify-all.mjs [--compiled [PANORAMA_DIRECTORY]]");
  process.exit(2);
}

function check(command, ...args) {
  const result = spawnSync(command, args, {
    cwd, stdio: "inherit", windowsHide: true, env: { ...process.env, PYTHONUTF8: "1" }
  });
  if (result.status !== 0) {
    console.error("FAIL", command, ...args, result.error?.message || result.signal || "");
    process.exit(result.status || 1);
  }
}

function* sources(dir) {
  for (const entry of readdirSync(join(cwd, dir), { withFileTypes: true })) {
    const file = join(dir, entry.name);
    if (entry.isDirectory()) yield* sources(file);
    else if (entry.isFile()) yield file;
  }
}

const node = process.execPath;
const python = process.platform === "win32" ? "python" : "python3";
const lua = [...sources("game/dota_addons/wangzhetest/scripts/vscripts")].filter(f => extname(f) === ".lua");
for (const file of lua) check("luac", "-p", file);
console.log("PASS Lua syntax:", lua.length, "files");
check(node, "scripts/verify-doc-budgets.mjs");
check(node, "scripts/verify-kv-split.mjs");
check(node, "scripts/precache.js", "--check");
check("lua", "scripts/verify-gameplay.lua");
for (const test of [...sources("scripts/tests")].sort()) {
  if (test.endsWith(".lua")) check("lua", test);
  if (test.endsWith(".cjs")) check(node, test);
  if (test.endsWith(".py")) check(python, "-B", test);
}
check(python, "-B", "scripts/verify-dota-resources.py", "--self-test");
check(python, "-B", "scripts/verify-panorama.py", ...extra);
