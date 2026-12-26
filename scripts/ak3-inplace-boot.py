#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Ace 5（hdr v4 + 原机 boot 无 ramdisk）刷入修正。

背景：
  这批设备 boot.img 是 header v4、ramdisk_size = 0，generic ramdisk 全在
  vendor_boot / init_boot。AnyKernel3 默认会给 boot 塞一个自己的 ramdisk，
  内核起来后 first-stage init 被这个空 ramdisk 顶掉，表现是卡第一屏/反复重启。
  但不能绕过 magiskboot 直接原地写——magiskboot repack 顺带会重算 AVB，
  绕过它去改 kernel 段，bootloader 校验不过就只剩 fastboot。

做法：
  split_boot 拿到真实 boot.img 之后，如果 header v4 且 ramdisk_size == 0，
  就把 split_img/ramdisk.cpio* 和 ramdisk-new.cpio* 全删掉，让后续
  flash_boot() 里的 magiskboot repack 按"原镜像 ramdisk 为空"处理：
  header、AVB、cmdline 全部由 magiskboot 原样重算，只换 kernel 段。

用法： python3 scripts/ak3-inplace-boot.py /path/to/AnyKernel3/anykernel.sh
"""
import sys

FUNC = r"""# ---- HuiMiao: hdr v4 且原机 boot 无 ramdisk 时，保持 ramdisk 为空 ----
hm_rd32() { od -An -tu4 -j "$2" -N4 "$1" 2>/dev/null | tr -d " \n"; }
hm_noramdisk() {
    local img="$BOOTIMG" magic hver rsz
    [ -f "$img" ] || return 0
    magic=$(dd if="$img" bs=1 count=8 2>/dev/null)
    [ "$magic" = "ANDROID!" ] || return 0
    hver=$(hm_rd32 "$img" 40)
    [ "$hver" = "4" ] || return 0
    rsz=$(hm_rd32 "$img" 12)
    [ "$rsz" = "0" ] || return 0
    ui_print "   ┌ 刷入方式 ── hdr v4 / 原机 boot 没有 ramdisk ──────"
    ui_print "   │ · 保持 ramdisk 为空，避免顶掉 vendor_boot 的 init"
    ui_print "   │ · 只换内核段，header 与 AVB 由 magiskboot 重算"
    rm -f "$SPLITIMG"/ramdisk.cpio* "$AKHOME"/ramdisk-new.cpio*
    ui_print "   └────────────────────────────────────────────────"
    return 0
}
"""

MARKER = "\nsplit_boot\n"
ANCHOR = "\nkver_align\n"


def main():
    if len(sys.argv) < 2:
        print("用法: ak3-inplace-boot.py <anykernel.sh>")
        return 2
    path = sys.argv[1]
    with open(path, encoding="utf-8", errors="surrogateescape") as fh:
        src = fh.read()

    if "hm_noramdisk" in src:
        print("already patched")
        return 0
    if MARKER not in src:
        print("ERROR: 没找到 split_boot 调用，模板可能变了", file=sys.stderr)
        return 3
    if ANCHOR not in src:
        print("ERROR: 没找到 kver_align 调用，模板可能变了", file=sys.stderr)
        return 3

    src = src.replace(MARKER, "\n" + FUNC + "\nsplit_boot\n", 1)
    src = src.replace(ANCHOR, "\nkver_align\nhm_noramdisk\n", 1)

    with open(path, "w", encoding="utf-8", errors="surrogateescape") as fh:
        fh.write(src)
    print("patched: keep boot ramdisk empty on hdr v4")
    return 0


if __name__ == "__main__":
    sys.exit(main())
