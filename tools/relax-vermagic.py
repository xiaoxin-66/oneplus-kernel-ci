#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""内核 release 串不一样，原厂 .ko 还能不能挂？——先查清楚，必要时才动手。

结论先说（依据 Linux v6.1 上游源码，不是猜的）：

    kernel/module/version.c
    ---------------------------------------------------------------
    int same_magic(const char *amagic, const char *bmagic, bool has_crcs)
    {
            if (has_crcs) {
                    amagic += strcspn(amagic, " ");   /* 跳过第一段 */
                    bmagic += strcspn(bmagic, " ");
            }
            return strcmp(amagic, bmagic) == 0;
    }
    ---------------------------------------------------------------

`has_crcs` 就是「模块有没有 __versions 段」。带它的模块（原厂 vendor_dlkm 全部都有）
**release 串根本不参与比较**，只比后面那段 flags（`SMP preempt mod_unload modversions aarch64`）。
也就是说：内核开了 CONFIG_MODVERSIONS、模块带 __versions，
`6.1.157-android14-11-o-gc2caebd65330` 与 `6.1.157-android14-11-HuiMiao` 是**能过**的；
真正拦人的是 `__kcrctab` 那 4257 条 CRC（由 tools/patch_crc_all.py 对齐）。

只有两种情况会被串挡住：
  1. 内核没开 CONFIG_MODVERSIONS → 走 `strcmp` 全串比较（本仓库已强制 MODVERSIONS=y）
  2. 厂商把这函数改了，去掉了 has_crcs 分支（需要核对源码）

所以这个工具默认只做体检：读内核源码里的 same_magic，判断到底比不比 release 串。
只有确认厂商改成逐字比较、且确实要混用不同串的模块时，才打补丁
（把 !has_crcs 那条路径放宽成只比 major.minor.patch，has_crcs 分支保持上游语义）。
补丁带 `HuiMiao-vermagic-relax` 标记，幂等。

用法：
    python3 tools/relax-vermagic.py --check <内核源码根>   # 只体检，不改
    python3 tools/relax-vermagic.py <内核源码根>           # 体检，需要才改
    python3 tools/relax-vermagic.py --selftest
"""

import glob
import os
import re
import sys
import tempfile

MARK = "HuiMiao-vermagic-relax"

PATCH_BODY = """	/* %MARK%: 非 modversions 模块也容忍 localversion 差异，只比 major.minor.patch。
	 * 原厂 .ko 按厂商 release 串编，自编译串多 -HuiMiao / hash 不同，全串比会把模块全挡在门外；
	 * 带 __versions 的模块本来走不到这里（上游先跳过第一段），CRC 由 patch_crc_all.py 对齐。 */
	{
		unsigned int va[3] = { 0, 0, 0 }, vb[3] = { 0, 0, 0 };
		int i = 0, n = 0;

		while (amagic[i] && n < 3) {
			if (amagic[i] >= '0' && amagic[i] <= '9')
				va[n] = va[n] * 10 + (amagic[i++] - '0');
			else if (amagic[i] == '.')
				n++, i++;
			else
				break;
		}
		i = 0;
		n = 0;
		while (bmagic[i] && n < 3) {
			if (bmagic[i] >= '0' && bmagic[i] <= '9')
				vb[n] = vb[n] * 10 + (bmagic[i++] - '0');
			else if (bmagic[i] == '.')
				n++, i++;
			else
				break;
		}
		if (va[0] != vb[0] || va[1] != vb[1] || va[2] != vb[2]) {
			pr_err("module vermagic '%s' 与内核 '%s' 的 X.Y.Z 不同\\n",
			       amagic, bmagic);
			return 0;
		}
		return 1;
	}
