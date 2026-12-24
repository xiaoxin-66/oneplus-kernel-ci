#!/usr/bin/env bash
# 从官方原厂包生成「导出符号基准」，供 tools/symalign.py 做全机型对齐检查。
#
#   bash tools/stock-exports.sh boot.img oneplus_ace5_b
#   bash tools/stock-exports.sh vendor_boot.img oneplus_13      # 内核在 vendor_boot 里时同理
#
# 产物：stock-exports/<机型>.txt（只保留 __ksymtab_* 行，体积约 200KB）
# 依赖：pip install vmlinux-to-elf
set -euo pipefail
IMG="${1:?用法: stock-exports.sh <boot.img> <机型名>}"
DEV="${2:?用法: stock-exports.sh <boot.img> <机型名>}"
OUT_DIR="$(cd "$(dirname "$0")/.." && pwd)/stock-exports"
mkdir -p "$OUT_DIR"
TMP="$(mktemp -d)"

python3 - "$IMG" "$TMP/Image" <<'PY'
import struct, sys
src, dst = sys.argv[1], sys.argv[2]
d = open(src, "rb").read()
if d[:8] != b"ANDROID!":
    open(dst, "wb").write(d)          # 已经是 raw Image
    sys.exit(0)
ks = struct.unpack_from("<I", d, 8)[0]
page = struct.unpack_from("<I", d, 36)[0] or 4096
open(dst, "wb").write(d[page:page + ks])
print(f"kernel_size={ks} page={page}")
PY

command -v vmlinux-to-elf >/dev/null || { echo "缺 vmlinux-to-elf：pip install vmlinux-to-elf"; exit 1; }
vmlinux-to-elf "$TMP/Image" "$TMP/vmlinux.elf" >/dev/null
nm -a "$TMP/vmlinux.elf" | awk '$3 ~ /^__ksymtab_(gpl_)?/ {print $1, $2, $3}' > "$OUT_DIR/$DEV.txt"
echo "✅ 已生成 $OUT_DIR/$DEV.txt（$(wc -l < "$OUT_DIR/$DEV.txt") 条导出符号）"
rm -rf "$TMP"
