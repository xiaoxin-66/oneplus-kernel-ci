#!/usr/bin/env python3
"""ABI 差异定位：拿原厂模块要的 CRC 清单，和本内核编译出来的 Module.symvers 逐条比。

用途（"能不能靠源码对齐"的可量化答案）：
  - 一致        → 源码 + defconfig 天然对齐，不用动内核产物；
  - CRC 不一致  → 该符号的类型声明在本内核里变了（源码版本差异，或 CONFIG 改了 struct 布局）；
  - 内核没导出  → 模块会报 Unknown symbol（CONFIG 关了 / EXPORT_SYMBOL 没了 / 被 TRIM 裁掉）。

只查不改。判读顺序：先看"缺失"，那是硬伤；再看"不一致"里有没有 module_layout
（它一变说明 struct module 布局或 CONFIG_MODULE_UNLOAD 之类改了，几乎所有模块都会挂）。

用法：
  python3 tools/abi-diff.py                       # 自动找 vendor-modules 清单 + 自动找 Module.symvers
  python3 tools/abi-diff.py --symvers out/Module.symvers --limit 40
  python3 tools/abi-diff.py --json report.json
  python3 tools/abi-diff.py --selftest
"""
import argparse
import glob
import json
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
try:
    import patch_crc_all as crc
except Exception:  # pragma: no cover
    crc = None

VDIR = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "vendor-modules")

SYMVERS_CANDIDATES = [
    "out/Module.symvers",
    "common/out/Module.symvers",
    "kernel_platform/common/out/Module.symvers",
    "kernel_platform/out/Module.symvers",
    "Module.symvers",
]

# 这些符号一变基本等于"整机模块全挂"，单独点出来
CRITICAL = ("module_layout", "__scx_ops_enabled", "__tracepoint_sched_switch")


def find_symvers(*roots):
    for r in roots:
        for rel in SYMVERS_CANDIDATES:
            p = os.path.join(r, rel) if r else rel
            if os.path.isfile(p):
                return p
    for r in roots:
        if not r:
            continue
        hit = glob.glob(os.path.join(r, "**", "Module.symvers"), recursive=True)
        if hit:
            return sorted(hit, key=len)[0]
    return None


def read_symvers(path):
    """Module.symvers: 0x<crc>\t<symbol>\t<module>\t<EXPORT_SYMBOL|EXPORT_SYMBOL_GPL|...>"""
    out = {}
    dup = []
    with open(path, "r", errors="replace") as f:
        for line in f:
            line = line.rstrip("\n")
            if not line.strip():
                continue
            parts = line.split("\t")
            if len(parts) < 2:
                continue
            raw, sym = parts[0].strip(), parts[1].strip()
            try:
                val = int(raw, 16) & 0xFFFFFFFF
            except ValueError:
                continue
            if sym in out and out[sym] != val:
                dup.append(sym)
            out[sym] = val
    return out, dup


def load_target(vdir, profile=None, kver=None):
    if crc is None:
        raise SystemExit("找不到 tools/patch_crc_all.py，没法复用清单解析")
    kos, lists = crc.discover(vdir, profile, kver)
    merged = {}
    conflict = []
    for lst in lists:
        for name, c in crc.read_list(lst):
            if name in merged and merged[name] != c:
                conflict.append(name)
            merged.setdefault(name, c)
    for ko in kos:
        try:
            for name, c in crc.read_versions(ko):
                if name in merged and merged[name] != c:
                    conflict.append(name)
                merged.setdefault(name, c)
        except Exception:
            pass
    return merged, conflict, [os.path.basename(x) for x in (lists + kos)]


def diff(target, ours):
    same, diff_, missing = [], [], []
    for sym, want in sorted(target.items()):
        if sym not in ours:
            missing.append((sym, want))
        elif ours[sym] == want:
            same.append(sym)
        else:
            diff_.append((sym, want, ours[sym]))
    return same, diff_, missing


def hint(sym):
    if sym == "module_layout":
        return "struct module 布局变了：查 CONFIG_MODULE_UNLOAD / MODULE_SRCVERSION_ALL / 是否有字段新增"
    if sym.startswith("__tracepoint_"):
        return "tracepoint 定义变了：查 CONFIG_TRACEPOINTS 与 trace/events 里的声明"
    if sym.startswith(("sched_", "walt_", "hmbird", "register_walt", "scx_")):
        return "调度类符号：多半是 OTA 改了 struct 字段（例如 struct walt_rq），OSS 源码没跟上"
    if sym.startswith("__x64") or sym.startswith("__arm"):
        return "架构相关：编译器/配置差异"
    return "类型声明差异：先比 defconfig，再比该符号 EXPORT_SYMBOL 附近的 struct 定义"


