"""Keep the restored combat cues attached to the original casts and stock samples."""
import re
from collections import Counter
from pathlib import Path

ADDON = Path("dota_addons/wangzhetest")
SCRIPTS = "game" / ADDON / "scripts"
BANK = "soundevents/wangzhe_abilities.vsndevts"

# Ability, cue, and the sound in Dota's installation. All nine calls follow TARGET.
CASES = [
    ("legion_liejiu", "DrunkenHaze.Cast", "brewmaster/drunken_haze_cast"),
    ("legion_liejiu", "DrunkenHaze.Target", "brewmaster/drunken_haze_target"),
    ("jn_F2_00", "FrostArmor", "lich/frost_armor"),
    ("jn_F2_10a", "FrostArmor", "lich/frost_armor"),
    ("jn_F8_00", "Weave", "dazzle/weave"),
    ("jn_F8_10a", "Weave", "dazzle/weave"),
    ("jn_G4_11", "Rabid", "lone_druid/rabid_cast"),
    ("jn_W2_10b", "InnerVitality", "huskar/inner_vitality"),
    ("jn_W2_20b", "InnerVitality", "huskar/inner_vitality"),
]

source = ("content" / ADDON / BANK).read_text("utf-8-sig")
entries = re.findall(r"(?m)^\s*WangZhe\.([\w.]+)\s*=\s*\{([^{}]+)\}", source)
samples = {name: f"sounds/weapons/hero/{sample}.vsnd" for _, name, sample in CASES}
assert Counter(name for name, _ in entries) == Counter(samples.keys()), "Missing or repeated event"
for name, body in entries:
    assert re.findall(r'vsnd_files\s*=\s*"([^"]+)"', body) == [samples[name]], name
    # Tools cannot derive duration when the input sample is only available in a VPK.
    length = re.search(r'vsnd_duration\s*=\s*([\d.]+)', body)
    assert length and float(length[1]) > 0, name

calls = Counter()
for path in (SCRIPTS / "npc/kv/abilities").glob("*.kv"):
    text = re.sub(r"//[^\n]*|/\*.*?\*/", "", path.read_text("utf-8-sig"), flags=re.S)
    for match in re.finditer(r'(?ms)^"(\w+)"\s*\{(.*?)(?=^"\w+"|\Z)', text):
        for action in re.findall(r'"FireSound"\s*\{([^{}]+)\}', match[2]):
            cue = re.search(r'"EffectName"\s*"WangZhe\.([\w.]+)"', action)
            if cue:
                assert re.search(r'"Target"\s*"TARGET"', action), match[1]
                calls[match[1], cue[1]] += 1
assert calls == Counter((ability, name) for ability, name, _ in CASES), calls
precache = (SCRIPTS / "vscripts/precache.lua").read_text("utf-8-sig")
assert f'"{BANK}"' in re.sub(r"--[^\n]*", "", precache)
print(f"PASS ability sounds: {len(entries)} stock samples, {sum(calls.values())} targeted cues")
