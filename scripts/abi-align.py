#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""风驰移植 ABI 自动对齐（HuiMiao-abi-align）

背景：patches/fengchi/<机型>.patch 是从新版本（6.6）回移到低版本（6.1/5.15/5.10）的，
      同一个函数名在不同版本里签名不同，打上补丁能过、编译必炸，典型是：
        set_cpus_allowed_common(p, &ctx)            ← 6.6+（affinity_context）
        set_cpus_allowed_common(p, mask, u32 flags) ← 6.1 厂商树（多一个 flags）
      每换一个机型/版本就要手工改一遍，容易漏。

做法：直接探测目标内核源码里函数的真实签名（grep 定义），再按规则改 hmbird 代码里的对应位置。
      只改能确定语义的规则；探测不到或不确定的只报 warning，绝不猜着改。
用法：在内核根目录（含 kernel/sched 的那一层）执行 python3 scripts/abi-align.py
      环境变量 ABI_ALIGN=0 时不执行（由 workflow 控制）。
"""
import os
import re
import sys

HMBIRD = "kernel/sched/hmbird/hmbird.c"
APPLIED = []
WARN = []


def read(path):
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            return f.read()
    except OSError:
        return None


def write(path, text):
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)


def sub(pattern, repl, text, flags=re.S):
    """返回 (新文本, 替换次数)"""
    new, n = re.subn(pattern, repl, text, flags=flags)
    return new, n


# ---------------- 规则 1：set_cpus_allowed 系列 ----------------

CTX_FORM_FN = r"static\s+void\s+set_cpus_allowed_hmbird\s*\(\s*struct task_struct\s*\*\s*(\w+)\s*,\s*struct affinity_context\s*\*\s*(\w+)\s*\)\s*\{\s*set_cpus_allowed_common\s*\(\s*\1\s*,\s*\2\s*\)\s*;\s*\}"

MASK_FORM_FN = r"static\s+void\s+set_cpus_allowed_hmbird\s*\(\s*struct task_struct\s*\*\s*(\w+)\s*,\s*const struct cpumask\s*\*\s*(\w+)\s*,\s*u32\s*(\w+)\s*\)\s*\{\s*set_cpus_allowed_common\s*\(\s*\1\s*,\s*\2\s*,\s*\3\s*\)\s*;\s*\}"

MASK_REPL = (
    "static void set_cpus_allowed_hmbird(struct task_struct *{p}, "
    "const struct cpumask *{m}, u32 {f})\n{{\n\tset_cpus_allowed_common({p}, {m}, {f});\n}}"
)
CTX_REPL = (
    "static void set_cpus_allowed_hmbird(struct task_struct *{p}, "
    "struct affinity_context *{c})\n{{\n\tset_cpus_allowed_common({p}, {c});\n}}"
)


def probe_set_cpus_allowed():
    """返回 'mask3' / 'ctx' / None（探测不到）"""
    for f in ("kernel/sched/core.c", "kernel/sched/sched.h", "include/linux/sched.h"):
        s = read(f)
        if not s:
            continue
        if re.search(r"void\s+set_cpus_allowed_common\s*\(\s*struct task_struct\s*\*\s*\w+\s*,\s*struct affinity_context\s*\*", s):
            return "ctx", f
        if re.search(r"void\s+set_cpus_allowed_common\s*\(\s*struct task_struct\s*\*\s*\w+\s*,\s*const struct cpumask\s*\*\s*\w+\s*,\s*u32\s*\w+", s):
            return "mask3", f
    return None, None


def rule_set_cpus_allowed():
    kind, where = probe_set_cpus_allowed()
    if kind is None:
        WARN.append("探测不到 set_cpus_allowed_common 的签名（core.c/sched.h 里都没有），规则 1 跳过")
        return
    s = read(HMBIRD)
    if s is None:
        WARN.append("没有 %s，规则 1 跳过（未启用风驰？）" % HMBIRD)
        return
    if kind == "mask3":
        new, n = sub(CTX_FORM_FN, lambda m: MASK_REPL.format(p=m.group(1), m="new_mask", f="flags"), s)
        if n:
            write(HMBIRD, new)
            APPLIED.append("规则1：%s 是 (p, mask, u32 flags) 形态 → set_cpus_allowed_hmbird 由 affinity_context 改为 mask+flags（%d 处）" % (where, n))
        elif re.search(MASK_FORM_FN, s):
            APPLIED.append("规则1：set_cpus_allowed_hmbird 已是 mask+flags 形态，无需改动")
        else:
            WARN.append("规则1：%s 是 3 参数形态，但 hmbird 里的 set_cpus_allowed_hmbird 两种写法都没匹配上，需手工确认" % where)
    else:  # ctx
        new, n = sub(MASK_FORM_FN, lambda m: CTX_REPL.format(p=m.group(1), c="ctx"), s)
        if n:
            write(HMBIRD, new)
            APPLIED.append("规则1：%s 是 (p, affinity_context*) 形态 → set_cpus_allowed_hmbird 改回 ctx 版（%d 处）" % (where, n))
        elif re.search(CTX_FORM_FN, s):
            APPLIED.append("规则1：set_cpus_allowed_hmbird 已是 ctx 形态，无需改动")
        else:
            WARN.append("规则1：%s 是 ctx 形态，但 hmbird 里的 set_cpus_allowed_hmbird 两种写法都没匹配上，需手工确认" % where)


# ---------------- 规则 2：sched_class 钩子存在性 ----------------

def rule_sched_class_hooks():
    s = read("include/linux/sched.h") or read("kernel/sched/sched.h")
    if not s:
        WARN.append("读不到 sched_class 定义，规则 2 跳过")
        return
    # sched.h 被裁剪过（稀疏检出/生成头）时钩子表不完整，这时不报，免得误判
    if s.count("(*") < 10:
        return
    hb = read(HMBIRD)
    if hb is None:
        return
    # 低版本 sched_class 没有 .balance / .yield_to_task 的机型（极少），只提示不改
    for hook in ("balance", "yield_to_task", "set_next_task"):
        if not re.search(r"void\s*\(\s*\*\s*%s\s*\)" % hook, s) and re.search(r"\.%s\s*=" % hook, hb):
            WARN.append("规则2：目标内核 sched_class 里没有 .%s 钩子，hmbird 里却有赋值，需要手工删掉" % hook)


# ---------------- 规则 3：已知新版本 API 残留扫描（只报告） ----------------

NEW_API_TOKENS = {
    "struct affinity_context": "6.3+ 才有的 affinity 上下文结构",
    "scx_ops_bypass": "6.6 的 bypass 接口",
    "scx_ops_enable_state": "6.6 的 ops 状态枚举",
    "sched_class_highest": "6.7+ 的 sched_class 链表接口",
    "balance_push": "6.6 的 balance_push 回调细节",
}


def rule_scan_new_api():
    s = read(HMBIRD)
    if s is None:
        return
    ksrc = (read("include/linux/sched.h") or "") + (read("kernel/sched/sched.h") or "") + (read("kernel/sched/core.c") or "")
    for tok, desc in NEW_API_TOKENS.items():
        key = tok.replace("struct ", "").strip()
        if key and key in ksrc:
            continue  # 目标内核自己就有这个 API，不算残留
        if tok in s:
            WARN.append("规则3：hmbird 里出现 %s（%s），目标内核可能没有，编译若报错按提示改" % (tok, desc))


def main():
    if os.environ.get("ABI_ALIGN", "1") == "0":
        print("ABI_ALIGN=0，跳过 ABI 自动对齐")
        return 0
    if not os.path.isdir("kernel/sched"):
        print("::warning title=ABI 对齐::当前目录没有 kernel/sched，跳过（%s）" % os.getcwd())
        return 0

    print("== 风驰 ABI 自动对齐 ==")
    rule_set_cpus_allowed()
    rule_sched_class_hooks()
    rule_scan_new_api()

    for a in APPLIED:
        print("APPLY  " + a)
    for w in WARN:
        print("WARN   " + w)
    if not APPLIED:
        print("没有可自动应用的规则（不代表没问题，看下面的 WARN）")
    print("== 对齐完成：APPLY=%d WARN=%d ==" % (len(APPLIED), len(WARN)))

    # 有 warning 时在 Actions 里也留个 annotation，方便一眼看到
    for w in WARN:
        print("::warning title=ABI 对齐::" + w.replace("\n", " "))
    return 0


if __name__ == "__main__":
    sys.exit(main())
