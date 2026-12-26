"""Read Source 2 external references without extracting or compiling resources."""

from collections import deque
from contextlib import nullcontext
from functools import lru_cache
import struct


def _references(block):
    start, count = struct.unpack_from("<II", block)
    if (count and start < 8) or start + count * 16 > len(block):
        raise ValueError("incomplete RERL table")
    for i in range(count):
        # Each entry has an 8-byte resource id followed by a relative name pointer.
        field = start + i * 16 + 8
        offset = field + struct.unpack_from("<q", block, field)[0]
        if not start + count * 16 <= offset < len(block):
            raise ValueError("invalid RERL name offset")
        end = block.index(0, offset)
        if end == offset:
            raise ValueError("empty RERL name")
        yield block[offset:end].decode("utf-8")


def _names(location):
    path, prefix, base, length = location
    # A VPK can keep the beginning of a file in its directory, even partway through a field.
    with (path.open("rb") if length else nullcontext()) as stream:
        def read(offset, size):
            if offset < 0 or offset + size > len(prefix) + length:
                raise ValueError("block outside resource")
            data = prefix[offset:offset + size]
            if len(data) < size:
                stream.seek(base + max(0, offset - len(prefix)))
                data += stream.read(size - len(data))
            if len(data) != size:
                raise ValueError("truncated resource")
            return data

        size, version, _, delta, count = struct.unpack("<IHHII", read(0, 16))
        start = 8 + delta
        if version != 12 or start < 16 or start + count * 12 > size or size > len(prefix) + length:
            raise ValueError(f"invalid or unsupported Source 2 header (version {version})")
        for i, (tag, relative, amount) in enumerate(struct.iter_unpack("<4sII", read(start, count * 12))):
            if tag != b"RERL" or not amount:
                continue
            offset = start + 12 * i + 4 + relative
            if offset + amount > size:
                raise ValueError("RERL outside resource")
            yield from _references(read(offset, amount))


def reader(compiled):
    # Key by physical location. Different map packs can supply the same logical paths.
    @lru_cache(maxsize=None)
    def read(location):
        return tuple(compiled(name) for name in _names(location))

    return read


def trace(roots, catalog, loose_lua, read):
    """Visit each resource once and show a shortest path to each missing dependency."""
    queue = deque(sorted(roots))
    parents = dict.fromkeys(queue)
    missing = []
    while queue:
        name = queue.popleft()
        if name not in catalog:
            if name not in loose_lua:
                chain = [name]
                while parents[chain[-1]] is not None:
                    chain.append(parents[chain[-1]])
                missing.append(" -> ".join(reversed(chain)))
            continue
        try:
            children = read(catalog[name])
        except (OSError, ValueError, struct.error) as exc:
            raise ValueError(f"{name}: {exc}") from exc
        for child in children:
            if child not in parents:
                parents[child] = name
                queue.append(child)
    return set(parents), missing
