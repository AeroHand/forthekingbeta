"""Check addon resources, ItemDef attachments, icons and popup particles against Dota 2.

Reads only VPK indexes and the official items_game.txt in memory. Does not resolve
arbitrary dynamic paths, sound event names or dependencies inside compiled resources.
"""

import argparse
import re
import struct
import sys
from collections import Counter, defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ADDON = ROOT / "game/dota_addons/wangzhetest"
EVENTS = ROOT / "content/dota_addons/wangzhetest/soundevents"
ITEMS = "scripts/items/items_game.txt"
MANIFESTS = ("precache.lua", "precache_auto_generate.lua")
ENTRY = struct.Struct("<IHHIIH")


def index_vpk(path, available):
    """Read VPK v1/v2's extension / directory / filename tree, skipping payloads."""
    with path.open("rb") as stream:
        magic, version, size = struct.unpack("<III", stream.read(12))
        if magic != 0x55AA1234 or version not in (1, 2):
            raise ValueError(f"Invalid or unsupported VPK header in {path}")
        if version == 2:
            stream.seek(16, 1)
        inline_start = stream.tell() + size
        tree = stream.read(size)
        if len(tree) != size:
            raise ValueError(f"Truncated VPK directory in {path}")

    pos = 0

    def strings():
        nonlocal pos
        while True:
            end = tree.index(b"\0", pos)
            token = tree[pos:end]
            pos = end + 1
            if not token:
                return
            yield token.decode("utf-8", errors="replace").lower()

    items = None
    for ext in strings():
        for folder in strings():
            prefix = "" if folder == " " else folder + "/"
            for stem in strings():
                name = prefix + stem + "." + ext
                _, preload, volume, offset, length, end = ENTRY.unpack_from(tree, pos)
                pos += ENTRY.size
                if end != 0xFFFF:
                    raise ValueError(f"Invalid VPK entry in {path}: {name}")
                if ext.endswith("_c"):
                    available.add(name)
                elif name == ITEMS:
                    data = path
                    if volume == 0x7FFF:
                        offset += inline_start
                    else:
                        data = path.with_name(f"pak01_{volume:03d}.vpk")
                    with data.open("rb") as stream:
                        stream.seek(offset)
                        items = tree[pos:pos + preload] + stream.read(length)
                    if len(items) != preload + length:
                        raise ValueError(f"Truncated {ITEMS} in {data}")
                pos += preload
    if pos != size:
        raise ValueError(f"Truncated or malformed directory in {path}")
    return items


# Only direct fields of an item define its base model. Ignore nested style overrides.
TOKEN = re.compile(rb'//[^\n]*|}|"([^"\n]+)"\s*(?:(\{)|"([^"\\]*(?:\\.[^"\\]*)*)")')


def read_items(text, ids):
    start = re.search(rb'(?m)^\s*"items"\s*\{', text)
    if not start:
        raise ValueError(f"Missing items section in {ITEMS}")
    wanted = {item.encode() for item in ids}
    found = {}
    depth = 0
    active = None
    effect = {}
    for token in TOKEN.finditer(text, start.end()):
        key, opening, value = token.groups()
        if key is None:
            if token[0] == b"}":
                if depth == 0:
                    return found
                depth -= 1
                # Read both fields before closing visuals/asset_modifierN, in either order.
                if active and depth == 2 and effect.get(b"type") == b"particle_create":
                    name = effect.get(b"modifier", b"")
                    if name.endswith(b".vpcf"):
                        active["particles"].append(name.decode())
        elif opening:
            if depth == 0:
                active = None
                if key in wanted:
                    active = found[key.decode()] = {"particles": []}
            elif active and depth == 2:
                effect.clear()
            depth += 1
        elif active and depth == 1 and key in (b"item_slot", b"model_player"):
            active[key.decode()] = value.decode()
        elif active and depth == 3 and key in (b"type", b"modifier"):
            effect[key] = value
    raise ValueError(f"Unclosed items section in {ITEMS}")


# Preserve quoted text (including URLs) and line numbers while removing comments.
DOUBLE = r'"(?:\\.|[^"\\\n])*"'
LUA = re.compile(DOUBLE + r"|'(?:\\.|[^'\\\n])*'|(?P<comment>--(?:\[(?P<eq>=*)\[.*?\](?P=eq)\]|[^\n]*))", re.S)
KV = re.compile(DOUBLE + r"|(?P<comment>//[^\n]*|/\*.*?\*/)", re.S)
RESOURCE = re.compile(
    r"""["'](?:s2r://)?([\w./\\ -]+\.(?:v?mdl|vpcf|vsndevts|vsnd|vmat|vtex|vsnap|vcd)(?:_c)?)["']""", re.I
)


def strip_comments(text, pattern):
    return pattern.sub(lambda m: "\n" * m[0].count("\n") if m["comment"] else m[0], text)


def uncomment(path, pattern):
    # A legacy Lua library has non-UTF-8 comments.
    return strip_comments(path.read_text("utf-8-sig", errors="replace"), pattern)