def report(names, target_n, ours_n, same, diff_, missing, conflict, dup, limit):
    total = len(same) + len(diff_) + len(missing)
    rate = (100.0 * len(same) / total) if total else 0.0
    print("=" * 68)
    print("ABI 差异定位（源码 vs 原厂模块）")
    print("=" * 68)
    print(f"目标清单：{target_n} 条（{', '.join(names) or '无'}）")
    print(f"本内核导出：{ours_n} 个符号")
    print(f"对齐率：{len(same)}/{total} = {rate:.2f}%   不一致 {len(diff_)}   缺导出 {len(missing)}")
    if conflict:
        print(f"::warning title=清单自身冲突::同一符号 CRC 不一致：{', '.join(conflict[:5])}")
    if dup:
        print(f"::warning title=Module.symvers 重复::{', '.join(dup[:5])}")

    if missing:
        print("\n[1] 内核没导出（硬伤，模块会 Unknown symbol）")
        for sym, want in missing[:limit]:
            print(f"  - {sym:<44} 原厂要 {want:08x}")
        if len(missing) > limit:
            print(f"  …共 {len(missing)} 条")

    if diff_:
        print("\n[2] CRC 不一致（类型声明变了）")
        for sym, want, got in diff_[:limit]:
            print(f"  - {sym:<44} 原厂 {want:08x} / 本内核 {got:08x}   {hint(sym)}")
        if len(diff_) > limit:
            print(f"  …共 {len(diff_)} 条")

    critical = [sym for sym in CRITICAL if sym in dict((s, 1) for s, _, _ in diff_) or sym in dict((s, 1) for s, _ in missing)]
    if critical:
        print(f"\n[!] 关键符号有问题：{', '.join(critical)}（这几个不解决，整份 vendor_dlkm 都会拒载）")

    print("\n结论：")
    if not missing and not diff_:
        print("  源码/defconfig 已完全对齐，原厂模块可以原样加载，不需要任何 __kcrctab 改写。")
    elif len(diff_) + len(missing) <= 12:
        print(f"  差异很小（{len(diff_)} 条 CRC 不一致 / {len(missing)} 条缺导出）→ 基本都能靠源码 + defconfig 修掉：")
        print("  缺导出先查是不是 CONFIG 关了或被 TRIM_UNUSED_KSYMS 裁掉；CRC 不一致按上面提示逐条比 struct 定义。")
        print("  修不动的个别条目再由 tools/patch_crc_all.py 补到 Image 的 __kcrctab（等价结果，不动源码）。")
    else:
        print(f"  {len(diff_)} 条不一致 + {len(missing)} 条缺导出：靠源码全对齐不现实（OSS 往往没跟上 OTA），")
        print("  正确做法是 tools/patch_crc_all.py 全量对齐 __kcrctab，源码侧只修 module_layout 这类关键项。")
    return rate


def selftest():
    ok = True
    tgt = {"module_layout": 0xEA759D7F, "a": 0x11111111, "b": 0x22222222, "gone": 0x33333333}
    ours = {"module_layout": 0xEA759D7F, "a": 0x11111111, "b": 0xDEADBEEF, "extra": 0x99999999}
    s, d, m = diff(tgt, ours)
    if set(s) != {"module_layout", "a"} or len(d) != 1 or len(m) != 1:
        print("SELFTEST FAIL: 分类错误", s, d, m)
        ok = False
    os.makedirs("/tmp/abidi", exist_ok=True)
    p = "/tmp/abidi/Module.symvers"
    open(p, "w").write("0xea759d7f\tmodule_layout\tvmlinux\tEXPORT_SYMBOL\n0xdeadbeef\tb\tvmlinux\tEXPORT_SYMBOL\n")
    got, dup = read_symvers(p)
    if got.get("module_layout") != 0xEA759D7F or got.get("b") != 0xDEADBEEF:
        print("SELFTEST FAIL: Module.symvers 解析错误", got)
        ok = False
    if find_symvers("/tmp/abidi") != p:
        print("SELFTEST FAIL: Module.symvers 自动发现失败")
        ok = False
    if "struct module" not in hint("module_layout"):
        print("SELFTEST FAIL: 提示语缺失")
        ok = False
    print("SELFTEST OK" if ok else "SELFTEST FAIL")
    return 0 if ok else 1


def main():
    ap = argparse.ArgumentParser(add_help=True)
    ap.add_argument("--target-dir", default=VDIR)
    ap.add_argument("--profile", default=os.environ.get("MODULE_PROFILE", "") or None)
    ap.add_argument("--kver", default="", help="本内核系统版本（X.Y.Z）；不填则自动从 Makefile / kernel.release 读")
    ap.add_argument("--symvers", action="append", default=[])
    ap.add_argument("--json", default="")
    ap.add_argument("--limit", type=int, default=25)
    ap.add_argument("--selftest", action="store_true")
    a = ap.parse_args()
    if a.selftest:
        return selftest()

    target, conflict, names = load_target(a.target_dir, a.profile, a.kver or None)
    if not target:
        print("::warning title=ABI 差异::vendor-modules 里没找到任何清单/.ko，跳过")
        return 0

    path = None
    for s in a.symvers:
        if os.path.isfile(s):
            path = s
            break
    if not path:
        path = find_symvers(os.getcwd(), os.environ.get("GITHUB_WORKSPACE", ""), a.target_dir)
    if not path:
        print("::warning title=ABI 差异::没找到 Module.symvers（内核还没编或输出目录不同），跳过")
        print(f"目标清单 {len(target)} 条已加载，等内核编完再跑一次即可定位差异。")
        return 0

    ours, dup = read_symvers(path)
    print(f"Module.symvers：{path}（{len(ours)} 个导出符号）")
    same, d, m = diff(target, ours)
    rate = report(names, len(target), len(ours), same, d, m, conflict, dup, a.limit)

    if a.json:
        json.dump(
            {
                "symvers": path,
                "target": len(target),
                "ours": len(ours),
                "aligned": len(same),
                "rate": round(rate, 2),
                "crc_mismatch": [{"symbol": s, "want": f"{w:08x}", "got": f"{g:08x}", "hint": hint(s)} for s, w, g in d],
                "missing": [{"symbol": s, "want": f"{w:08x}", "hint": hint(s)} for s, w in m],
                "list_conflict": conflict,
            },
            open(a.json, "w"),
            ensure_ascii=False,
            indent=2,
        )
        print(f"\n报告：{a.json}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
