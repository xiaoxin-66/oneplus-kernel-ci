#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""按原厂厂商模块自己的 __versions 全量对齐 Image 里的 __kcrctab 槽位。

为什么要有这个：
    原厂 oplus_bsp_sched_ext.ko（Ace 5）的 __versions 有 127 条 CRC。自编译内核的
    genksyms 结果只要有一条对不上，模块就会 "disagrees about version of symbol X"
    直接拒载 —— 而且拒载是静默的：手机照常开机，只是风驰没了。
    以前只写死改 4 个槽（__scx_ops_enabled / non_ext_task / iso_masks / ext_module_loaded），
    其余 123 条靠「同源同配置」自然一致。这个脚本改成「模块要什么就写什么」：
    读 .ko 的 __versions，逐条把期望 CRC 写进镜像对应 __kcrctab 槽位，一条不漏。

    仍然保留 modversions 全局校验（不像 VENDOR_ABI_BYPASS=1 那样把 check_version 恒返回 0），
    所以不会把 ABI 真不匹配的其它模块一起放进来（那条路实测 5 秒黑屏）。

用法：
    python3 tools/patch_crc_all.py --ko vendor-modules/oplus_bsp_sched_ext.ko \\
        --vmlinux out/vmlinux [--image AnyKernel3/Image ...] [--dry-run]
    python3 tools/patch_crc_all.py --dump-versions vendor-modules/oplus_bsp_sched_ext.versions.txt
    python3 tools/patch_crc_all.py --selftest

结构体（6.1 arm64，已验证本仓库那份 ko：__versions 8128 字节 / 127 条 / 每条 64 字节）：
    struct modversion_info { unsigned long crc; char name[MODULE_NAME_LEN]; };  // 8 + 56
