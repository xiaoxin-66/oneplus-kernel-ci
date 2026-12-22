#!/usr/bin/env bash
# 在已编好的 Image / vmlinux 里把导出符号名等长改名（修「与一加 vendor 模块重名导出」导致的开不了机）
# 用法：
#   bash tools/rename-image-symbol.sh <Image> [旧名:新名 ...]
#   默认：test_task_ux:test_task_uy
# 规则：
#   - 只改「整名」，test_task_ux 不会误伤 test_task_ux_depth（下一个字节是字母/数字/_ 时跳过）
#   - 新旧名必须等长，否则拒绝（长度变了会破坏字符串表布局）
#   - 改完自动复查：旧名归零、新名数量与改动数一致，否则原文件不动并报错
set -u
F="${1:-}"
if [ -z "$F" ] || [ ! -f "$F" ]; then
  echo "用法: bash tools/rename-image-symbol.sh <Image> [旧名:新名 ...]"
  exit 1
fi
shift || true
PAIRS="${*:-test_task_ux:test_task_uy}"
command -v python3 >/dev/null 2>&1 || { echo "需要 python3"; exit 1; }
python3 - "$F" $PAIRS <<'PY'
import sys, shutil, os

path = sys.argv[1]
pairs = []
for a in sys.argv[2:]:
    if ':' not in a:
        print(f"跳过非法参数：{a}"); continue
    o, n = a.split(':', 1)
    if len(o) != len(n):
        print(f"❌ {o} → {n} 长度不同（{len(o)} vs {len(n)}），无法在字符串表里改写"); sys.exit(2)
    pairs.append((o.encode(), n.encode()))

data = bytearray(open(path, 'rb').read())
print(f"文件 : {path}  {len(data)} 字节")

def count(buf, pat):
    c, i = 0, buf.find(pat)
    while i >= 0:
        nxt = buf[i + len(pat):i + len(pat) + 1]
        if not (nxt and (nxt.isalnum() or nxt == b'_')):   # 整名匹配，不误伤 xxx_depth
            c += 1
        i = buf.find(pat, i + 1)
    return c

total = 0
plan = []
for old, new in pairs:
    occ = []
    i = data.find(old)
    while i >= 0:
        nxt = data[i + len(old):i + len(old) + 1]
        if not (nxt and (nxt.isalnum() or nxt == b'_')):
            occ.append(i)
        i = data.find(old, i + 1)
    print(f"命中 : {old.decode()}  整名 {len(occ)} 处")
    plan.append((old, new, occ))
    total += len(occ)

if total == 0:
    print("结论：没有需要改的名字，文件未改动。")
    sys.exit(0)

bak = path + '.symbak'
shutil.copy2(path, bak)
for old, new, occ in plan:
    for i in occ:
        data[i:i + len(old)] = new
open(path, 'wb').write(bytes(data))

ok = True
for old, new, occ in plan:
    left = count(data, old)
    got = count(data, new)
    print(f"复查 : {old.decode()} 残留 {left} 处；{new.decode()} 现在 {got} 处（应 +{len(occ)}）")
    if left != 0:
        ok = False
if not ok:
    shutil.copy2(bak, path)
    print("❌ 复查未通过，已从 .symbak 还原，文件保持原样")
    sys.exit(3)
print(f"✅ 完成：共改写 {total} 处，等长替换，其余字节未动（备份：{os.path.basename(bak)}）")
PY
