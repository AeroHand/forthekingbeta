"""Exercise the Windows file-sharing boundary on disposable fixtures, never on Steam."""
import contextlib
import io
import os
from pathlib import Path
import sys
import tempfile
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "workshop"))
import probes


def verify(root):
    target = root / probes.ENTRY
    source = (probes.HERE.parents[1] / probes.ENTRY).read_bytes()
    target.parent.mkdir(parents=True)
    target.write_bytes(source)
    marker = root / "game/dota/steam.inf"
    marker.parent.mkdir(parents=True)
    marker.touch()
    original_inspect = probes.inspect

    for action in ("stage", "restore"):
        before = target.read_bytes()
        with target.open("ab"):
            try:
                probes.run(root, action)
            except PermissionError:
                pass
            else:
                raise AssertionError("must refuse an existing writer")
        assert target.read_bytes() == before
        contested = False

        def attempt_append(data):
            nonlocal contested
            if not contested:
                contested = True
                try:
                    with target.open("ab"):
                        pass
                except PermissionError:
                    pass
                else:
                    raise AssertionError("a second writer could change the verified bytes")
            return original_inspect(data)

        with patch.object(probes, "inspect", attempt_append):
            probes.run(root, action)
        assert contested
        if action == "stage":
            staged = target.read_bytes()
            assert staged.startswith(source + probes.MARKER)
            changed = staged + b"\n-- unsaved\n"
            target.write_bytes(changed)
            try:
                probes.run(root, "restore")
            except ValueError:
                pass
            else:
                raise AssertionError("changed file restored")
            assert target.read_bytes() == changed
            target.write_bytes(staged)
    assert target.read_bytes() == source


if os.name == "nt":
    with tempfile.TemporaryDirectory() as temp, contextlib.redirect_stdout(io.StringIO()):
        verify(Path(temp).resolve())
    print("PASS Workshop staging: Windows writer exclusion, changed file refusal and byte restoration")
else:
    print("SKIP Workshop staging: Windows file sharing required")
