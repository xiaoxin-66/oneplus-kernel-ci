#!/usr/bin/env python3
"""Patch modversions CRC slots in an arm64 Image for the Ace 5 vendor modules.

The vendor module oplus_bsp_sched_ext.ko carries the CRCs it expects in its
own __versions section.  Four of those exports (__scx_ops_enabled, non_ext_task,
iso_masks, ext_module_loaded) have different CRCs in our kernel because of
HMBIRD/sched_ext header layout differences.  Instead of weakening
kernel/module/version.c, rewrite only the four __kcrctab slots inside the final
Image using their addresses from the freshly built vmlinux.

This script is deliberately stdlib-only (no pyelftools on GitHub runners).
"""
import argparse
import glob
import os
import re
import struct
import sys

EXPECTED = {
    # From oplus_bsp_sched_ext.ko __versions (Ace 5 ColorOS 16 / 6.1.141)
    "__scx_ops_enabled": 0x85F027AB,
    "non_ext_task": 0xFD0701E9,
    "iso_masks": 0xCB6A4C44,
    "ext_module_loaded": 0x2D91F265,
}

ELF_MAGIC = b"\x7fELF"


def read_symbols(path):
    """Return {name: value} for all symbols in an ELF64 little-endian file."""
    with open(path, "rb") as f:
        data = f.read()
    if data[:4] != ELF_MAGIC:
        raise ValueError(f"{path}: not an ELF file")
    if data[4] != 2 or data[5] != 1:
        raise ValueError(f"{path}: expected ELF64 little-endian")
    e_shoff = struct.unpack_from("<Q", data, 0x28)[0]
    e_shentsize, e_shnum, e_shstrndx = struct.unpack_from("<HHH", data, 0x3A)
    sections = []
    for i in range(e_shnum):
        off = e_shoff + i * e_shentsize
        fields = struct.unpack_from("<IIQQQQIIQQ", data, off)
        sections.append({
            "name_off": fields[0], "type": fields[1], "flags": fields[2],
            "addr": fields[3], "offset": fields[4], "size": fields[5],
            "link": fields[6], "info": fields[7], "entsize": fields[9],
        })


    def section_name(sec):
        if e_shstrndx >= len(sections):
            return ""
        strtab = sections[e_shstrndx]
        start = strtab["offset"] + sec["name_off"]
        end = data.find(b"\0", start)
        if end < 0:
            end = len(data)
        return data[start:end].decode("utf-8", "replace")

    for sec in sections:
        sec["name"] = section_name(sec)

    symbols = {}
    for sec in sections:
        if sec["type"] != 2 or sec["entsize"] < 24:  # SHT_SYMTAB
            continue
        if sec["link"] >= len(sections):
            continue
        strsec = sections[sec["link"]]
        str_off, str_len = strsec["offset"], strsec["size"]
        ent = sec["entsize"]
        for off in range(sec["offset"], sec["offset"] + sec["size"], ent):
            st_name, st_info, st_other, st_shndx, st_value, sym_size = struct.unpack_from(
                "<IBBHQQ", data, off)
            if not st_name:
                continue
            nstart = str_off + st_name
            nend = data.find(b"\0", nstart, str_off + str_len)
            if nend < 0:
                nend = str_off + str_len
            name = data[nstart:nend].decode("utf-8", "replace")
            symbols[name] = st_value
    return symbols


def read_symvers(path):
    crcs = {}
    with open(path, "r", encoding="utf-8", errors="replace") as f:
        for line in f:
            parts = line.rstrip("\n").split("\t")
            if len(parts) < 2:
                continue
            try:
                crc = int(parts[0], 16) & 0xFFFFFFFF
            except ValueError:
                continue
            crcs[parts[1]] = crc
    return crcs


def find_vmlinux(values):
    if values:
        for p in values:
            if os.path.isfile(p):
                return p
            # allow a directory to be passed
            if os.path.isdir(p):
                q = os.path.join(p, "vmlinux")
                if os.path.isfile(q):
                    return q
        raise SystemExit("no vmlinux found in: " + ", ".join(values))
    for p in (
        "vmlinux",
        "out/vmlinux",
        "kernel_workspace/kernel_platform/common/out/vmlinux",
        "kernel_workspace/kernel_platform/out/vmlinux",
    ):
        if os.path.isfile(p):
            return p
    # Kleaf 6.18：vmlinux 在 out/<target>/dist/vmlinux（4k 那套，避开 16k）
    for q in sorted(glob.glob("kernel_workspace/kernel_platform/out/*/dist/vmlinux")):
        if "16k" in q:
            continue
        if os.path.isfile(q):
            return q
    raise SystemExit("vmlinux not found; pass --vmlinux PATH")