def sources():
    """Follow KV includes and literal LoadKeyValues calls, then check the addon's sound events."""
    scripts = ADDON / "scripts"
    pending = sorted((scripts / "vscripts").rglob("*.lua")) + sorted((scripts / "npc").glob("*.txt"))
    seen = set()
    while pending:
        path = pending.pop().resolve()
        if scripts not in path.parents:
            raise ValueError(f"KV include outside addon scripts: {path}")
        if path in seen:
            continue
        seen.add(path)
        lua = path.suffix == ".lua"
        text = uncomment(path, LUA if lua else KV)
        if lua:
            calls = re.findall(r"""LoadKeyValues\s*\(\s*["'](scripts/npc/[^"']+)["']""", text)
            pending.extend(ADDON / p for p in calls)
        else:
            pending.extend(path.parent / p for p in re.findall(r'(?m)^\s*#(?:base|include)\s+"([^"]+)"', text))
        yield path, text
    for path in sorted(EVENTS.rglob("*.vsndevts")):
        yield path, uncomment(path, KV)


def compiled(path):
    name = path.lower().replace("\\", "/").replace("//", "/")
    if name.endswith(".mdl"):
        name = name[:-4] + ".vmdl"
    return name if name.endswith("_c") else name + "_c"


def location(path, text, match):
    line = text.count("\n", 0, match.start()) + 1
    name = path.relative_to(ROOT) if path.is_absolute() else path
    return f"{name.as_posix()}:{line}"


def references(files):
    direct, attachments = defaultdict(list), defaultdict(list)
    groups = defaultdict(set)
    for path, text in files:
        group = path.name if path.name in MANIFESTS else "KV/Lua"
        if path.suffix == ".vsndevts":
            group = "soundevents"
        for pattern, records in ((RESOURCE, direct), (r'(?i)"ItemDef"\s*"([^"]*)"', attachments)):
            for match in re.finditer(pattern, text):
                key = match[1]
                if records is direct:
                    key = compiled(key)
                    groups[group].add(key)
                records[key].append(location(path, text, match))
    if not attachments or not all(groups[k] for k in (*MANIFESTS, "KV/Lua")):
        raise ValueError("Incomplete source scan: expected both precache lists, KV/Lua resources and ItemDefs")
    return direct, attachments, groups


def visual_references(files):
    """Resolve the addon's two implicit image roots and popupNumbers.lua's particle template."""
    icons, popups = defaultdict(list), defaultdict(list)
    template = None
    for path, text in files:
        if path.suffix == ".lua":
            if path.name == "popupNumbers.lua":
                fmt = re.search(r'''string\.format\(\s*["'](particles/[^"']+%s\.vpcf)["']\s*,\s*pfx\s*\)''', text)
                if not fmt:
                    raise ValueError(f"Check PopupNumbers particle template in {path}")
                template = fmt[1]
            for match in re.finditer(r'''\bPopupNumbers\(\s*[^,\n]+,\s*["']([^"']+)["']''', text):
                popups[match[1]].append(location(path, text, match))
            continue
        item = path.parent.name == "items" or path.name == "npc_items_custom.txt"
        for match in re.finditer(r'(?i)"AbilityTextureName"\s*"([^"]+)"', text):
            name = match[1].lower()
            key = "items/" + name.removeprefix("item_") if item else "spellicons/" + name
            icons[key].append(location(path, text, match))
    if not template or not popups or not icons:
        raise ValueError("Incomplete scan of PopupNumbers calls and AbilityTextureName fields")
    return icons, {compiled(template.replace("%s", name)): sites for name, sites in popups.items()}


def check_visuals(icons, popups, available, legacy_pngs):
    errors, legacy = [], 0
    for key, sites in sorted(icons.items()):
        if f"panorama/images/{key}_png.vtex_c" in available:
            continue
        if f"{key}.png" in legacy_pngs:
            legacy += 1
        else:
            errors.append(f"Missing ability texture {key} at {', '.join(sites)}")
    for name in sorted(popups.keys() - available):
        errors.append(f"Missing popup particle {name} at {', '.join(popups[name])}")
    return errors, legacy


def check_resources(direct, attachments, available, items):
    errors = []

    def missing(what, sites):
        errors.append(f"{what} at {', '.join(sites)}")

    for name in sorted(direct.keys() - available):
        missing(f"Missing direct resource {name}", direct[name])

    records = read_items(items, attachments)
    models, effects = set(), set()
    modeled = 0
    for item, sites in sorted(attachments.items()):
        record = records.get(item)
        if not record:
            missing(f"Unknown ItemDef {item} in {ITEMS}", sites)
            continue
        # Wearables can declare particle_create alongside their base model.
        assets = {compiled(p) for p in record["particles"]}
        effects.update(assets)
        model = compiled(record.get("model_player", ""))
        if model.endswith(".vmdl_c"):
            assets.add(model)
            modeled += 1
            models.add(model)
        elif record.get("item_slot") != "ambient_effects" or not assets:
            # Ambient cosmetics can use particles in place of a wearable model.
            if "model_player" in record:
                missing(f"Invalid ItemDef {item} model_player {record['model_player']!r} in {ITEMS}", sites)
            else:
                missing(f"ItemDef {item} has no model_player or ambient effect in {ITEMS}", sites)
        for asset in sorted(assets - available):
            missing(f"Missing ItemDef {item} attachment {asset}", sites)
    return errors, modeled, models, effects


