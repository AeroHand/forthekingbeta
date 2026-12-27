"""Check wangzhetest Panorama source using Python 3 and Node.js. No game installation required."""

import argparse
import re
import shutil
import struct
import subprocess
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PAN = ROOT / "content/dota_addons/wangzhetest/panorama"
GAME = ROOT / "game/dota_addons/wangzhetest"
LANGUAGES = ("english", "schinese", "russian", "japanese")


def roster_prices(write):
    """Mirror DataDriven prices for display. Preserve the script's existing line endings."""
    file = PAN / "scripts/custom_game/action_bar.js"
    source = file.read_bytes().decode("utf-8")
    kv = (GAME / "scripts/npc/kv/abilities/build_abilities.kv").read_text("utf-8-sig")
    kv = re.sub(r"//[^\n]*", "", kv)
    groups = {letter: {} for letter in "QWEDFGRX"}
    for name, header in re.findall(r'^\s*"([QWEDFGRX]\d+_00)"\s*\{([^{}]*)', kv, re.M):
        cost = re.findall(r'"AbilityGoldCost"\s*"(\d+)"', header)
        group = groups[name[0]]
        if len(cost) != 1 or name in group:
            raise ValueError(f"Invalid or duplicate build price for {name}")
        group[name] = int(cost[0])
    block = re.search(r"\tvar openingPrices = \{\r?\n([^{}]*?)\r?\n\t\};", source)
    if not block or not all(groups.values()):
        raise ValueError("Missing openingPrices table or incomplete build_abilities.kv")
    newline = "\r\n" if "\r\n" in source else "\n"
    rows = ["\t\t" + ", ".join(f"{k}: {v}" for k, v in sorted(g.items())) for g in groups.values()]
    expected = ("," + newline).join(rows)
    if block[1] != expected:
        if not write:
            raise ValueError("Stale openingPrices in action_bar.js. Run with --write-prices to regenerate.")
        file.write_bytes((source[:block.start(1)] + expected + source[block.end(1):]).encode("utf-8"))
    return {name for group in groups.values() for name in group}


def dynamic_assets(prices, tokens):
    """Resolve the computed paths used by action_bar_ability and crystal_shop_card."""
    types = (GAME / "scripts/vscripts/config/tech_tree.lua").read_text("utf-8-sig")
    source = re.sub(r"--[^\n]*", "", types)
    groups = re.findall(r'^\s*AllTypes\["([QWEDFGRX])"\]\s*=\s*\{([^}]+)\}', source, re.M)
    if {kind for kind, _ in groups} != set("QWEDFGRX"):
        raise ValueError("Incomplete opening roster in config/tech_tree.lua")
    spells = {name for _, row in groups for name in re.findall(r'"(\w+)"', row)}
    if not spells or not spells <= prices:
        raise ValueError(f"Missing roster prices: {sorted(spells - prices)}")
    assets = {Path(f"images/spellicons/{spell.lower()}.png") for spell in spells}
    catalog = (GAME / "scripts/npc/kv/config/crystal_shop.kv").read_text("utf-8-sig")
    items = re.findall(r'^\s*"((?:general|item_hire)_\d+)"\s*\{', re.sub(r"//[^\n]*", "", catalog), re.M)
    if not items or len(set(items)) != len(items):
        raise ValueError("Missing or duplicated crystal shop entries")
    for item in items:
        tokens.update((item, item + "_Description"))
        directory = "generals" if item.startswith("general_") else "custom_game/hireshop"
        assets.add(Path("images") / directory / (item + ".png"))
    return assets


def compiled_path(relative):
    path = Path(relative.as_posix().lower())
    if path.parts[0] == "images":
        return path.with_name(path.stem + "_" + path.suffix[1:] + ".vtex_c")
    return path.with_suffix(".v" + path.suffix[1:] + "_c")


def read_data(blob):
    """Source 2 offsets are relative to the offset field. Texture payloads can follow the resource."""
    size, version, _, table, count = struct.unpack_from("<IHHII", blob)
    start = 8 + table
    if version != 12 or start < 16 or start + count * 12 > size or size > len(blob):
        raise ValueError("unexpected Source 2 header or truncated block table")
    for entry in range(start, start + count * 12, 12):
        tag, offset, length = struct.unpack_from("<4sII", blob, entry)
        if tag == b"DATA":
            begin = entry + 4 + offset
            if length and begin >= start + count * 12 and begin + length <= size:
                return blob[begin:begin + length]
    raise ValueError("missing or damaged DATA block")


def check_compiled(directory, assets, errors):
    for relative in sorted(assets):
        target = directory / compiled_path(relative)
        try:
            data = read_data(target.read_bytes())
            if relative.suffix == ".js":
                source = (PAN / relative).read_bytes()
                if data.replace(b"\r\n", b"\n") != source.replace(b"\r\n", b"\n"):
                    errors.append(f"{target}: compiled JS differs from source")
        except (OSError, struct.error, ValueError) as exc:
            errors.append(f"{target}: {exc}")


