#!/usr/bin/env bash
# 扫描内核产物里是否存在「与一加 vendor_dlkm 模块同名」的符号，并判断它是被导出还是仅被引用
# 用法：
#   bash tools/scan-image-symbols.sh <Image 或 vmlinux> [符号名...]
# 默认符号：test_task_ux test_task_ux_depth
# 说明：
#   - vmlinux（ELF）能给出准确判定：字符串是否落在 __ksymtab_strings 且被 __ksymtab 条目指向 → 该符号被试导出
#   - Image（裸二进制）只能数出现次数和打印上下文，判不出导出关系；有条件请对 vmlinux 跑同一脚本
set -u
F="${1:-}"
if [ -z "$F" ] || [ ! -f "$F" ]; then
  echo "用法: bash tools/scan-image-symbols.sh <Image 或 vmlinux> [符号名...]"
  exit 1
fi
shift || true
NAMES="${*:-test_task_ux test_task_ux_depth}"
command -v python3 >/dev/null 2>&1 || { echo "需要 python3"; exit 1; }
python3 - "$F" $NAMES <<'PY'
import sys, struct

path = sys.argv[1]
names = sys.argv[2:]
data = open(path, 'rb').read()
print(f"文件 : {path}  {len(data)} 字节")

is_elf = data[:4] == b'\x7fELF'
sections = {}   # name -> (addr, size, offset)
exports = set() # 被试导出的符号名

def cstr(buf, off):
    end = buf.find(b'\0', off)
    if end < 0:
        end = min(len(buf), off + 128)
    return buf[off:end].decode('latin-1', 'replace')

if is_elf and data[4] == 2 and data[5] == 1:  # ELF64 LE
    try:
        e_shoff = struct.unpack_from('<Q', data, 0x28)[0]
        e_shentsize, e_shnum, e_shstrndx = struct.unpack_from('<HHH', data, 0x3a)
        shstr = struct.unpack_from('<IIQQQQIIQQ', data, e_shoff + e_shstrndx * e_shentsize)
        shstr_off, shstr_size = shstr[4], shstr[5]
        raw = []
        for i in range(e_shnum):
            sh = struct.unpack_from('<IIQQQQIIQQ', data, e_shoff + i * e_shentsize)
            nm = cstr(data, shstr_off + sh[0]) if sh[0] < shstr_size else ''
            raw.append((nm, sh))
            sections[nm] = (sh[3], sh[5], sh[4])  # addr, size, offset
        print(f"ELF  : 识别为 ELF64，共 {len(sections)} 个段")
        # 解析 ksymtab：CONFIG_HAVE_ARCH_PREL32_RELOCATIONS 下每条 12 字节（3 个 int32 相对偏移）
        strk = [k for k in sections if 'ksymtab_strings' in k]
        tabk = [k for k in sections if k.startswith('__ksymtab') or k.startswith('.ksymtab') or k.startswith('___ksymtab')]
        if strk and tabk:
            saddr, ssize, soff = sections[strk[0]]
            sblob = data[soff:soff + ssize]
            for tk in tabk:
                taddr, tsize, toff = sections[tk]
                n = tsize // 12
                for i in range(n):
                    base = toff + i * 12
                    if base + 12 > len(data):
                        break
                    name_rel = struct.unpack_from('<i', data, base + 4)[0]
                    field_addr = taddr + i * 12 + 4          # name_offset 字段自身的地址
                    name_addr = field_addr + name_rel        # 相对偏移解出字符串地址
                    off_in_str = name_addr - saddr
                    if 0 <= off_in_str < ssize:
                        exports.add(cstr(sblob, off_in_str))
            print(f"导出 : 解析到 {len(exports)} 个导出符号名（{strk[0]} + {len(tabk)} 个 ksymtab 段）")
        else:
            print("导出 : 未找到 ksymtab 段，退化为纯字符串扫描")
    except Exception as e:
        print(f"⚠️ ELF 解析失败（{e}），退化为纯字符串扫描")

bad = 0
print()
print(f"{'符号':<22}{'出现次数':<10}{'导出?':<8}判定")
print('-' * 78)
for nm in names:
    b = nm.encode()
    occ = []
    i = data.find(b)
    while i >= 0:
        occ.append(i)
        i = data.find(b, i + 1)
    if not occ:
        verdict = '✅ 不含该符号'
        exp = '-'
    else:
        exp = '是' if nm in exports else ('未知' if not is_elf else '否（仅字符串/引用）')
        verdict = ('⚠️ 被内核导出，与同名 vendor 模块共存即重复导出' if exp == '是'
                   else '⚠️ 出现但未见导出条目（多为了声明/日志/调用点）')
        bad += 1
    print(f"{nm:<22}{len(occ):<10}{exp:<8}{verdict}")
    for o in occ[:6]:
        lo, hi = max(0, o - 24), min(len(data), o + len(b) + 24)
        ctx = ''.join(chr(c) if 32 <= c < 127 else '.' for c in data[lo:hi])
        print(f"    偏移 0x{o:08x}  …{ctx}…")
    if len(occ) > 6:
        print(f"    …… 还有 {len(occ)-6} 处")

print()
if bad == 0:
    print("结论：该产物里没有这些符号，不存在与 vendor 模块重名导出的问题。")
else:
    print("结论：产物里出现上述符号。若是 ELF 且判定为「被内核导出」，才真正会触发 exports duplicate symbol；")
    print("      若只有字符串/声明，则不会撞名，不要为此改字节。")
PY
