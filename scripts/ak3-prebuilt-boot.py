#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Ace 5 刷入改造：用 CI 预生成的整包 boot.img 直写 boot 分区。

为什么这样做:
  原机 boot 是 header v4 + ramdisk_size=0，kernel 段后面紧跟内嵌 vbmeta(AVB0,
  2496B)，分区末尾是 AVBf footer。换内核时如果只改 kernel 段，新内核比原厂大
  约 950KB，会把 vbmeta 整块碾平 —— bootloader 找不到 vbmeta，直接进 fastboot。
  交给 magiskboot 重排又不可控（上游对 hdr v4 自己标注 temporary）。

  所以改为：CI 用原厂模板（4096B header + 2496B vbmeta）预生成完整 boot.img，
  结构逐字节对齐原厂，刷入端只做一次 dd。

用法: python3 scripts/ak3-prebuilt-boot.py /path/to/AnyKernel3/anykernel.sh
"""
import sys

FUNC = r'''# ---- HuiMiao: 预生成整包 boot.img 直写（kernel + 内嵌 vbmeta + AVBf） ----
hm_flash_prebuilt() {
    local img="$AKHOME/boot-prebuilt.img" sz
    [ -f "$img" ] || return 1
    [ -e "$(echo "$BLOCK" | cut -d\  -f1)" ] || { ui_print "   │ 分区 $BLOCK 不存在"; return 1; }
    sz=$(wc -c < "$img")
    ui_print "   ┌ 刷写 boot ── 预置整包 ────────────────────────────"
    ui_print "   │ · 内核已按原厂布局封装：kernel + 内嵌 vbmeta + AVBf"
    ui_print "   │ · vbmeta 整块原样搬运，header/cmdline 不动"
    ui_print "   │ · 镜像 $sz B → 分区 $BLOCK"
    if dd if="$img" of=$BLOCK $CUSTOMDD 2>/dev/null; then
        sync
        ui_print "   │ √ 写入完成"
    else
        ui_print "   │ × 写入失败"
        return 1
    fi
    ui_print "   └────────────────────────────────────────────────"
    return 0
}

'''

OLD_BRANCH = '''if [ -f "split_img/ramdisk.cpio" ]; then
    unpack_ramdisk
    write_boot
else
    flash_boot
fi'''

NEW_BRANCH = '''if hm_flash_prebuilt; then
    :
elif [ -f "split_img/ramdisk.cpio" ]; then
    unpack_ramdisk
    write_boot
else
    flash_boot
fi'''

ANCHOR = "\nsplit_boot\nkver_align\n"


def main():
    if len(sys.argv) < 2:
        print("用法: ak3-prebuilt-boot.py <anykernel.sh>")
        return 2
    path = sys.argv[1]
    with open(path, encoding="utf-8", errors="surrogateescape") as fh:
        src = fh.read()

    if "hm_flash_prebuilt" in src:
        print("already patched")
        return 0
    if ANCHOR not in src:
        print("ERROR: 找不到独立的 split_boot/kver_align，模板可能变了", file=sys.stderr)
        return 3
    if OLD_BRANCH not in src:
        print("ERROR: 找不到刷入分支原文，模板可能变了", file=sys.stderr)
        return 3

    src = src.replace(ANCHOR, "\n" + FUNC + "\nsplit_boot\nkver_align\n", 1)
    src = src.replace(OLD_BRANCH, NEW_BRANCH, 1)

    with open(path, "w", encoding="utf-8", errors="surrogateescape") as fh:
        fh.write(src)
    print("patched: prebuilt boot.img flash path")
    return 0


if __name__ == "__main__":
    sys.exit(main())
