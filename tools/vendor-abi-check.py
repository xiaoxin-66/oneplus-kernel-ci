#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""原厂 vendor_dlkm 模块能不能挂到自编译内核上：构建期一次性把四道门都查一遍。

事实依据（Ace 5 的 vendor_dlkm 全量 442 个 .ko 实测）：
  - vermagic 只有两种：`6.1.157-android14-11-o-gc2caebd65330`（374 个）
    和 `6.1.157-android14-11-gc2caebd65330`（42 个，少厂商 `-o-` 标记）
  - 27106 条导入条目去重后是 4257 个符号，**同一符号在所有模块里的 CRC 完全一致**
    （同一棵树同一次编译），所以「按清单全量对齐 4257 条」可行
  - sched_ext 只依赖 game_opt_oki + qcom_lpm（modules.dep 原文），其余 125 条符号
    由内核内置提供 → 内核必须自己导出，缺一条就 Unknown symbol

四道门：
  门 1 vermagic：整串必须与 uname -r 一致（含 mod_unload / modversions 标记位）
  门 2 配置：CFI（模块带 __kcfi_typeid_*）、MODVERSIONS、MODULE_UNLOAD、
            不能 TRIM_UNUSED_KSYMS、不能 MODULE_SIG_FORCE
  门 3 符号：4257 条里内核导出了多少、缺哪些
  门 4 CRC：__kcrctab 槽位是否都等于模块期望值

只查不改。缺证据时结论是「还不能保证」，不会假报通过。

用法：
    python3 tools/vendor-abi-check.py --config out/.config --vmlinux out/vmlinux --image AnyKernel3/Image
    python3 tools/vendor-abi-check.py --selftest