"""

CANDIDATES = [
    "kernel/module/version.c",
    "kernel/module/main.c",
    "kernel/module.c",
]


def _func_span(src):
    m = re.search(r"\bsame_magic\s*\([^)]*\)\s*\{", src)
    if not m:
        return None
    i = m.end() - 1
    depth = 0
    while i < len(src):
        if src[i] == "{":
            depth += 1
        elif src[i] == "}":
            depth -= 1
            if depth == 0:
                return m.end(), i + 1, src[m.end():i]
        i += 1
    return None


def find_source(root):
    paths = [os.path.join(root, p) for p in CANDIDATES]
    paths += sorted(glob.glob(os.path.join(root, "kernel/module*", "**", "*.c"), recursive=True))
    fallback = None
    for p in paths:
        if not os.path.isfile(p):
            continue
        src = open(p, encoding="utf-8", errors="replace").read()
        if _func_span(src) is None:
            continue
        if "strcmp(amagic" in src or "strncmp(amagic" in src:
            return p, src
        fallback = fallback or (p, src)
    return fallback if fallback else (None, None)


def analyse(src):
    """ok=上游语义(has_crcs 跳过第一段) / relax=已打补丁 / strict=逐字比全串 / notfound"""
    if MARK in src:
        return "relax", f"已打过 {MARK} 补丁"
    span = _func_span(src)
    if not span:
        return "notfound", "找不到 same_magic()"
    _, _, body = span
    if "has_crcs" in body and "strcspn" in body:
        return "ok", "has_crcs 时跳过第一段 → 带 __versions 的模块不比 release 串（上游语义）"
    if "strcmp(amagic, bmagic)" in body or "strncmp(amagic, bmagic" in body:
        return "strict", "逐字比较全串 → release 串不一致就会被拒"
    return "strict", "没有 has_crcs 分支 → 无法证明 release 串被忽略"


def patch_source(path, src):
    span = _func_span(src)
    if not span:
        return "notfound"
    body_start, body_end, body = span
    keep = ""
    k = re.search(r"if\s*\(\s*has_crcs\s*\)\s*\{[^}]*\}", body)
    if k:
        keep = "\t" + k.group(0).replace("\n", "\n\t") + "\n"
    # body_end 指向函数结尾 "}" 之后，这里要把它保留（PATCH_BODY 只补内部 block 的括号）
    new = src[:body_start] + "\n" + keep + "\t" + PATCH_BODY.replace("%MARK%", MARK) + src[body_end - 1:]
    open(path, "w", encoding="utf-8").write(new)
    return "patched"


def selftest():
    d = tempfile.mkdtemp()
    os.makedirs(os.path.join(d, "kernel/module"))
    upstream = '''int same_magic(const char *amagic, const char *bmagic,
	       bool has_crcs)
{
	if (has_crcs) {
		amagic += strcspn(amagic, " ");
		bmagic += strcspn(bmagic, " ");
	}
	return strcmp(amagic, bmagic) == 0;
}

static int other_fn(void) { return 7; }
'''
    p = os.path.join(d, "kernel/module/version.c")
    open(p, "w").write(upstream)
    path, src = find_source(d)
    mode, why = analyse(src)
    print(f"[1] 上游原版：found={path is not None} mode={mode}")
    ok = path == p and mode == "ok"
    r = patch_source(p, src) if mode == "strict" else "skip"
    print(f"[2] ok 模式不动手：{r}")

    strict = upstream.replace('''	if (has_crcs) {
		amagic += strcspn(amagic, " ");
		bmagic += strcspn(bmagic, " ");
	}
''', "")
    open(p, "w").write(strict)
    path, src = find_source(d)
    mode2, _ = analyse(src)
    r2 = patch_source(p, src) if mode2 == "strict" else "skip"
    new = open(p).read()
    mode3, _ = analyse(new)
    r3 = patch_source(p, new) if mode3 == "strict" else "skip"
    print(f"[3] 被改成逐字比较：mode={mode2} 打补丁={r2} → 复核 mode={mode3} 幂等={r3}")
    print(f"[4] 后面的函数没被吃掉：{'other_fn' in new}；花括号配平：{new.count('{') == new.count('}')}")
    ok = ok and r == "skip" and mode2 == "strict" and r2 == "patched" \
        and mode3 == "relax" and r3 == "skip" and "other_fn" in new \
        and new.count("{") == new.count("}")
    print("SELFTEST OK" if ok else "SELFTEST FAIL")
    return 0 if ok else 1


def main():
    if "--selftest" in sys.argv:
        return selftest()
    args = [a for a in sys.argv[1:] if not a.startswith("-")]
    check_only = "--check" in sys.argv
    if not args:
        print("用法：relax-vermagic.py [--check] <内核源码根> | --selftest")
        return 2
    rc = 0
    for root in args:
        path, src = find_source(root)
        if not path:
            print(f"::warning title=vermagic::在 {root} 下没找到 same_magic()，跳过")
            continue
        mode, why = analyse(src)
        print(f"内核源码：{path}")
        print(f"判定：{mode} —— {why}")
        if mode in ("ok", "relax"):
            print("✅ 不用改：带 __versions 的模块本来就不比 release 串（前提是 CONFIG_MODVERSIONS=y）")
            continue
        if check_only:
            print("::warning title=vermagic::源码是逐字比较全串，串不一致时模块会被拒")
            continue
        r = patch_source(path, src)
        if r == "patched":
            print("✅ 已把 !has_crcs 路径放宽成只比 X.Y.Z（has_crcs 分支保持上游语义）")
        else:
            print(f"::warning title=vermagic::补丁没打上（{r}），串不一致时模块会被拒")
            rc = 3
    return rc


if __name__ == "__main__":
    sys.exit(main())
