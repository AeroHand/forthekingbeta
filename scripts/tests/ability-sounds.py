"""Keep the restored combat cues attached to the original casts and stock samples."""
import re
import runpy
from collections import Counter
from pathlib import Path

resources = runpy.run_path(str(Path(__file__).resolve().parents[1] / "verify-dota-resources.py"))
SCRIPTS = resources["ADDON"] / "scripts"
BANK = "soundevents/wangzhe_abilities.vsndevts"

# One original sample per cue. All nine calls follow TARGET.
CUES = {
    "DrunkenHaze.Cast": ("brewmaster/drunken_haze_cast", ["legion_liejiu"]),
    "DrunkenHaze.Target": ("brewmaster/drunken_haze_target", ["legion_liejiu"]),
    "FrostArmor": ("lich/frost_armor", ["jn_F2_00", "jn_F2_10a"]),
    "Weave": ("dazzle/weave", ["jn_F8_00", "jn_F8_10a"]),
    "Rabid": ("lone_druid/rabid_cast", ["jn_G4_11"]),
    "InnerVitality": ("huskar/inner_vitality", ["jn_W2_10b", "jn_W2_20b"]),
}


def sound_entries(source):
    text = resources["strip_comments"](source, resources["KV"])
    return re.findall(r"(?m)^\s*WangZhe\.([\w.]+)\s*=\s*\{([^{}]+)\}", text)


def registered(source):
    text = resources["strip_comments"](source, resources["LUA"])
    tables = re.findall(r"(?m)^\s*ManualPrecache\.soundfiles\s*=\s*\{([^{}]*)\}", text)
    return len(tables) == 1 and re.findall(r'''["']([^"']+)["']''', tables[0]).count(BANK) == 1


assert not sound_entries('/*\nWangZhe.Weave = { vsnd_files = "unused.vsnd" }\n*/')
assert not registered('ManualPrecache.soundfiles = {\n--[[\n"' + BANK + '",\n]]\n}')
assert not registered('ManualPrecache.models = {"' + BANK + '"}\nManualPrecache.soundfiles = {}')
assert registered((SCRIPTS / "vscripts/precache.lua").read_text("utf-8-sig")), "Missing sound bank preload"
entries = sound_entries((resources["EVENTS"].parent / BANK).read_text("utf-8-sig"))
assert Counter(name for name, _ in entries) == Counter(CUES.keys()), "Missing or repeated event"
for name, body in entries:
    sample = CUES[name][0]
    assert re.findall(r'vsnd_files\s*=\s*"([^"]+)"', body) == [f"sounds/weapons/hero/{sample}.vsnd"], name
    # Tools cannot derive duration when the input sample is only available in a VPK.
    length = re.search(r'vsnd_duration\s*=\s*([\d.]+)', body)
    assert length and float(length[1]) > 0, name

calls = Counter()
for path, text in resources["sources"]():
    if path.parent != SCRIPTS / "npc/kv/abilities":
        continue
    for match in re.finditer(r'(?ms)^"(\w+)"\s*\{(.*?)(?=^"\w+"|\Z)', text):
        for action in re.findall(r'"FireSound"\s*\{([^{}]+)\}', match[2]):
            cue = re.search(r'"EffectName"\s*"WangZhe\.([\w.]+)"', action)
            if cue:
                assert re.search(r'"Target"\s*"TARGET"', action), match[1]
                calls[match[1], cue[1]] += 1
expected = Counter((ability, name) for name, (_, abilities) in CUES.items() for ability in abilities)
assert calls == expected, calls
print(f"PASS ability sounds: {len(entries)} stock samples, {sum(calls.values())} targeted cues")
