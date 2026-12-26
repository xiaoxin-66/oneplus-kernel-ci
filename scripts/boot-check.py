#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""boot.img 结构体检：header / 内嵌 vbmeta / AVB footer 三者是否自洽。

用法: python3 boot-check.py boot.img [原厂_boot.img]

判据（Ace 5 / sm8650 / v4 header）:
  kernel 紧随 4096 处的 header，ramdisk 应为 0；
  vbmeta(AVB0) 应在 kernel 之后按 4096 对齐；
  分区末尾 64B 必须是 AVBf，且其 vbmeta_offset/size 与实际 AVB0 位置一致。
"""
import struct
import sys


def be64(b, o):
    return struct.unpack_from(">Q", b, o)[0]


def main():
    if len(sys.argv) < 2:
        print("用法: boot-check.py <boot.img> [ref_boot.img]")
        return 2
    d = open(sys.argv[1], "rb").read()
    ok = True

    def bad(msg):
        nonlocal ok
        ok = False
        print("  [X] " + msg)

    def good(msg):
        print("  [v] " + msg)

    print(f"== {sys.argv[1]}  ({len(d):,} B)")
    if d[:8] != b"ANDROID!":
        bad("magic != ANDROID!")
        return 1
    ks, rs = struct.unpack_from("<II", d, 8)
    hs, hv = struct.unpack_from("<I", d, 0x14)[0], struct.unpack_from("<I", d, 0x28)[0]
    print(f"  header_size={hs} header_version={hv} kernel_size={ks:,} ramdisk_size={rs}")
    if rs != 0:
        bad(f"ramdisk_size={rs} 非 0（原机应为 0，ramdisk 在 vendor_boot）")
    else:
        good("ramdisk_size = 0")

    avb0 = d.find(b"AVB0")
    if avb0 < 0:
        bad("找不到 AVB0（内嵌 vbmeta 丢失 / 被覆盖）")
    else:
        good(f"AVB0 在 {avb0:,}")
        kend = 4096 + ks
        if avb0 < kend:
            bad(f"vbmeta({avb0:,}) 落在 kernel 区间内（kernel 结束于 {kend:,}）→ 被内核数据覆盖")
        elif avb0 % 4096:
            bad(f"vbmeta 未按 4096 对齐（{avb0 % 4096}）")
        else:
            good(f"vbmeta 在 kernel 之后、4096 对齐（gap {avb0 - kend} B）")
        magic = d[avb0:avb0 + 4]
        if magic == b"AVB0":
            auth = be64(d, avb0 + 12)
            aux = be64(d, avb0 + 20)
            print(f"  vbmeta: auth_block={auth} aux_block={aux} 有效长度={256 + auth + aux}")

    if d[-64:-60] != b"AVBf":
        bad("末尾 64B 不是 AVBf footer")
    else:
        ois = be64(d, len(d) - 64 + 12)
        voff = be64(d, len(d) - 64 + 20)
        vsz = be64(d, len(d) - 64 + 28)
        print(f"  footer: original_image_size={ois:,} vbmeta_offset={voff:,} vbmeta_size={vsz:,}")
        if avb0 >= 0 and voff != avb0:
            bad(f"footer 的 vbmeta_offset({voff:,}) != 实际 AVB0({avb0:,}) → bootloader 会拒")
        elif avb0 >= 0:
            good("footer 与 AVB0 位置一致")
        if avb0 >= 0 and ois != avb0:
            bad(f"footer original_image_size({ois:,}) != AVB0 偏移({avb0:,})")
        elif avb0 >= 0:
            good("footer original_image_size 与 AVB0 对齐一致")

    if len(sys.argv) > 2:
        r = open(sys.argv[2], "rb").read()
        ksr = struct.unpack_from("<I", r, 8)[0]
        print(f"== 原厂参考: kernel_size={ksr:,} (本包差 {ks - ksr:+,} B)")

    print("== 结果:", "自洽" if ok else "不自洽（会被 bootloader 拒）")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