"""

import argparse
import os
import re
import struct
import sys

ELF_MAGIC = b"\x7fELF"
IMAGE_MAGIC_OFF = 0x38
IMAGE_MAGIC = b"ARM\x64"
ENTRY_SIZE = 64
NAME_LEN = 56

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
DEFAULT_KO = os.path.join(REPO, "vendor-modules", "oplus_bsp_sched_ext.ko")

DEFAULT_IMAGES = [
    "AnyKernel3/Image",
    "kernel_workspace/kernel_platform/out/Final-Image-Find/Image",
    "kernel_workspace/kernel_platform/common/out/arch/arm64/boot/Image",
    "kernel_workspace/kernel_platform/out/arch/arm64/boot/Image",
    "out/arch/arm64/boot/Image",
    "Image",
]
DEFAULT_VMLINUX = [
    "vmlinux",
    "out/vmlinux",
    "kernel_workspace/kernel_platform/common/out/vmlinux",
    "kernel_workspace/kernel_platform/out/vmlinux",
]


# ---------------------------------------------------------------- ELF
def sections(data):
    if data[:4] != ELF_MAGIC:
        raise ValueError("not an ELF file")
    if data[4] != 2 or data[5] != 1:
        raise ValueError("expected ELF64 little-endian")
    e_shoff = struct.unpack_from("<Q", data, 0x28)[0]
    entsize, shnum, shstrndx = struct.unpack_from("<HHH", data, 0x3A)
    out = []
    for i in range(shnum):
        f = struct.unpack_from("<IIQQQQIIQQ", data, e_shoff + i * entsize)
        out.append({
            "name_off": f[0], "type": f[1], "flags": f[2], "addr": f[3],
            "offset": f[4], "size": f[5], "link": f[6], "entsize": f[9],
        })
    if shstrndx < len(out):
        strtab = out[shstrndx]
        for s in out:
            a = strtab["offset"] + s["name_off"]
            b = data.find(b"\0", a)
            s["name"] = data[a:b].decode("utf-8", "replace") if b > 0 else ""
    else:
        for s in out:
            s["name"] = ""
    return out


def read_symbols(path):
    """{symbol: value}，取 SHT_SYMTAB；.ko 与 vmlinux 通用"""
    with open(path, "rb") as f:
        data = f.read()
    secs = sections(data)
    syms = {}
    for sec in secs:
        if sec["type"] != 2 or sec["entsize"] < 24:
            continue
        if sec["link"] >= len(secs):
            continue
        strsec = secs[sec["link"]]
        so, sl = strsec["offset"], strsec["size"]
        for off in range(sec["offset"], sec["offset"] + sec["size"], sec["entsize"]):
            st_name, _info, _other, _shndx, st_value, _size = struct.unpack_from("<IBBHQQ", data, off)
            if not st_name:
                continue
            a = so + st_name
            b = data.find(b"\0", a, so + sl)
            if b < 0:
                b = so + sl
            syms[data[a:b].decode("utf-8", "replace")] = st_value
    return syms


# ---------------------------------------------------------------- __versions
def read_versions(ko_path):
    """[(name, crc)] —— 直接读 .ko 的 __versions 段"""
    with open(ko_path, "rb") as f:
        data = f.read()
    secs = sections(data)
    sec = [s for s in secs if s["name"] == "__versions"]
    if not sec:
        raise ValueError(f"{ko_path}: 没有 __versions 段（模块不是 modversions 编译的？）")
    sec = sec[0]
    if sec["size"] % ENTRY_SIZE:
        raise ValueError(f"{ko_path}: __versions 大小 {sec['size']} 不是 {ENTRY_SIZE} 的整数倍")
    out = []
    for i in range(sec["size"] // ENTRY_SIZE):
        off = sec["offset"] + i * ENTRY_SIZE
        crc = struct.unpack_from("<Q", data, off)[0] & 0xFFFFFFFF
        name = data[off + 8:off + 8 + NAME_LEN].split(b"\0")[0].decode("utf-8", "replace")
        if name:
            out.append((name, crc))
    return out


def _kver_from_tree(*roots):
    """尽力算出"本内核是哪个系统版本"：先读 kernel.release，再读 Makefile 的 VERSION/PATCHLEVEL/SUBLEVEL。"""
    import glob as _g
    files = []
    for r in roots:
        if not r:
            continue
        for rel in (
            "out/include/config/kernel.release",
            "common/out/include/config/kernel.release",
            "kernel_platform/common/out/include/config/kernel.release",
            "kernel_platform/out/include/config/kernel.release",
        ):
            files.append(os.path.join(r, rel))
    for f in files:
        try:
            txt = open(f, errors="replace").read().strip().splitlines()[0]
        except Exception:
            continue
        m = re.match(r"(\d+)\.(\d+)\.(\d+)", txt)
        if m:
            return "%s.%s.%s" % m.groups()
    mks = []
    for r in roots:
        if not r:
            continue
        for rel in ("Makefile", "common/Makefile", "kernel_platform/common/Makefile"):
            p = os.path.join(r, rel)
            if os.path.isfile(p):
                mks.append(p)
    for p in mks:
        try:
            txt = open(p, errors="replace").read(4000)
        except Exception:
            continue
        kv = {}
        for k in ("VERSION", "PATCHLEVEL", "SUBLEVEL"):
            m = re.search(r"^%s\s*=\s*(\d+)" % k, txt, re.M)
            if m:
                kv[k] = m.group(1)
        if len(kv) == 3:
            return "%s.%s.%s" % (kv["VERSION"], kv["PATCHLEVEL"], kv["SUBLEVEL"])
    return None


def discover(vdir, profile=None, kver=None, roots=(".",)):
    """挑出要用哪一档模块清单。

    布局两种都支持：
       vendor-modules/*.ko + *.versions.txt                     （平铺）
       vendor-modules/profiles/<kver>/*.ko + *.versions.txt     （按系统/内核版本分档）

    选档优先级：--profile → 本内核版本（Makefile / kernel.release 算出来的）→ 版本号最大的一档。
    旧系统和新系统版本的模块 ABI 不是一回事（同一符号 CRC 就可能不同，例如 walt_rq：
    6.1.141 是 f245cbc1、6.1.157 是 a9fadbdf），所以拿错档等于把错 CRC 写进内核。
    """
    import glob as _g
    base = vdir
    kver = kver or os.environ.get("KERNEL_VERSION", "") or _kver_from_tree(*roots)
    prof_root = os.path.join(vdir, "profiles")
    if os.path.isdir(prof_root):
        names = sorted(d for d in os.listdir(prof_root) if os.path.isdir(os.path.join(prof_root, d)))
        pick = None
        if profile and profile in names:
            pick = profile
            if kver and kver != profile:
                print(f"::warning title=模块分档::你指定了 profiles/{profile}，但本内核是 {kver}（跨系统版本）")
        elif kver and kver in names:
            pick = kver
        elif names:
            pick = names[-1]
            if kver:
                print(
                    f"::warning title=模块分档::本内核 {kver} 没有对应分档，回落到 profiles/{pick}；"
                    f"这是跨系统版本的 CRC 表（{pick} 的模块不属于 {kver} 内核），写进内核会让本系统版本的模块加载失败"
                )
        if pick:
            base = os.path.join(prof_root, pick)
            print(f"模块分档：profiles/{pick}（本内核 {kver or '未知'}）")
    kos = sorted(_g.glob(os.path.join(base, "*.ko")))
    lists = sorted(_g.glob(os.path.join(base, "*.versions.txt")))
    if not kos and not lists and base != vdir:
        kos = sorted(_g.glob(os.path.join(vdir, "*.ko")))
        lists = sorted(_g.glob(os.path.join(vdir, "*.versions.txt")))
    return kos, lists


def read_list(path):
    out = []
    with open(path, "r", encoding="utf-8", errors="replace") as f:
        for line in f:
            line = line.rstrip("\n")
            if "\t" not in line:
                continue
            a, b = line.split("\t", 1)
            try:
                out.append((b.strip(), int(a, 16) & 0xFFFFFFFF))
            except ValueError:
                continue
    return out


def read_symvers(path):
    crcs = {}
    if not os.path.isfile(path):
        return crcs
    with open(path, "r", encoding="utf-8", errors="replace") as f:
        for line in f:
            parts = line.rstrip("\n").split("\t")
            if len(parts) < 2:
                continue
            try:
                crcs[parts[1]] = int(parts[0], 16) & 0xFFFFFFFF
            except ValueError:
                continue
    return crcs


# ---------------------------------------------------------------- Image
def patch_image(path, offsets, expected, current, dry_run=False):
    """offsets/expected/current 都是 {sym: value}；返回 (patched, skipped)"""
    with open(path, "r+b") as f:
        f.seek(IMAGE_MAGIC_OFF)
        magic = f.read(4)
        if magic != IMAGE_MAGIC:
            print(f"  ✗ {path}: 不是 arm64 Image（0x38 处是 {magic!r}）")
            return 0, 0
        size = os.fstat(f.fileno()).st_size
        patched = skipped = 0
        for name, off in offsets.items():
            want = expected[name]
            if off < 0 or off + 4 > size:
                print(f"  ✗ {name}: 槽位偏移 {off:#x} 越界，跳过")
                skipped += 1
                continue
            f.seek(off)
            val = struct.unpack("<I", f.read(4))[0]
            if val == want:
                patched += 1
                print(f"  = {name:28s} 已是 {want:08x}")
                continue
            old = current.get(name)
            if old is not None and val != old:
                # 槽位既不是期望值、也不是本内核的 genksyms 值 —— 不是我们编出来的镜像
                print(f"  ✗ {name:28s} 槽位 {val:08x} 既不是期望 {want:08x} 也不是本内核 {old:08x}，拒绝改写")
                skipped += 1
                continue
            print(f"  + {name:28s} {val:08x} -> {want:08x} @ {off:#x}")
            if not dry_run:
                f.seek(off)
                f.write(struct.pack("<I", want))
            patched += 1
        return patched, skipped


def find_one(explicit, candidates, kind):
    for p in explicit:
        if os.path.isfile(p):
            return p
        if os.path.isdir(p) and os.path.isfile(os.path.join(p, kind)):
            return os.path.join(p, kind)
    for p in candidates:
        if os.path.isfile(p):
            return p
    return None


# ---------------------------------------------------------------- 自检
def selftest():
    ok = True
    kos, _lists = discover(os.path.dirname(DEFAULT_KO))
    ko = next((k for k in kos if k.endswith("oplus_bsp_sched_ext.ko")), None)
    if not ko:
        print("SELFTEST FAIL: 仓库里没有 oplus_bsp_sched_ext.ko（平铺或 profiles/ 下都没有）")
        return 1
    vers = read_versions(ko)
    print(f"[1] 解析 {os.path.basename(ko)}: {len(vers)} 条 __versions")
    if len(vers) != 127:
        print(f"    ✗ 期望 127 条，实际 {len(vers)}")
        ok = False
    d = dict(vers)
    for name, want in (("__scx_ops_enabled", 0x85F027AB), ("non_ext_task", 0xFD0701E9),
                       ("iso_masks", 0xCB6A4C44), ("ext_module_loaded", 0x2D91F265),
                       ("module_layout", 0xEA759D7F)):
        if d.get(name) != want:
            print(f"    ✗ {name}: {d.get(name)!s:>10} != {want:08x}")
            ok = False
    print("[2] 已知 5 条 CRC 与历史上写死的 4 条 + module_layout 一致" if ok else "[2] CRC 校验失败")

    # [3] Image 改写路径：造一个 8KB 的假 Image，槽位里放本内核的旧值
    import tempfile
    buf = bytearray(8192)
    buf[IMAGE_MAGIC_OFF:IMAGE_MAGIC_OFF + 4] = IMAGE_MAGIC
    offsets = {"__scx_ops_enabled": 0x100, "module_layout": 0x200, "absent_sym": 0x9000}
    current = {"__scx_ops_enabled": 0x11111111, "module_layout": 0x22222222}
    expected = {"__scx_ops_enabled": 0x85F027AB, "module_layout": 0xEA759D7F, "absent_sym": 0x33333333}
    struct.pack_into("<I", buf, 0x100, 0x11111111)
    struct.pack_into("<I", buf, 0x200, 0x22222222)
    with tempfile.NamedTemporaryFile(suffix=".img", delete=False) as t:
        t.write(bytes(buf))
        tmp = t.name
    patched, skipped = patch_image(tmp, offsets, expected, current, dry_run=False)
    got = open(tmp, "rb").read()
    v1 = struct.unpack_from("<I", got, 0x100)[0]
    v2 = struct.unpack_from("<I", got, 0x200)[0]
    print(f"[3] 假 Image: patched={patched} skipped={skipped} 槽值 {v1:08x}/{v2:08x}")
    if v1 != 0x85F027AB or v2 != 0xEA759D7F or skipped != 1:
        print("    ✗ Image 改写或越界保护不符合预期")
        ok = False
    # [4] 幂等：再跑一遍不该改任何值
    patched2, skipped2 = patch_image(tmp, offsets, expected, current, dry_run=False)
    got2 = open(tmp, "rb").read()
    if got2 != got or patched2 != 2:
        print(f"    ✗ 第二次执行不幂等（patched={patched2}）")
        ok = False
    else:
        print("[4] 幂等：第二次执行不再改动字节")
    os.unlink(tmp)
    print("SELFTEST OK" if ok else "SELFTEST FAIL")
    return 0 if ok else 1


# ---------------------------------------------------------------- main
def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--ko", action="append", default=[], help="可重复；默认取 vendor-modules/*.ko 全部")
    ap.add_argument("--list", action="append", default=[], help="可重复：name<TAB>crc 清单（默认取 vendor-modules 下的 *.versions.txt）")
    ap.add_argument("--profile", default=os.environ.get("MODULE_PROFILE", "") or None, help="profiles/<kver> 分档名；默认按本内核版本自动挑")
    ap.add_argument("--kver", default="", help="本内核的系统版本（X.Y.Z）；不填则从 Makefile / kernel.release 读")
    ap.add_argument("--vmlinux", action="append", default=[])
    ap.add_argument("--symvers", default=None)
    ap.add_argument("--image", action="append", default=[])
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--dump-versions", default=None, help="把模块的 __versions 导出成 name<TAB>crc 清单")
    ap.add_argument("--selftest", action="store_true")
    a = ap.parse_args()

    if a.selftest:
        return selftest()

    vdir = os.path.dirname(DEFAULT_KO)

    def _discover(ext):
        if not os.path.isdir(vdir):
            return []
        return sorted(os.path.join(vdir, n) for n in os.listdir(vdir) if n.endswith(ext))

    auto_ko, auto_lists = discover(vdir, a.profile, a.kver or None)
    ko_files = [k for k in (a.ko or auto_ko) if os.path.isfile(k)]
    list_files = [k for k in (a.list or auto_lists) if os.path.isfile(k)]
    if not ko_files and not list_files:
        print("::warning title=CRC 全量对齐::vendor-modules/ 下既没有 .ko 也没有 .versions.txt，跳过（回落到 4 槽定向修补）")
        return 0

    vers = []
    for ko in ko_files:
        v = read_versions(ko)
        print(f"模块 {os.path.basename(ko)}：{len(v)} 条 __versions")
        if a.dump_versions:
            out = os.path.basename(ko)[:-3] + ".versions.txt"
            with open(os.path.join(os.path.dirname(a.dump_versions) or ".", out), "w", encoding="utf-8") as f:
                for name, crc in v:
                    f.write("%08x\t%s\n" % (crc, name))
            print(f"  已导出清单：{out}")
        vers.extend(v)

    for lst in list_files:
        v = read_list(lst)
        print(f"清单 {os.path.basename(lst)}：{len(v)} 条")
        vers.extend(v)

    if a.dump_versions:
        return 0

    # 去重；同名不同 CRC 说明两份来源不是同一次编译，保留先出现的并告警
    merged, conflicts = [], []
    seen = {}
    for name, crc in vers:
        if name in seen:
            if seen[name] != crc:
                conflicts.append((name, seen[name], crc))
            continue
        seen[name] = crc
        merged.append((name, crc))
    vers = merged
    print(f"合并后需要对齐 {len(vers)} 条（%d 个 .ko + %d 个清单）" % (len(ko_files), len(list_files)))
    if conflicts:
        print(f"::warning title=CRC 全量对齐::有 {len(conflicts)} 个符号在不同来源里 CRC 不一致，保留先出现的")
        for n, a1, b1 in conflicts[:10]:
            print(f"  ! {n}: {a1:08x} vs {b1:08x}")

    vmlinux = find_one(a.vmlinux, DEFAULT_VMLINUX, "vmlinux")
    if not vmlinux:
        print("::warning title=CRC 全量对齐::找不到 vmlinux，跳过（改用 4 槽定向修补）")
        return 0
    syms = read_symbols(vmlinux)
    if "_text" not in syms:
        print(f"::error title=CRC 全量对齐::{vmlinux} 里没有 _text，无法换算偏移")
        return 3
    base = syms["_text"]
    symvers = read_symvers(a.symvers or os.path.join(os.path.dirname(os.path.abspath(vmlinux)), "vmlinux.symvers"))

    offsets, expected, current, missing = {}, {}, {}, []
    for name, crc in vers:
        k = "__crc_" + name
        if k not in syms:
            missing.append(name)
            continue
        offsets[name] = syms[k] - base
        expected[name] = crc
        if name in symvers:
            current[name] = symvers[name]

    print(f"vmlinux：{vmlinux}（_text={base:#x}）")
    print(f"可对齐 {len(offsets)} 条；本内核未导出 {len(missing)} 条")
    if missing:
        print("  未导出清单（这些要靠符号壳或隔壁模块提供，不在 CRC 修补范围）：")
        for n in missing:
            print("   - " + n)

    images = [p for p in a.image if os.path.isfile(p)] or [p for p in DEFAULT_IMAGES if os.path.isfile(p)]
    if not images:
        print("::warning title=CRC 全量对齐::找不到 Image，跳过")
        return 0

    total_patched = total_skipped = 0
    for img in images:
        print(f"改写 {img} ...")
        p, s = patch_image(img, offsets, expected, current, a.dry_run)
        print(f"  {img}: 对齐 {p} 条，跳过 {s} 条")
        total_patched += p
        total_skipped += s

    print(f"汇总：对齐 {total_patched} 条，跳过 {total_skipped} 条")
    if total_skipped:
        print("::warning title=CRC 全量对齐::有槽位没能改写，模块可能仍会 disagrees about version，见上面的 ✗ 行")
    return 0


if __name__ == "__main__":
    sys.exit(main())
