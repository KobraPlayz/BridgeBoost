#!/usr/bin/env python3
"""Create a process-scoped TLS-compatible ntdll-arc.dll sibling for Bridgeplay WineCX 11.17."""
from pathlib import Path
import hashlib
import json
import struct
import sys

EXPECTED_SHA256 = "4573d521671a48212670e7543aa9ebf0921e383dada69477f677f435df2bef5a"
GUARD_OFFSET = 0x637B6
PATCH_OFFSET = 0x637B8
EXPECTED_GUARD_BYTES = bytes.fromhex("85c0757665488b3c2530000000")


def recompute_pe_checksum(data: bytearray) -> None:
    """Zero and recompute the PE optional header checksum field (optional + 64)."""
    pe_offset = struct.unpack_from("<I", data, 0x3C)[0]
    optional = pe_offset + 24
    struct.pack_into("<I", data, optional + 64, 0)
    checksum = 0
    for i in range(0, len(data), 2):
        checksum += int.from_bytes(data[i : i + 2], "little")
        checksum = (checksum & 0xFFFF) + (checksum >> 16)
    checksum = (checksum & 0xFFFF) + (checksum >> 16)
    struct.pack_into("<I", data, optional + 64, checksum + len(data))


def main() -> None:
    if len(sys.argv) != 2:
        raise SystemExit("Usage: python3 patch-winecx-tls.py /absolute/path/to/private/CrossOver")

    root = Path(sys.argv[1]).expanduser().resolve()
    source = root / "lib/wine/x86_64-windows/ntdll.dll"
    target = source.with_name("ntdll-arc.dll")

    original = source.read_bytes()
    digest = hashlib.sha256(original).hexdigest()
    if digest != EXPECTED_SHA256:
        raise SystemExit(f"Unsupported ntdll.dll SHA-256: {digest}")
    if original[GUARD_OFFSET : GUARD_OFFSET + len(EXPECTED_GUARD_BYTES)] != EXPECTED_GUARD_BYTES:
        raise SystemExit(
            "CW HACK 18756 guard bytes do not match expected loader_init sequence"
        )
    if original[PATCH_OFFSET : PATCH_OFFSET + 2] != bytes.fromhex("7576"):
        raise SystemExit("Unexpected instruction bytes at CW HACK 18756 patch offset")

    patched = bytearray(original)
    patched[PATCH_OFFSET] = 0xEB  # Unconditional jmp +0x76 skipping CW HACK 18756
    recompute_pe_checksum(patched)

    if target.exists() or target.is_symlink():
        target.unlink()
    target.write_bytes(patched)
    if source.read_bytes() != original:
        raise SystemExit("Source ntdll.dll must remain untouched")

    record = {
        "source": str(source),
        "target": str(target),
        "offset": hex(PATCH_OFFSET),
        "before": original[PATCH_OFFSET : PATCH_OFFSET + 2].hex(),
        "after": bytes(patched[PATCH_OFFSET : PATCH_OFFSET + 2]).hex(),
        "original_sha256": digest,
        "patched_sha256": hashlib.sha256(patched).hexdigest(),
        "scope": "Selected by bridgeboost-regions.dylib only for opted-in BridgeBoost / probe processes",
    }
    print(json.dumps(record, indent=2))


if __name__ == "__main__":
    main()
