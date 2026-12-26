"""Temporarily append Tools checks to an independent, matching Steam copy."""
import argparse
import hashlib
import os
from pathlib import Path

HERE = Path(__file__).resolve().parent
ENTRY = Path("game/dota_addons/wangzhetest/scripts/vscripts/addon_game_mode.lua")
MARKER = b"\n-- FTK_LOCAL_WORKSHOP_CHECKS "
CHECKS = ("verify-values.lua", "verify-waves.lua")


def payload():
    return b"".join(b"do\n" + (HERE / name).read_bytes() + b"\nend\n" for name in CHECKS)


def inspect(data):
    if MARKER not in data:
        return data, None
    source, _, footer = data.partition(MARKER)
    stamp, _, body = footer.partition(b"\n")
    if stamp != hashlib.sha256(source + body).hexdigest().encode("ascii"):
        raise ValueError("Entry changed after staging. Keep the edits and compare the two copies manually.")
    return source, body


def run(root, action):
    root = root.resolve(strict=True)
    source = HERE.parents[1] / ENTRY
    target = root / ENTRY
    if not (root / "game/dota/steam.inf").is_file() or not target.is_file():
        raise ValueError("Expected a Dota installation with wangzhetest already synced.")
    if target.resolve() != target or source.samefile(target) or target.stat().st_nlink != 1:
        raise ValueError("Use an independent Steam copy without junctions, symlinks or hard links.")
    with target.open("rb" if action == "status" else "r+b") as entry:
        data = entry.read()
        original, body = inspect(data)
        if action == "restore" and body is not None:
            # Only the suffix added by stage is ours, even if the repository changed meanwhile.
            entry.truncate(len(original))
            expected = original
        elif action == "stage" and body is None:
            if source.read_bytes() != original:
                raise ValueError("Entry differs from the repository. Reconcile it before staging.")
            checks = payload()
            stamp = hashlib.sha256(original + checks).hexdigest().encode("ascii")
            footer = MARKER + stamp + b"\n" + checks
            entry.write(footer)
            expected = original + footer
        else:
            expected = data
        if expected != data:
            entry.flush()
            os.fsync(entry.fileno())
    data = target.read_bytes()
    if expected != data:
        raise ValueError("Concurrent edit. Inspect the Steam entry before starting a game.")
    original, body = inspect(data)
    if body is not None and body != payload():
        raise ValueError("Older checks present. Restore the previous session first.")
    if original != source.read_bytes():
        raise ValueError("Entry differs from the repository. Compare manually.")
    print("STAGED" if body is not None else "CLEAN", target)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("dota", type=Path)
    parser.add_argument("action", nargs="?", default="status", choices=["status", "stage", "restore"])
    options = parser.parse_args()
    try:
        run(options.dota, options.action)
    except (OSError, ValueError) as error:
        parser.exit(1, str(error) + "\n")