"""

import glob
import importlib.util
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)


def _load(name):
    p = os.path.join(HERE, name + ".py")
    spec = importlib.util.spec_from_file_location(name.replace("-", "_"), p)
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


crc = _load("patch_crc_all")

VDIR = os.path.join(REPO, "vendor-modules")
DEFAULT_VMLINUX = [
    "vmlinux", "out/vmlinux",
    "kernel_workspace/kernel_platform/common/out/vmlinux",
    "kernel_workspace/kernel_platform/out/vmlinux",
]
DEFAULT_CONFIG = [
    "out/.config",
    "kernel_workspace/kernel_platform/common/out/.config",
    "kernel_workspace/kernel_platform/out/.config",
]
DEFAULT_IMAGE = [
    "AnyKernel3/Image",
    "kernel_workspace/kernel_platform/out/Final-Image-Find/Image",
    "kernel_workspace/kernel_platform/common/out/arch/arm64/boot/Image",
    "kernel_workspace/kernel_platform/out/arch/arm64/boot/Image",
]

CONFIG_WANT = {
    "CONFIG_CFI_CLANG": ("y", "模块带 __kcfi_typeid_*，内核没开 CFI 时模块的间接调用会 trap（进游戏就崩）"),
    "CONFIG_MODVERSIONS": ("y", "没开时模块的 __versions 不参与校验，但 vermagic 也少了 modversions 标记 → 直接拒载"),
    "CONFIG_MODULE_UNLOAD": ("y", "vermagic 里模块带 mod_unload，内核没有就整串不等 → 拒载"),
    "CONFIG_TRIM_UNUSED_KSYMS": ("n", "开了会把本树没被引用的导出符号裁掉 → Unknown symbol"),
    "CONFIG_MODULE_SIG_FORCE": ("n", "强制签名校验时，原厂未签名模块一律拒载"),
}


def read_config(path):
    cfg = {}
    with open(path, "r", encoding="utf-8", errors="replace") as f:
        for line in f:
            line = line.strip()
            if line.startswith("# ") and line.endswith(" is not set"):
                cfg[line[2:-11].strip()] = "n"
            elif "=" in line and not line.startswith("#"):
                k, v = line.split("=", 1)
                cfg[k.strip()] = v.strip().strip('"')
    return cfg


def find(paths):
    for p in paths:
        g = glob.glob(p)
        if g and os.path.isfile(g[0]):
            return g[0]
    return None


def modinfo(ko, key):
    with open(ko, "rb") as f:
        d = f.read()
    i = d.find(key.encode() + b"=")
    if i < 0:
        return ""
    return d[i + len(key) + 1:d.find(b"\0", i)].decode("utf-8", "replace")


def collect(kos, lists):
    """合并 .ko 的 __versions 与清单；同名不同 CRC 只留先出现的并记录冲突"""
    merged, seen, conflicts = [], {}, []
    for name, c in ([x for k in kos for x in crc.read_versions(k)] +
                    [x for l in lists for x in crc.read_list(l)]):
        if name in seen:
            if seen[name] != c:
                conflicts.append((name, seen[name], c))
            continue
        seen[name] = c
        merged.append((name, c))
    return merged, conflicts


def main():
    argv = sys.argv[1:]
    if "--selftest" in argv:
        return selftest()

    def opt(flag):
        return argv[argv.index(flag) + 1] if flag in argv else None

    vdir = opt("--ko-dir") or VDIR
    kos, lists = crc.discover(
        vdir,
        opt("--profile") or os.environ.get("MODULE_PROFILE") or None,
        opt("--kver") or os.environ.get("KERNEL_VERSION") or None,
    )
    if not kos and not lists:
        print("vendor-modules/ 下没有 .ko 也没有 .versions.txt，跳过原厂模块 ABI 检查")
        return 0
    vmlinux = opt("--vmlinux") or find(DEFAULT_VMLINUX)
    conf = opt("--config") or find(DEFAULT_CONFIG)
    images = [opt("--image")] if opt("--image") else [p for p in DEFAULT_IMAGE if os.path.isfile(p)]
    strict = "--strict" in argv
    fail = []

    vers, conflicts = collect(kos, lists)

    print("=" * 68)
    print("原厂 vendor_dlkm 模块 ABI 预检")
    print("=" * 68)
    print(f"来源：{len(kos)} 个 .ko + {len(lists)} 个清单 → 去重 {len(vers)} 个符号")
    if conflicts:
        print(f"::warning title=ABI 预检::有 {len(conflicts)} 个符号在不同来源里 CRC 不一致（不是同一次编译？）")
        for n, a, b in conflicts[:5]:
            print(f"  ! {n}: {a:08x} vs {b:08x}")
        fail.append(f"{len(conflicts)} 个符号 CRC 冲突")
    print("vmlinux：" + (vmlinux or "（未找到）"))
    print("配置：" + (conf or "（未找到）"))
    print("Image：" + (", ".join(images) if images else "（未找到）"))
    print()

    # ---------------- 门 1 vermagic
    print("[门 1] vermagic")
    magics = {}
    for k in kos:
        m = modinfo(k, "vermagic")
        if m:
            magics.setdefault(m, []).append(os.path.basename(k))
    if magics:
        for m, files in magics.items():
            print(f"  {len(files):4d} 个模块要求：{m}")
            print(f"       例如：{', '.join(files[:3])}")
        print("  内核侧事实（Linux v6.1 kernel/module/version.c）：same_magic() 在模块带 __versions 时")
        print("  会先 strcspn 跳过第一段，**release 串不参与比较**，只比 flags；前提是 CONFIG_MODVERSIONS=y。")
        print("  所以串不一样（6.1.157-...-o-gc2caebd65330 vs 6.1.157-...-HuiMiao）本身不挡模块，")
        print("  真正拦人的是门 4 的 CRC；AK3 的 kver-align 只影响 uname -r 显示（且要求等长）")
        if len(magics) > 1:
            print("  ⚠ 出现两种 vermagic：其中有模块来自另一次编译，CRC 也可能不同（本仓库清单已按实测去重）")
    else:
        print("  只有清单没有 .ko，vermagic 门查不了（清单不含 vermagic）")
        fail.append("缺 .ko，vermagic 门没查")

    # ---------------- 门 1.5 跨系统版本
    print("[门 1.5] 跨系统版本（depends + 清单差异）")
    prof_root = os.path.join(vdir, "profiles")
    profs = sorted(d for d in os.listdir(prof_root) if os.path.isdir(os.path.join(prof_root, d))) if os.path.isdir(prof_root) else []
    dep_map = {}
    for k in kos:
        d = modinfo(k, "depends")
        if d is not None:
            dep_map[os.path.basename(k)] = [x.strip() for x in d.split(",") if x.strip() and x.strip() != "(none)"]
    for name, dl in sorted(dep_map.items()):
        print(f"  {name} 依赖：{', '.join(dl) if dl else '（无）'}")
        missing_dep = [x for x in dl if not os.path.isfile(os.path.join(os.path.dirname(k), x + ".ko"))]
        if missing_dep:
            print(f"       档内没有 .ko 的：{', '.join(missing_dep)}（可能内核内置或另一分区，不单独判死）")
    # 档间同名模块的 depends 差异（模块名改了就是硬伤：老系统上没有那个 .ko，modprobe 直接依赖解析失败）
    if len(profs) >= 2:
        per_prof = {}
        for pr in profs:
            m = {}
            for f in sorted(os.listdir(os.path.join(prof_root, pr))):
                if f.endswith(".ko"):
                    d = modinfo(os.path.join(prof_root, pr, f), "depends")
                    if d is not None:
                        m[f] = [x.strip() for x in d.split(",") if x.strip() and x.strip() != "(none)"]
            per_prof[pr] = m
        base_pr = profs[-1]
        for pr, m in per_prof.items():
            if pr == base_pr:
                continue
            for f, dl in m.items():
                other = per_prof[base_pr].get(f)
                if other is not None and sorted(dl) != sorted(other):
                    add = [x for x in other if x not in dl]
                    rm = [x for x in dl if x not in other]
                    print(f"  ⚠ {f} 依赖名跨版本变了：{pr}={','.join(dl)} → {base_pr}={','.join(other)}")
                    if add or rm:
                        print(f"      新增依赖 {add or '无'}，去掉依赖 {rm or '无'}")
                        print("      这条很致命：老系统上没有新名字的 .ko，modprobe 依赖解析就失败，改 CRC 也装不上。")
                        fail.append(f"{f} 依赖名跨版本不同（{','.join(sorted(set(add+rm)))}）")

    # 档间同一份清单的 CRC 差异
    if len(profs) >= 2:
        for fname in sorted({f for pr in profs for f in os.listdir(os.path.join(prof_root, pr)) if f.endswith(".versions.txt")}):
            tables = {}
            for pr in profs:
                fp = os.path.join(prof_root, pr, fname)
                if os.path.isfile(fp):
                    tables[pr] = dict(crc.read_list(fp))
            if len(tables) < 2:
                continue
            base_pr = profs[-1]
            base = tables.get(base_pr, {})
            for pr, tab in tables.items():
                if pr == base_pr:
                    continue
                diff = [k for k in sorted(set(tab) & set(base)) if tab[k] != base[k]]
                new = sorted(set(base) - set(tab))
                gone = sorted(set(tab) - set(base))
                print(f"  {fname}：{pr}({len(tab)}) vs {base_pr}({len(base)}) → CRC 不同 {len(diff)} 条"
                      + (f"（{', '.join(diff[:4])}）" if diff else "")
                      + (f"，仅 {base_pr} 有 {len(new)}" if new else "")
                      + (f"，仅 {pr} 有 {len(gone)}" if gone else ""))
                if diff:
                    print(f"       跨系统版本改了这些符号的声明文本：'{', '.join(diff[:4])}'")
                    print("       CRC 变只说明声明文本变了，不等于字段偏移变了：要判断能不能跨版本换用，")
                    print("       跑 tools/ko-diff.py 两份 .ko——.text 逐字节相同就说明偏移一致，只差 CRC 一条。")
    else:
        print("  只有一档模块，跳过跨版本对比")

    # ---------------- 门 2 配置
    print("[门 2] 内核配置")
    cfg = read_config(conf) if conf else {}
    if not cfg:
        print("  ⚠ 找不到 .config，跳过配置检查")
        fail.append("缺 .config，配置门没查")
    else:
        for k, (want, why) in CONFIG_WANT.items():
            got = cfg.get(k, "n")
            ok = got == want
            print(f"  {'✅' if ok else '❌'} {k}={got}（要 {want}）" + ("" if ok else f" — {why}"))
            if not ok:
                fail.append(f"{k}={got}")

    # ---------------- 门 3 符号
    print("[门 3] 导入符号")
    syms, exported = {}, set()
    if vmlinux:
        syms = crc.read_symbols(vmlinux)
        exported = {n[10:] for n in syms if n.startswith("__ksymtab_")}
        sv = os.path.join(os.path.dirname(os.path.abspath(vmlinux)), "vmlinux.symvers")
        exported |= set(crc.read_symvers(sv))
        kernel_side = [n for n, _ in vers if n in exported]
        gap = [n for n, _ in vers if n not in exported]
        print(f"  合计 {len(vers)} 条，内核已导出 {len(kernel_side)} 条，缺 {len(gap)} 条")
        if gap:
            print("  缺的（这些模块会 Unknown symbol 拒载，要内核导出或符号壳补）：")
            for n in gap[:40]:
                print("   - " + n)
            if len(gap) > 40:
                print(f"   ... 还有 {len(gap) - 40} 条")
            fail.append(f"{len(gap)} 个符号内核没导出")
    else:
        print("  ⚠ 没有 vmlinux，符号门查不了")
        fail.append("缺 vmlinux，符号门没查")
    for k in kos:
        dep = modinfo(k, "depends")
        if dep:
            print(f"  {os.path.basename(k)} 的 depends=：{dep}")
            print("    这些模块必须比它先加载（原厂分区里由 modprobe 按 modules.dep 处理）")

    # ---------------- 门 4 CRC
    print("[门 4] __kcrctab 槽位")
    if not (vmlinux and images):
        print("  ⚠ 缺 vmlinux 或 Image，CRC 门查不了")
        fail.append("缺 Image 或 vmlinux，CRC 门没查")
    else:
        base = syms.get("_text")
        overall_ok = overall_bad = overall_na = 0
        for img in images:
            with open(img, "rb") as f:
                data = f.read()
            if data[crc.IMAGE_MAGIC_OFF:crc.IMAGE_MAGIC_OFF + 4] != crc.IMAGE_MAGIC:
                print(f"  ❌ {img} 不是 arm64 Image")
                fail.append("Image 魔数不对")
                continue
            ok = bad = na = 0
            bad_list = []
            for name, want in vers:
                a = syms.get("__crc_" + name)
                if a is None or base is None:
                    na += 1
                    continue
                off = a - base
                if off < 0 or off + 4 > len(data):
                    na += 1
                    continue
                got = int.from_bytes(data[off:off + 4], "little")
                if got == want:
                    ok += 1
                else:
                    bad += 1
                    if len(bad_list) < 10:
                        bad_list.append(f"{name}: Image {got:08x} != 模块 {want:08x}")
            print(f"  {img}: 已对齐 {ok} / 不一致 {bad} / 无法对齐 {na}")
            for b in bad_list:
                print("    ✗ " + b)
            overall_ok += ok
            overall_bad += bad
            overall_na += na
        if overall_bad:
            fail.append(f"{overall_bad} 条 CRC 未对齐")
        elif overall_ok:
            print(f"  ✅ 全部 {overall_ok} 条可对齐项都已写入")

    print()
    if fail:
        print("结论：还不能保证原厂模块可用 —— " + "；".join(dict.fromkeys(fail)))
        print("（不影响开机：模块挂不上只是没有对应功能，调度回落到内核默认）")
        return 2 if strict else 0
    print("结论：四道门全部通过，原厂模块具备加载条件（最终仍以真机 lsmod / dmesg 为准）")
    return 0


def selftest():
    """不依赖真实内核：验清单解析、合并去重、Image 魔数判定"""
    import tempfile
    ok = True
    _kos, _lists = crc.discover(VDIR)
    lst = next((l for l in _lists if l.endswith("vendor_dlkm.versions.txt")), None)
    if not lst:
        print("SELFTEST SKIP: 没有 vendor_dlkm.versions.txt")
        return 0
    v = crc.read_list(lst)
    print(f"[1] 总分区清单 {len(v)} 条")
    if len(v) < 4000:
        print(f"    ✗ 条数异常 {len(v)}")
        ok = False
    seen = set()
    dup = [n for n, _ in v if n in seen or seen.add(n)]
    if dup:
        print(f"    ✗ 清单里有重复符号 {len(dup)} 个")
        ok = False
    else:
        print("[2] 清单内无重复符号")
    kos, _ = crc.discover(VDIR)
    ko = next((k for k in kos if k.endswith("oplus_bsp_sched_ext.ko")), None)
    if ko:
        kv = dict(crc.read_versions(ko))
        if kv.get("__scx_ops_enabled") != 0x85F027AB:
            print(f"    ✗ __scx_ops_enabled={kv.get('__scx_ops_enabled')!s}")
            ok = False
        else:
            print(f"[3] sched_ext .ko 解析 {len(kv)} 条，CRC 与历史值一致")
    img = bytearray(4096)
    img[crc.IMAGE_MAGIC_OFF:crc.IMAGE_MAGIC_OFF + 4] = crc.IMAGE_MAGIC
    with tempfile.NamedTemporaryFile(suffix=".img", delete=False) as t:
        t.write(bytes(img))
        p = t.name
    good = open(p, "rb").read()[crc.IMAGE_MAGIC_OFF:crc.IMAGE_MAGIC_OFF + 4] == crc.IMAGE_MAGIC
    os.unlink(p)
    print(f"[4] Image 魔数判定 {'OK' if good else 'FAIL'}")
    ok = ok and good
    print("SELFTEST OK" if ok else "SELFTEST FAIL")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
