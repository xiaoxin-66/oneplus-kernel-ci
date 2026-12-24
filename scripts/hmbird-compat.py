#!/usr/bin/env python3
"""给自编译内核补上原厂 sched_ext / hmbird 模块所需的 ABI。

做三件事（全部幂等，靠 HuiMiao-compat 标记去重）：
  1. include/trace/hooks/sched.h 追加厂商钩子声明
  2. kernel/sched/vendor_hooks.c 追加 EXPORT_TRACEPOINT_SYMBOL_GPL
  3. kernel/sched/ext.c 追加数据对象导出 + task_is_scx / scx_get_md_info
用法: hmbird-compat.py <内核源码根目录，含 include/ kernel/>
"""
import os
import re
import sys

MARK = "HuiMiao-compat"
HOOKS = [
    "android_vh_hmbird_init_task",
    "android_vh_hmbird_update_load",
    "android_vh_hmbird_update_load_enable",
    "android_vh_tick_nohz_idle_stop_tick",
    "android_vh_get_util",
    "android_vh_scheduler_tick",
    "android_rvh_before_do_sched_yield",
    "android_vh_check_preempt_curr_scx",
    "android_vh_scx_consume_dsq_allowed",
    "android_vh_scx_cpu_exclusive",
    "android_vh_scx_select_cpu_dfl",
    "android_vh_scx_update_task_scale_time",
    "android_vh_task_fits_cpu_scx",
    "android_vh_scx_sched_lpm_disallowed_time",
]

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)


def read(p):
    with open(p, encoding="utf-8", errors="replace") as f:
        return f.read()


def write(p, s):
    with open(p, "w", encoding="utf-8") as f:
        f.write(s)


def add_hooks(root):
    p = os.path.join(root, "include/trace/hooks/sched.h")
    if not os.path.isfile(p):
        return "skip: 没有 include/trace/hooks/sched.h"
    src = read(p)
    blk = read(os.path.join(REPO, "patches/hmbird-compat/hooks_sched.append"))
    missing = [h for h in HOOKS if not re.search(r"DECLARE[A-Z_]*HOOK\(\s*%s\s*," % h, src)]
    if not missing:
        return "ok: 钩子已全部存在"
    # 只补缺的那几个
    lines, keep, cur = blk.split("\n"), [], None
    for ln in lines:
        m = re.search(r"DECLARE[A-Z_]*HOOK\(\s*([a-z0-9_]+)\s*,", ln)
        if m:
            cur = m.group(1) in missing
        keep.append(ln if (cur is None or cur) else "")
    add = "\n".join(keep)
    add = re.sub(r"\n{3,}", "\n\n", add).rstrip() + "\n"
    anchor = "#endif /* _TRACE_HOOK_SCHED_H */"
    if anchor in src:
        src = src.replace(anchor, add + "\n" + anchor, 1)
    else:
        src = src.rstrip() + "\n" + add
    write(p, src)
    return "ok: 追加钩子 " + ",".join(missing)


def add_exports(root):
    p = os.path.join(root, "kernel/sched/vendor_hooks.c")
    if not os.path.isfile(p):
        return "skip: 没有 kernel/sched/vendor_hooks.c"
    src = read(p)
    missing = [h for h in HOOKS if ("EXPORT_TRACEPOINT_SYMBOL_GPL(%s)" % h) not in src]
    if not missing:
        return "ok: 导出已全部存在"
    add = "".join("EXPORT_TRACEPOINT_SYMBOL_GPL(%s);\n" % h for h in missing)
    write(p, src.rstrip() + "\n" + add)
    return "ok: 追加导出 " + ",".join(missing)


def add_ext(root):
    p = os.path.join(root, "kernel/sched/ext.c")
    if not os.path.isfile(p):
        return "skip: 没有 kernel/sched/ext.c"
    src = read(p)
    if MARK in src:
        return "ok: ext.c 已含兼容层"
    write(p, src.rstrip() + "\n" + read(os.path.join(REPO, "patches/hmbird-compat/ext_append.c")))
    return "ok: ext.c 追加数据对象与导出"


def main():
    root = sys.argv[1] if len(sys.argv) > 1 else "."
    if not os.path.isdir(os.path.join(root, "kernel/sched")):
        print("::warning title=原厂模块ABI::%s 下没有 kernel/sched，跳过" % root)
        return 0
    for fn in (add_hooks, add_exports, add_ext):
        print("%-12s %s" % (fn.__name__, fn(root)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
