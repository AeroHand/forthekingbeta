"""Small Source 2 files and VPKs independent of Dota and the Steam library."""

from contextlib import redirect_stdout
from io import StringIO
import runpy
import struct
import sys
import tempfile
from pathlib import Path

scripts = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(scripts))
resources = runpy.run_path(str(scripts / "verify-dota-resources.py"))
from workshop import resource_links as links


def resource(*names):
    # Version 12. Each name pointer is relative to its own offset field.
    body = bytearray(struct.pack("<II", 8, len(names)) + bytes(16 * len(names)))
    for i, name in enumerate(names):
        field = 16 + i * 16
        struct.pack_into("<q", body, field, len(body) - field)
        body.extend(name.encode() + b"\0")
    return struct.pack("<IHHII4sII", 28 + len(body), 12, 0, 8, 1, b"RERL", 8, len(body)) + body


def pack(folder, version, inline, prefix, map_name="testmode", stem="a", target="b"):
    path = folder / (f"{map_name}.vpk" if inline else "pak01_dir.vpk")
    data = resource(f"particles/{target}.vpcf", r"Models\Head.MDL")
    tree = b"vpcf_c\0particles\0" + stem.encode() + b"\0"
    tail = b"pad" + data[prefix:]
    tree += resources["ENTRY"].pack(0, prefix, 0x7FFF if inline else 7, 3, len(tail) - 3, 0xFFFF)
    tree += data[:prefix] + b"\0\0\0"
    header = struct.pack("<III", 0x55AA1234, version, len(tree))
    if version == 2:
        header += struct.pack("<IIII", len(tail) if inline else 0, 0, 0, 0)
    if not inline:
        (folder / "pak01_007.vpk").write_bytes(tail)
    path.write_bytes(header + tree + (tail if inline else b""))
    return path


A = "particles/a.vpcf_c"
B = "particles/b.vpcf_c"
HAT = "models/head.vmdl_c"
CHILD = "models/missing.vmdl_c"
LUA = "scripts/vscripts/test.lua_c"


def preloaded(data):
    return resources["ResourceLocation"](path=Path("prefix-only.vpk"), prefix=data, offset=0, length=0)


def memory(*names):
    return preloaded(resource(*names))


with tempfile.TemporaryDirectory() as tmp:
    for version in (1, 2):
        for inline in (False, True):
            for prefix in (0, 8, 22, 39):
                paths, catalog = set(), {}
                resources["index_vpk"](pack(Path(tmp), version, inline, prefix), paths, catalog)
                assert paths == {A}
                catalog[B] = memory(A, LUA[:-2], CHILD[:-2])
                catalog[HAT] = memory()
                read = links.reader(resources["compiled"])
                names, errors = links.trace({A}, catalog, {LUA}, read)
                assert names == {A, B, HAT, LUA, CHILD} and errors == [f"{A} -> {B} -> {CHILD}"]
                catalog[CHILD] = memory()
                assert not links.trace({A}, catalog, {LUA}, read)[1]
                assert links.trace({A}, catalog, set(), read)[1] == [f"{A} -> {B} -> {LUA}"]

# Reject out-of-range references, even when an earlier resource was cached.
for bad in (b"", resource("x")[:-1], resource("x")[:4] + b"\x0d" + resource("x")[5:],
            resource("x")[:20] + b"\xff" * 4 + resource("x")[24:],
            resource("x")[:-1] + b"x", resource("x")[:44] + b"\x7f" * 8 + resource("x")[52:]):
    _, errors = links.trace({B}, {B: memory(A, CHILD), A: preloaded(bad)}, set(), read)
    assert len(errors) == 2 and errors[0].startswith(f"{B} -> {A}: ") and errors[1] == f"{B} -> {CHILD}"
with tempfile.TemporaryDirectory() as tmp:
    addon = Path(tmp)
    maps = addon / "maps"
    maps.mkdir()
    # Only testmode depends on the map-pack version of A. The addon and 1v1
    # must still see the base version even when testmode is visited first.
    pack(maps, 2, True, 0)
    pack(maps, 2, True, 0, map_name="1v1", stem="z", target="a")
    (addon / "addoninfo.txt").write_text('// maps "retired"\nmaps "testmode 1v1"\n')
    spare = "particles/spare.vpcf_c"
    file = addon / "spare.vpcf_c"
    file.write_bytes(resource(CHILD[:-2]))
    catalog = {A: memory(), B: memory(A), HAT: memory()}
    check = resources["check_dependencies"]
    output = StringIO()
    with redirect_stdout(output):
        assert check(catalog, {spare: file}, {A}, addon) == []
        assert f"NOTE outside checked roots: {spare} -> {CHILD}" in output.getvalue()
        assert check(catalog, {spare: file}, {spare}, addon) == [f"addon: {spare} -> {CHILD}"]
        catalog[B] = memory(CHILD)
        assert check(catalog, {spare: file}, {A}, addon) == [f"testmode: {A} -> {B} -> {CHILD}"]
        # A local file shadowed by the 1v1 pack has its own dependencies.
        shadow = "particles/z.vpcf_c"
        extra = StringIO()
        with redirect_stdout(extra):
            assert check(catalog, {shadow: file}, {A}, addon) == [f"testmode: {A} -> {B} -> {CHILD}"]
        assert f"NOTE outside checked roots: {shadow} -> {CHILD}" in extra.getvalue()
        # An unused, malformed file must not swallow other diagnostics.
        file.write_bytes(b"truncated")
        extra = StringIO()
        with redirect_stdout(extra):
            assert check(catalog, {spare: file}, {A}, addon) == [f"testmode: {A} -> {B} -> {CHILD}"]
        assert f"NOTE outside checked roots: {spare}" in extra.getvalue()
        assert any(spare in problem for problem in check(catalog, {spare: file}, {spare}, addon))
print("PASS Source 2 links: VPK v1/v2, split and inline data, cycles, offsets, Lua, map packs and unused assets")
