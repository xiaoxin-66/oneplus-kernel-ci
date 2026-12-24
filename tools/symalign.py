#!/usr/bin/env python3
"""原厂符号对齐检查：把「我们编出来的内核」的导出符号集，和「官方原厂内核」逐项比对。

为什么需要：厂商 vendor_dlkm 里的 .ko 是按原厂内核的导出符号编的（含 __versions CRC）。
自编译内核一旦少导出一个符号，对应模块就 Unknown symbol → 开机链断。名字能对齐，CRC 对齐不了。

用法：
  python3 tools/symalign.py --stock stock-exports/oneplus_ace5_b.txt --built out/vmlinux
  python3 tools/symalign.py --stock boot.img --built Image          # 需要已安装 vmlinux-to-elf
  python3 tools/symalign.py ... --json symalign.json --strict       # 有缺失即返回 1

支持输入：nm 文本 / /proc/kallsyms 文本 / ELF vmlinux / raw Image
只比对「导出」符号，即 __ksymtab_<name> 或 __ksymtab_gpl_<name> 对应项。
"""
import argparse, json, os, re, shutil, subprocess, sys

KSYM_PREFIXES = ("__ksymtab_gpl_", "__ksymtab_")


def read_text(path):
    with open(path, "rb") as f:
        data = f.read()
    return data


def nm_lines(path):
    """返回 [(name, type)]。ELF 走 nm；文本直接解析。"""
    with open(path, "rb") as f:
        head = f.read(4)
    if head == b"\x7fELF":
        nm = shutil.which("nm") or shutil.which("llvm-nm")
        if not nm:
            sys.exit("缺少 nm/llvm-nm，无法读取 ELF 符号")
        out = subprocess.run([nm, "-a", path], capture_output=True, text=True).stdout
        rows = []
        for line in out.splitlines():
            p = line.split()
            if len(p) >= 3:
                rows.append((p[2], p[1]))
            elif len(p) == 2:
                rows.append((p[1], "?"))
        return rows
    rows = []
    with open(path, encoding="utf-8", errors="replace") as f:
        for line in f:
            p = line.split()
            if len(p) >= 3 and re.fullmatch(r"[0-9a-fA-F]+", p[0]):
                rows.append((p[2], p[1]))
    if not rows:
        sys.exit(f"{path} 既不是 ELF 也不是 kallsyms 文本；raw Image 请先用 vmlinux-to-elf 转成 ELF")
    return rows


def exports(path):
    """导出符号集合（剥掉 __ksymtab_ 前缀）。"""
    out = set()
    for name, _t in nm_lines(path):
        for pre in KSYM_PREFIXES:
            if name.startswith(pre):
                out.add(name[len(pre):])
                break
    return out


def release_string(path):
    try:
        with open(path, "rb") as f:
            blob = f.read()
    except OSError:
        return None
    m = re.search(rb"Linux version (\d+\.\d+\.\d+[^\s\x00]*)", blob)
    return m.group(1).decode("utf8", "replace") if m else None


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--stock", required=True, help="原厂内核：kallsyms 文本 / vmlinux ELF / boot.img")
    ap.add_argument("--built", required=True, help="自编译内核：vmlinux / Image / kallsyms 文本")
    ap.add_argument("--json", default="", help="把结果写成 JSON")
    ap.add_argument("--strict", action="store_true", help="有缺失符号时返回 1")
    ap.add_argument("--top", type=int, default=40, help="报告里最多列多少条")
    a = ap.parse_args()

    stock_path, built_path = a.stock, a.built
    tmpdir = None
    # raw Image / boot.img 需要先转 ELF
    for side in ("stock", "built"):
        p = stock_path if side == "stock" else built_path
        with open(p, "rb") as f:
            magic = f.read(4)
        if magic != b"\x7fELF" and not p.endswith((".txt", ".ksym", ".log")):
            conv = shutil.which("vmlinux-to-elf")
            if not conv:
                sys.exit(f"{p} 不是 ELF，且没装 vmlinux-to-elf（pip install vmlinux-to-elf）")
            tmpdir = tmpdir or "/tmp/symalign"
            os.makedirs(tmpdir, exist_ok=True)
            dst = os.path.join(tmpdir, f"{side}.elf")
            subprocess.run([conv, p, dst], check=False, capture_output=True)
            if not os.path.exists(dst):
                sys.exit(f"vmlinux-to-elf 转换失败：{p}")
            if side == "stock":
                stock_path = dst
            else:
                built_path = dst

    st, bd = exports(stock_path), exports(built_path)
    missing = sorted(st - bd)
    extra = sorted(bd - st)
    shared = len(st & bd)
    same_release = None
    rs, rb = release_string(stock_path), release_string(built_path)
    if rs and rb:
        same_release = (rs == rb)

    print(f"原厂导出符号 {len(st)} 个 / 本机导出 {len(bd)} 个 / 交集 {shared} 个")
    print(f"缺失（原厂有、我们没有）：{len(missing)}")
    for n in missing[: a.top]:
        print("   -", n)
    if len(missing) > a.top:
        print(f"   ... 其余 {len(missing) - a.top} 个")
    print(f"多出（我们有、原厂没有，通常无害）：{len(extra)}")
    if rs or rb:
        print(f"release 串：原厂={rs} 本机={rb} 一致={same_release}")

    if a.json:
        with open(a.json, "w", encoding="utf-8") as f:
            json.dump({
                "stock_total": len(st), "built_total": len(bd), "shared": shared,
                "missing": missing, "extra": extra,
                "stock_release": rs, "built_release": rb, "release_equal": same_release,
            }, f, ensure_ascii=False, indent=1)
        print("已写出", a.json)

    if a.strict and missing:
        print(f"::error title=符号对齐::缺少 {len(missing)} 个原厂导出符号，对应 vendor 模块会加载失败")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
