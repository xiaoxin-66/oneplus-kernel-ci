#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""按原厂 boot 模板生成可刷入的 boot.img（Ace 5 / hdr v4 / ramdisk 0 / 内嵌 AVB）。

用法:
    python3 gen-boot.py <Image> <输出 boot.img> [--dev oneplus_ace5_b] [--os 16.0.7.200]

做的事:
    1. 用模板里的 4096B header（含 os_version / header_version=4），只改 kernel_size
    2. kernel 从 4096 开始写入
    3. vbmeta 整块（2496B，签名原样）搬到 align_up(4096+kernel_size, 4096)
    4. 末尾 64B 写 AVBf footer，original_image_size / vbmeta_offset 指向新位置
    5. 其余按分区大小补零

为什么不能只改 kernel：
    新内核比原厂大 ~950KB，跨过原 vbmeta 偏移会把 AVB0 整块冲掉，
    bootloader 读不到 vbmeta 就直接进 fastboot。
"""
import argparse
import hashlib
import json
import os
import struct
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
TMPL_DIR = os.path.join(HERE, "boot-tmpl")
ALIGN = 4096


def load_template(dev, osver):
    base = f"{dev}_{osver}"
    stub = os.path.join(TMPL_DIR, base + ".stub")
    meta = os.path.join(TMPL_DIR, base + ".json")
    if not (os.path.exists(stub) and os.path.exists(meta)):
        cands = sorted(f for f in os.listdir(TMPL_DIR) if f.endswith(".stub") and dev in f)
        if not cands:
            raise SystemExit(f"没有 {dev} 的 boot 模板（{TMPL_DIR}）")
        base = cands[-1][:-5]
        stub = os.path.join(TMPL_DIR, base + ".stub")
        meta = os.path.join(TMPL_DIR, base + ".json")
        print(f"   模板回退到 {base}")
    return open(stub, "rb").read(), json.load(open(meta))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("image")
    ap.add_argument("out")
    ap.add_argument("--dev", default="oneplus_ace5_b")
    ap.add_argument("--os", dest="osver", default="17.0.0")
    a = ap.parse_args()

    stub, meta = load_template(a.dev, a.osver)
    hdr_len = meta["stub_header_len"]
    vsz = meta["vbmeta_size"]
    part = meta["partition_size"]
    koft = meta["kernel_off"]

    hdr = bytearray(stub[:hdr_len])
    vbm = stub[hdr_len:hdr_len + vsz]
    raw = open(a.image, "rb").read()
    img = raw
    if raw[:2] == b"\x1f\x8b":
        import gzip
        img = gzip.decompress(raw)
        print(f"   输入是 gzip，解压 {len(raw):,} -> {len(img):,} B")
    elif raw[:4] == b"\x02\x21\x4c\x18":
        import lz4.block
        img = lz4.block.decompress(raw, uncompressed_size=256 << 20)
        print(f"   输入是 lz4 legacy，解压 {len(raw):,} -> {len(img):,} B")
    if img[:2] != b"MZ" or img[0x38:0x3c] != b"ARMd":
        raise SystemExit("输入不是 arm64 未压缩 Image（缺 MZ / ARM\\x64 magic）")
    ks = len(img)

    if hdr[:8] != b"ANDROID!":
        raise SystemExit("模板 header magic 不对")
    if struct.unpack_from("<I", hdr, 0x28)[0] != 4:
        raise SystemExit("模板不是 header v4")
    if struct.unpack_from("<I", hdr, 12)[0] != 0:
        raise SystemExit("模板原 ramdisk_size != 0，不是本机型该用的模板")
    if len(vbm) != vsz or vbm[:4] != b"AVB0":
        raise SystemExit("模板里的 vbmeta 不完整")

    struct.pack_into("<I", hdr, 8, ks)
    voff = (koft + ks + ALIGN - 1) // ALIGN * ALIGN
    need = voff + vsz
    if need > part - 64:
        raise SystemExit(f"kernel+vbmeta {need:,} 超出分区 {part:,}")

    out = bytearray(part)
    out[0:hdr_len] = hdr
    out[koft:koft + ks] = img
    out[voff:voff + vsz] = vbm

    footer = (b"AVBf" + struct.pack(">I", 1) + struct.pack(">I", 0)
              + struct.pack(">Q", voff) + struct.pack(">Q", voff)
              + struct.pack(">Q", vsz) + b"\x00" * 28)
    assert len(footer) == 64
    out[-64:] = footer

    open(a.out, "wb").write(out)
    print(f"   kernel_size = {ks:,}")
    print(f"   vbmeta      = {voff:,} .. {voff + vsz:,}  ({vsz} B)")
    print(f"   footer      = ois/voff {voff:,}, vsz {vsz}")
    print(f"   output      = {a.out}  {len(out):,} B  md5 {hashlib.md5(out).hexdigest()}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
