#!/usr/bin/env bash
# 比较两个内核 Image，逐字节列出差异并打印上下文
# 用途：验证「只改了 1 个字节」的修复包到底改了什么（是符号名、字符串，还是别的）
# 用法：bash tools/diff-image.sh <原Image> <修复Image> [上下文字节数，默认32]
set -u
A="${1:-}"; B="${2:-}"; CTX="${3:-32}"
if [ -z "$A" ] || [ -z "$B" ] || [ ! -f "$A" ] || [ ! -f "$B" ]; then
  echo "用法: bash tools/diff-image.sh <原Image> <修复Image> [上下文字节数]"
  exit 1
fi
command -v python3 >/dev/null 2>&1 || { echo "需要 python3"; exit 1; }
python3 - "$A" "$B" "$CTX" <<'PY'
import sys
pa, pb, ctx = sys.argv[1], sys.argv[2], int(sys.argv[3])
a = open(pa, 'rb').read()
b = open(pb, 'rb').read()
print(f"原 : {pa}  {len(a)} 字节")
print(f"新 : {pb}  {len(b)} 字节")
if len(a) != len(b):
    print("⚠️ 两个 Image 长度不同，只比较前 min(长度) 段")
n = min(len(a), len(b))
diffs = [i for i in range(n) if a[i] != b[i]]
print(f"差异字节数：{len(diffs)}（显示前 40 处）")
def show(buf, lo, hi):
    return ''.join(chr(c) if 32 <= c < 127 else '.' for c in buf[lo:hi])
MAX = 40
for i in diffs[:MAX]:
    lo, hi = max(0, i - ctx), min(n, i + ctx)
    ca = chr(a[i]) if 32 <= a[i] < 127 else '.'
    cb = chr(b[i]) if 32 <= b[i] < 127 else '.'
    print()
    print(f"偏移 0x{i:08x}（十进制 {i}）：{a[i]:02x} '{ca}'  →  {b[i]:02x} '{cb}'")
    print(f"  原: {show(a, lo, hi)}")
    print(f"  新: {show(b, lo, hi)}")
    # 打印该位置所在的可打印字符串（前后各取 96 字节里最长的一段）
    def strings_around(buf):
        lo2, hi2 = max(0, i - 96), min(n, i + 96)
        seg = buf[lo2:hi2]
        out, cur = [], []
        for c in seg:
            if 32 <= c < 127:
                cur.append(chr(c))
            else:
                if len(cur) >= 4:
                    out.append(''.join(cur))
                cur = []
        if len(cur) >= 4:
            out.append(''.join(cur))
        return out
    sa, sb = strings_around(a), strings_around(b)
    if sa or sb:
        print(f"  附近字符串(原): {sa}")
        print(f"  附近字符串(新): {sb}")
if len(diffs) > MAX:
    print(f"\n……还有 {len(diffs) - MAX} 处差异未显示")
if not diffs:
    print("两个 Image 完全一致")
PY
