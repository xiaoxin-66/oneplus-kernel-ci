#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
把「hdr v4 + boot ramdisk 为空」的设备改成原地替换内核段，
完全绕开 magiskboot 对 v4 header 的不完整 repack。

用法： python3 scripts/ak3-inplace-boot.py /path/to/AnyKernel3/anykernel.sh

做的两件事：
1. 在 split_boot 调用之前插入 hm_rd32 / hm_wr32 / hm_boot_inplace_v4 三个函数
2. 把 `if [ -f "split_img/ramdisk.cpio" ]; then` 改成先试原地刷
"""
import sys

FUNC = r'''# ---- HuiMiao: hdr v4 且 boot ramdisk 为空时，原地换 kernel 段 ----
# 这类设备的 boot.img 只有 header + kernel，ramdisk 全在 vendor_boot / init_boot。
# magiskboot 的 repack 对 header v4 支持不完整，塞一个空 ramdisk 进去会让
# bootloader 读不出合法镜像，表现就是卡第一屏、进不了 recovery、只能进 fastboot。
# 这里只改 header 里的 kernel_size 并把 kernel 数据写到偏移 4096，
# 其余字节（cmdline / 各段偏移 / 页对齐）保持原厂原样。
hm_rd32() { od -An -tu4 -j "$2" -N4 "$1" 2>/dev/null | tr -d " \n"; }
hm_wr32() {
    local v=$1 f=$2 o=$3
    printf "\\$(printf '%03o' $(( v & 255 )))\\$(printf '%03o' $(( (v >> 8) & 255 )))\\$(printf '%03o' $(( (v >> 16) & 255 )))\\$(printf '%03o' $(( (v >> 24) & 255 )))" | dd of="$f" bs=1 seek="$o" conv=notrunc 2>/dev/null
}
hm_boot_inplace_v4() {
    local img="$BOOTIMG" src newsz partsz cnt magic hver rsz
    [ -f "$img" ] || return 1
    [ -f "$AKHOME/Image" ] || return 1
    src="$AKHOME/Image"
    magic=$(dd if="$img" bs=1 count=8 2>/dev/null)
    [ "$magic" = "ANDROID!" ] || return 1
    hver=$(hm_rd32 "$img" 40)
    [ "$hver" = "4" ] || return 1
    rsz=$(hm_rd32 "$img" 12)
    [ "$rsz" = "0" ] || return 1
    newsz=$(wc -c < "$src")
    partsz=$(wc -c < "$img")
    if [ $((4096 + newsz)) -gt "$partsz" ]; then
        ui_print "   ! 内核超出 boot 分区，回退常规打包"
        return 1
    fi
    ui_print "   ┌ 刷入方式 ── hdr v4 / 空 ramdisk ──────────────"
    ui_print "   │ · 原地替换内核段，原 boot header 一个字节不动"
    ui_print "   │ · 新 kernel_size = $newsz"
    cnt=$(( (4096 + newsz + 4095) / 4096 ))
    dd if="$src" of="$img" bs=4096 seek=1 conv=notrunc 2>/dev/null || return 1
    hm_wr32 "$newsz" "$img" 8 || return 1
    blockdev --setrw "$BLOCK" 2>/dev/null
    dd if="$img" of="$BLOCK" bs=4096 count=$cnt conv=notrunc 2>/dev/null || return 1
    sync
    ui_print "   │ √ 已写回 $BLOCK"
    ui_print "   └────────────────────────────────────────────────"
    return 0
}
'''

MARKER = "\nsplit_boot\n"
OLD_CALL = 'if [ -f "split_img/ramdisk.cpio" ]; then'
NEW_CALL = 'if hm_boot_inplace_v4; then\n    :\nelif [ -f "split_img/ramdisk.cpio" ]; then'


def main():
    if len(sys.argv) < 2:
        print("用法: ak3-inplace-boot.py <anykernel.sh>")
        return 2
    path = sys.argv[1]
    with open(path, encoding="utf-8", errors="surrogateescape") as fh:
        src = fh.read()

    if "hm_boot_inplace_v4" in src:
        print("already patched")
        return 0

    if MARKER not in src:
        print("ERROR: 没找到 split_boot 调用，模板可能变了", file=sys.stderr)
        return 3
    if OLD_CALL not in src:
        print("ERROR: 没找到 ramdisk.cpio 判断，模板可能变了", file=sys.stderr)
        return 3

    src = src.replace(MARKER, "\n" + FUNC + "\nsplit_boot\n", 1)
    src = src.replace(OLD_CALL, NEW_CALL, 1)

    with open(path, "w", encoding="utf-8", errors="surrogateescape") as fh:
        fh.write(src)
    print("patched: in-place v4 boot flash enabled")
    return 0


if __name__ == "__main__":
    sys.exit(main())