def translations(tokens, errors):
    placeholders = {}
    for language in LANGUAGES:
        values = {}
        for directory in ("resource", "panorama/localization"):
            raw = (GAME / directory / f"addon_{language}.txt").read_bytes()
            text = raw.decode("utf-16" if raw[:2] in (b"\xff\xfe", b"\xfe\xff") else "utf-8-sig")
            values.update(re.findall(r'^[ \t]*"(\w+)"[ \t]*"((?:[^"\\\n]|\\.)*)"', text, re.M))
        for key in sorted(tokens):
            value = values.get(key, "").strip()
            fields = sorted(re.findall(r"\{[a-z]:\w+\}", value))
            if not value:
                errors.append(f"{language}: missing or empty #{key}")
            elif placeholders.setdefault(key, fields) != fields:
                errors.append(f"{language}: inconsistent placeholders for #{key}")


def check_layout(path, tokens, errors):
    root = ET.parse(path).getroot()
    panels = [x for x in root if x.tag not in ("styles", "scripts", "snippets")]
    if root.tag != "root" or len(panels) != 1:
        errors.append(f"{path.name}: expected one panel in <root>")
    for node in root.iter():
        if node.tag == "snippet" and (len(node) != 1 or (node.text or "").strip() or (node[0].tail or "").strip()):
            errors.append(f"{path.name}: snippet {node.get('name')} must have exactly one root")
        if node.tag == "script" or (node.tag == "scripts" and "".join(node.itertext()).strip()):
            errors.append(f"{path.name}: inline script, use <scripts><include ... /></scripts>")
        for attr, value in node.attrib.items():
            if attr in ("text", "tooltip") or attr.startswith("on"):
                tokens.update(re.findall(r"#([A-Za-z_]\w*)", value))
    return "\n".join(value for node in root.iter() for value in node.attrib.values())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--write-prices", action="store_true", help="refresh only openingPrices before checking")
    parser.add_argument("--compiled", type=Path, nargs="?", const=GAME / "panorama", metavar="PANORAMA",
                        help="check linked Source 2 files in game/.../panorama or the given directory")
    args = parser.parse_args()
    node = shutil.which("node")
    if not node:
        raise SystemExit("Node.js is required for node --check")
    errors, refs, counts = [], set(), {}
    tokens = {f"tip_{i}" for i in range(1, 13)} | {f"way{i}" for i in range(5)}
    tokens.update(f"ranking_level_appellation_{i}" for i in range(1, 11))
    tokens.update(("DOTA_Tooltip_modifier_boss_levelup_aura_buff",
                   "DOTA_Tooltip_modifier_boss_levelup_aura_buff_Description"))
    prices = roster_prices(args.write_prices)
    assets = dynamic_assets(prices, tokens)
    # These roots are loaded by the engine, Lua or a computed JS path.
    for name in ("custom_ui_manifest", "custom_loading_screen", "end_screen", "general_card", "mercenary_card"):
        if not (PAN / "layout/custom_game" / f"{name}.xml").is_file():
            errors.append(f"Missing layout {name}.xml")
    for folder, ext in (("layout", "xml"), ("scripts", "js"), ("styles", "css")):
        files = sorted((PAN / folder / "custom_game").rglob(f"*.{ext}"))
        counts[ext] = len(files)
        for path in files:
            if ext == "xml":
                assets.add(path.relative_to(PAN))
                try:
                    text = check_layout(path, tokens, errors)
                except ET.ParseError as exc:
                    errors.append(f"{path.name}: {exc}")
                    continue
            else:
                text = re.sub(r"/\*.*?\*/|^[ \t]*//[^\n]*", "", path.read_text("utf-8-sig"), flags=re.S | re.M)
            if ext == "js":
                if subprocess.run([node, "--check", str(path)]).returncode:
                    errors.append(f"{path.name}: node --check failed")
                # Skip panel selectors, color literals and concatenated token prefixes.
                strings = re.sub(r"\$\s*\(\s*", "$(", text)
                for key in re.findall(r"""(?<!\$\()["']#([A-Za-z_]\w*)["'](?!\s*\+)""", strings):
                    if not key.endswith("_") and not re.fullmatch(r"(?:[a-fA-F0-9]{3,4}){1,2}", key):
                        tokens.add(key)
            if ext == "css" and re.search(r",\s*[{;)}]", text):
                errors.append(f"{path.name}: trailing comma in CSS")
            for match in re.finditer(r"""file://[^'"\x60\s)]+""", text):
                uri = match[0]
                if ext == "js" and (re.search(r"\$\{", uri) or re.match(r"""['"]\s*\+""", text[match.end():])):
                    continue
                relative = uri.replace("file://{resources}/", "").replace("file://{images}/", "images/")
                refs.add(uri)
                assets.add(Path(relative))
                if not (PAN / relative).is_file():
                    errors.append(f"{path.name}: missing {uri}")

    translations(tokens, errors)
    if args.compiled:
        check_compiled(args.compiled, assets, errors)
    if errors:
        raise SystemExit("\n".join(errors))
    print(f"PASS Panorama: {counts['xml']} XML, {counts['js']} JS, {counts['css']} CSS, "
          f"{len(refs)} local files, {len(tokens)} tokens x {len(LANGUAGES)} languages, {len(prices)} KV prices")
    if args.compiled:
        print(f"PASS {len(assets)} linked Source 2 files including dynamic portraits and roster icons")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError) as error:
        sys.exit(str(error))