def self_test():
    items = b'''"items" {
        "111" {
            "model_player" "models/test.vmdl"
            "visuals" {
                "asset_modifier" { "type" "particle_create" "modifier" "particles/absent.vpcf" }
                "asset_modifier1" { "modifier" "particles/absent.vpcf" "type" "particle_create" }
            }
        }
        "112" {
            "item_slot" "ambient_effects"
            "visuals" {
                "asset_modifier" { "modifier" "particles/glow.vpcf" "type" "particle_create" }
            }
        }
    }'''
    attachments = {"111": ["fixture:1"], "112": ["fixture:2"]}
    available = {"models/test.vmdl_c", "particles/glow.vpcf_c"}
    errors, *_ = check_resources({}, attachments, available, items)
    if errors != ["Missing ItemDef 111 attachment particles/absent.vpcf_c at fixture:1"]:
        raise ValueError(f"Expected a missing particle on a valid model, got {errors}")
    available.add("particles/absent.vpcf_c")
    errors, modeled, models, effects = check_resources({}, attachments, available, items)
    if errors or modeled != 1 or models | effects != available:
        raise ValueError(f"Unexpected ItemDef result: {errors}, {modeled}, {models}, {effects}")

    icons, popups = visual_references([
        (Path("items/shop.kv"), '"AbilityTextureName" "custom/FOO"'),
        (Path("abilities/unit.kv"), '"AbilityTextureName" "custom/FOO"\n"AbilityTextureName" "heal"'),
        (Path("popupNumbers.lua"), 'PopupNumbers(target, "heal", color)\n'
         'string.format("particles/msg_fx/msg_%s.vpcf", pfx)'),
    ])
    available = {"panorama/images/spellicons/heal_png.vtex_c"}
    pngs = {"items/custom/foo.png"}
    errors, legacy = check_visuals(icons, popups, available, pngs)
    if legacy != 1 or errors != [
        "Missing ability texture spellicons/custom/foo at abilities/unit.kv:1",
        "Missing popup particle particles/msg_fx/msg_heal.vpcf_c at popupNumbers.lua:1",
    ]:
        raise ValueError(f"Unexpected icon or popup diagnostics: {errors}, {legacy}")
    pngs.add("spellicons/custom/foo.png")
    available.add("particles/msg_fx/msg_heal.vpcf_c")
    if check_visuals(icons, popups, available, pngs) != ([], 2):
        raise ValueError("Expected both legacy icons and a compiled popup")


def verify(dota):
    files = list(sources())
    direct, attachments, groups = references(files)
    icons, popups = visual_references(files)
    available = {p.relative_to(ADDON).as_posix().lower() for p in ADDON.rglob("*_c") if p.is_file()}
    items = None
    for game in ("core", "dota"):
        items = index_vpk(dota / "game" / game / "pak01_dir.vpk", available) or items
    if not items:
        raise ValueError(f"No {ITEMS} in the VPK directories")

    errors, modeled, models, effects = check_resources(direct, attachments, available, items)
    legacy_root = ADDON / "resource/flash3/images"
    pngs = {p.relative_to(legacy_root).as_posix().lower() for p in legacy_root.rglob("*.png") if p.is_file()}
    visual_errors, legacy = check_visuals(icons, popups, available, pngs)
    errors.extend(visual_errors)
    kinds = Counter(p.rsplit(".", 1)[1] for p in direct)
    print("Direct paths (overlapping):", ", ".join(f"{g} {len(groups[g])}" for g in (*MANIFESTS, "KV/Lua", "soundevents")))
    print(f"Unique direct paths: {len(direct)}", ", ".join(f"{k} {v}" for k, v in sorted(kinds.items())))
    print(f"ItemDef references: {sum(map(len, attachments.values()))}, unique IDs {len(attachments)}, "
          f"modeled IDs {modeled}, unique models {len(models)}, unique particle_create paths {len(effects)}")
    print(f"Unique assets (direct and ItemDef): {len(direct.keys() | models | effects)}")
    print(f"Ability textures: {len(icons)} unique, {legacy} legacy PNGs. Popup particles: {len(popups)}")
    print("Scope excludes other computed paths, sound event names and compiled transitive dependencies.")
    for error in errors:
        print(f"FAIL {error}", file=sys.stderr)
    return len(errors)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("dota", type=Path, nargs="?", help="path to the dota 2 beta installation")
    mode.add_argument("--self-test", action="store_true", help="check the verifier without a Dota installation")
    args = parser.parse_args()
    try:
        if args.self_test:
            self_test()
        elif verify(args.dota):
            sys.exit(1)
    except (OSError, ValueError, struct.error) as exc:
        sys.exit(f"FAIL {exc}")
    print("PASS Dota resource self-test" if args.self_test else "PASS Dota resource references")
