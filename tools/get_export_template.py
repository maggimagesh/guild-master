#!/usr/bin/env python3
"""Fetch only the Linux export template(s) out of Godot's official 1.2 GB export_templates.tpz, using HTTP range
requests on the zip (central directory first, then just the wanted members). Installs to
~/.local/share/godot/export_templates/<version>/ where `godot --export-release` looks.

Usage: python3 tools/get_export_template.py [4.7.2]   (default: the installed godot's version)
"""
import os, struct, subprocess, sys, urllib.request, zlib
from pathlib import Path

WANT = ["linux_release.x86_64", "linux_debug.x86_64"]


def version():
    if len(sys.argv) > 1: return sys.argv[1]
    out = subprocess.run(["godot", "--version"], capture_output=True, text=True).stdout.strip().splitlines()[-1]
    return ".".join(out.split(".")[:3])          # 4.7.2.stable.official.x -> 4.7.2


def get(url, start, end):
    req = urllib.request.Request(url, headers={"Range": f"bytes={start}-{end}", "User-Agent": "guild-master-build"})
    with urllib.request.urlopen(req, timeout=120) as r:
        return r.read()


def size(url):
    req = urllib.request.Request(url, method="HEAD", headers={"User-Agent": "guild-master-build"})
    with urllib.request.urlopen(req, timeout=60) as r:
        return int(r.headers["Content-Length"])


def main():
    v = version()
    url = f"https://github.com/godotengine/godot/releases/download/{v}-stable/Godot_v{v}-stable_export_templates.tpz"
    dest = Path.home() / f".local/share/godot/export_templates/{v}.stable"
    dest.mkdir(parents=True, exist_ok=True)
    total = size(url)
    tail = get(url, max(0, total - 65536), total - 1)
    eocd = tail.rfind(b"PK\x05\x06")
    cd_size, cd_off = struct.unpack("<II", tail[eocd + 12:eocd + 20])
    if cd_off == 0xFFFFFFFF:                                    # zip64
        loc = tail.rfind(b"PK\x06\x07")
        z64 = struct.unpack("<Q", tail[loc + 8:loc + 16])[0]
        rec = get(url, z64, z64 + 55)
        cd_size, cd_off = struct.unpack("<QQ", rec[40:56])
    cd = get(url, cd_off, cd_off + cd_size - 1)
    i = 0
    found = {}
    while i < len(cd) and cd[i:i + 4] == b"PK\x01\x02":
        method, = struct.unpack("<H", cd[i + 10:i + 12])
        crc, = struct.unpack("<I", cd[i + 16:i + 20])
        csize, usize = struct.unpack("<II", cd[i + 20:i + 28])
        nlen, xlen, clen = struct.unpack("<HHH", cd[i + 28:i + 34])
        off, = struct.unpack("<I", cd[i + 42:i + 46])
        name = cd[i + 46:i + 46 + nlen].decode()
        extra = cd[i + 46 + nlen:i + 46 + nlen + xlen]
        j = 0
        while j < len(extra):                                    # zip64 extra field: real sizes / offset
            hid, hlen = struct.unpack("<HH", extra[j:j + 4])
            if hid == 1:
                vals = list(struct.unpack("<" + "Q" * (hlen // 8), extra[j + 4:j + 4 + hlen]))
                if usize == 0xFFFFFFFF: usize = vals.pop(0)
                if csize == 0xFFFFFFFF: csize = vals.pop(0)
                if off == 0xFFFFFFFF: off = vals.pop(0)
            j += 4 + hlen
        base = name.rsplit("/", 1)[-1]
        if base in WANT or base == "version.txt": found[base] = (off, csize, usize, method, crc)
        i += 46 + nlen + xlen + clen
    for base, (off, csize, usize, method, crc) in found.items():
        hdr = get(url, off, off + 29)
        nlen, xlen = struct.unpack("<HH", hdr[26:30])
        start = off + 30 + nlen + xlen
        print(f"  {base}: {csize / 1e6:.0f} MB…", flush=True)
        data = get(url, start, start + csize - 1)
        if method == 8: data = zlib.decompress(data, -15)
        assert len(data) == usize and zlib.crc32(data) == crc, f"{base}: size/CRC mismatch"   # integrity vs the zip
        (dest / base).write_bytes(data)
        if base.endswith(".x86_64"): os.chmod(dest / base, 0o755)
    missing = [w for w in WANT if w not in found]
    print(f"installed to {dest}" + (f" (missing: {missing})" if missing else ""))


if __name__ == "__main__":
    main()