def patch_image(path, base, offsets, current, expected, dry_run=False):
    if not os.path.isfile(path):
        print(f"SKIP missing image: {path}")
        return True
    with open(path, "r+b") as f:
        # ARM64 Image header magic "ARM\x64" sits at byte offset 0x38.
        f.seek(0x38)
        magic = f.read(4)
        if magic != b"ARM\x64":
            raise SystemExit(f"{path}: not an arm64 Image (magic at 0x38 = {magic!r})")
        for sym, off in offsets.items():
            if off < 0 or off + 4 > os.path.getsize(path):
                raise SystemExit(f"{path}: CRC slot offset {off:#x} out of range")
            f.seek(off)
            raw = f.read(4)
            val = struct.unpack("<I", raw)[0]
            want = expected[sym]
            old = current.get(sym)
            if val == want:
                print(f"{os.path.basename(path)}: {sym:24s} already {want:08x} @ {off:#x}")
                continue
            if old is not None and val != old:
                raise SystemExit(
                    f"{path}: {sym} CRC slot @ {off:#x} is {val:08x}, expected current {old:08x}; refusing to patch")
            print(f"{os.path.basename(path)}: {sym:24s} {val:08x} -> {want:08x} @ {off:#x}")
            if not dry_run:
                f.seek(off)
                f.write(struct.pack("<I", want))
    return True


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--vmlinux", action="append", default=[])
    ap.add_argument("--symvers", default=None)
    ap.add_argument("--image", action="append", default=[])
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args()

    vmlinux = find_vmlinux(args.vmlinux)
    symvers_path = args.symvers or os.path.join(os.path.dirname(os.path.abspath(vmlinux)), "vmlinux.symvers")
    if not os.path.isfile(symvers_path):
        raise SystemExit(f"vmlinux.symvers not found: {symvers_path}")
    syms = read_symbols(vmlinux)
    if "_text" not in syms:
        raise SystemExit(f"{vmlinux}: _text symbol not found")
    base = syms["_text"]
    current = {name: crc for name, crc in read_symvers(symvers_path).items() if name in EXPECTED}
    offsets = {}
    missing = []
    for name in EXPECTED:
        k = "__crc_" + name
        if k not in syms:
            missing.append(k)
        else:
            offsets[name] = syms[k] - base
    if len(missing) == len(EXPECTED):
        # 4 个槽位一个都没有 → 这台机型不是 Ace 5 的 vendor sched_ext ABI（如 OnePlus 16 / 6.18），
        # 这步本来就不适用，直接跳过（exit 0）。
        print(f"{vmlinux}: none of the 4 sched_ext CRC slots are exported — not applicable, skip")
        return 0
    if missing:
        raise SystemExit(f"{vmlinux}: missing {len(missing)} CRC slots: {', '.join(missing)} (was the symbol exported?)")

    print(f"vmlinux: {vmlinux}")
    print(f"base _text: {base:#x}")
    for name in EXPECTED:
        print(f"{name:24s} crc_addr={syms['__crc_'+name]:#x} offset={offsets[name]:#x} "
              f"current={current.get(name, 0):08x} expected={EXPECTED[name]:08x}")

    images = args.image or [
        "AnyKernel3/Image",
        "kernel_workspace/kernel_platform/out/Final-Image-Find/Image",
        "kernel_workspace/kernel_platform/common/out/arch/arm64/boot/Image",
        "kernel_workspace/kernel_platform/out/arch/arm64/boot/Image",
        "out/arch/arm64/boot/Image",
    ]
    found = False
    for img in images:
        if os.path.isfile(img):
            found = True
            patch_image(img, base, offsets, current, EXPECTED, args.dry_run)
    if not found:
        raise SystemExit("no Image found; pass --image PATH")
    print("CRC patch done")


if __name__ == "__main__":
    main()
