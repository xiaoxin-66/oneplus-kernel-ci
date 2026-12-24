#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""风驰（HMBIRD）热路径加固：修 Ace 5 「一进游戏就关机重启」。

用法：
    python3 tools/hmbird-guard.py <kernel_common_dir> [--game-safe 0|1] [--cgroup-dl 0|1] [--dry-run]

<kernel_common_dir> 是打完风驰补丁的内核源码根（里面要有 include/linux/sched.h）。
所有改动幂等：改过的函数体会带 ``/* HMBIRD_GUARD:<id> */`` 标记，重复执行不会二次插入。

为什么改这几处（都是只在「高负载 / 游戏」时才走到的路径）：
  1. get_hmbird_ts(p) 取的是 p->android_oem_data1[1] 裸指针。初始化前/释放后是 NULL。
     原厂只在热路径里直接解引用，NULL 就是 page fault → oops → 关机重启。
     task_is_top_task / get_top_task_prop / reset_top_task_prop / is_critical_system_task
     四个内联都在 rq 锁内、每个 tick、每次抢占都会被调用。
  2. find_idx_from_task() 的单核/绑核分支：cpu = cpumask_any(p->cpus_ptr) 在掩码为空时返回
     nr_cpu_ids，函数直接 return，跳过了末尾 idx 边界兜底；调用方随即用 cpu 索引
     per_cpu(pcp_ldsq, cpu)，越界写 per-cpu 区 → 也是重启。
  3. hmbird_change_rt_sched_prop()（cgroup 挂载钩子）在游戏切 cgroup 时对 RT 线程改调度属性，
     没校验 css->cgroup / kn，kn 为空就 strcmp(NULL) 崩。
  4. cgroup_read_hmbird_deadline() 用 u8 存索引且不校验 kn->id，
     游戏框架读 cpu.hmbird.deadline 时可能越界读 cgroup_ids_table。

--game-safe 1（默认开）额外关掉三类「只在游戏里才被打开」的附加机制：
  S1 心跳超时自动退出（hb_timer → HMBIRD_FATAL_INFO_FN → 异步关调度）
  S2 watchdog 强制超时（watchdog_enable 非 0 时所有任务都判超时）
  S3 帧率感知 yield（yield_opt，游戏切帧率时和 deadline 抢占互相打）
--cgroup-dl 0 则彻底摘掉 cpu.hmbird.deadline 这个可由用户态写入的 deadline 通道
（连 cftype 和设备挂载钩子一起去掉），保留风驰的基础调度本体。

退出码：0=正常（可能带 warning）；3=关键规则没打上（源码漂移，别刷这个包）。
"""

import argparse
import os
import re
import sys

MARK = "HMBIRD_GUARD"
PATCHED = 0
MISSED = []


def loader(path):
    if not os.path.isfile(path):
        return None
    with open(path, "r", encoding="utf-8", errors="surrogateescape") as f:
        return f.read()


def saver(path, text):
    with open(path, "w", encoding="utf-8", errors="surrogateescape") as f:
        f.write(text)


def sub_func(text, head_re, new_body, rid, required=True):
    """按函数头正则定位整个函数体（到第一个顶格 } 结束），整段替换。"""
    if f"{MARK}:{rid}" in text:
        print(f"  = {rid}: 已加固，跳过")
        return text, True
    pat = re.compile(head_re + r"[^{]*\{.*?\n\}\n", re.S)
    m = pat.search(text)
    if not m:
        print(f"  ! {rid}: 没找到目标函数（源码与本补丁不一致）")
        if required:
            MISSED.append(rid)
        return text, False
    saver_body = new_body if new_body.endswith("\n") else new_body + "\n"
    text = text[:m.start()] + saver_body + text[m.end():]
    print(f"  + {rid}: 已加固")
    return text, True


def hmbird_files(root):
    """风驰代码可能落在 hmbird.c 或 kernel/sched/hmbird/*.c，按此顺序找"""
    out = []
    one = os.path.join(root, "kernel/sched/hmbird.c")
    if os.path.isfile(one):
        out.append(one)
    d = os.path.join(root, "kernel/sched/hmbird")
    if os.path.isdir(d):
        for n in sorted(os.listdir(d)):
            if n.endswith(".c"):
                out.append(os.path.join(d, n))
    return out


def sub_any(files, old, new, rid, required=True):
    """在 files 里找到唯一一处 old 并替换（跨文件只替换一次）"""
    for f in files:
        if f"{MARK}:{rid}" in (loader(f) or ""):
            print(f"  = {rid}: 已加固，跳过（{os.path.basename(f)}）")
            return True
    for f in files:
        t = loader(f)
        if t is None or old not in t:
            continue
        if t.count(old) != 1:
            print(f"  ! {rid}: {os.path.basename(f)} 里目标片段出现 {t.count(old)} 次，拒绝猜测")
            if required:
                MISSED.append(rid)
            return False
        saver(f, t.replace(old, new))
        print(f"  + {rid}: 已加固（{os.path.basename(f)}）")
        return True
    print(f"  ! {rid}: 没找到目标片段")
    if required:
        MISSED.append(rid)
    return False


def sub_text(text, old, new, rid, required=True):
    if f"{MARK}:{rid}" in text:
        print(f"  = {rid}: 已加固，跳过")
        return text, True
    if old not in text:
        print(f"  ! {rid}: 没找到目标片段")
        if required:
            MISSED.append(rid)
        return text, False
    if text.count(old) != 1:
        print(f"  ! {rid}: 目标片段出现 {text.count(old)} 次，拒绝猜测")
        if required:
            MISSED.append(rid)
        return text, False
    text = text.replace(old, new)
    print(f"  + {rid}: 已加固")
    return text, True


# ---------------------------------------------------------------- 规则正文
def rule_sched_h(root, strict):
    """include/linux/sched.h：所有 top_task_prop 访问加 NULL 检查"""
    p = os.path.join(root, "include/linux/sched.h")
    t = loader(p)
    if t is None:
        print("  ! sched.h: 文件不存在")
        MISSED.append("sched.h")
        return
    orig = t

    t, _ = sub_func(
        t,
        r"static inline bool task_is_top_task\(struct task_struct \*p\)\n",
        """static inline bool task_is_top_task(struct task_struct *p)
{
	struct hmbird_entity *__hts = get_hmbird_ts(p); /* HMBIRD_GUARD:ts_null_top */

	if (!__hts)
		return false;
	return (__hts->top_task_prop & TOP_TASK_BITS_MASK);
}
""",
        "ts_null_top",
    )

    t, _ = sub_func(
        t,
        r"static inline int get_top_task_prop\(struct task_struct \*p\)\n",
        """static inline int get_top_task_prop(struct task_struct *p)
{
	struct hmbird_entity *__hts = get_hmbird_ts(p); /* HMBIRD_GUARD:ts_null_get */

	return __hts ? (int)__hts->top_task_prop : 0;
}
""",
        "ts_null_get",
    )

    t, _ = sub_func(
        t,
        r"static inline void reset_top_task_prop\(struct task_struct \*p\)\n",
        """static inline void reset_top_task_prop(struct task_struct *p)
{
	struct hmbird_entity *__hts = get_hmbird_ts(p); /* HMBIRD_GUARD:ts_null_reset */

	if (__hts)
		__hts->top_task_prop = 0;
}
""",
        "ts_null_reset",
    )

    if t != orig:
        saver(p, t)


def rule_hmbird_c(root, strict, game_safe):
    p = os.path.join(root, "kernel/sched/hmbird/hmbird.c")
    t = loader(p)
    if t is None:
        alt = os.path.join(root, "kernel/sched/hmbird.c")
        t = loader(alt)
        p = alt
    if t is None:
        print("  ! hmbird.c: 不存在（这台机型走的是上游风驰补丁，跳过热路径加固）")
        return False
    orig = t

    # R4 is_critical_system_task 直接解引用 sched_prop
    t, _ = sub_func(
        t,
        r"static bool is_critical_system_task\(struct task_struct \*p\)\n",
        """static bool is_critical_system_task(struct task_struct *p)
{
	struct hmbird_entity *__hts = get_hmbird_ts(p); /* HMBIRD_GUARD:ts_null_crit */
	int sp_dl;

	if (!__hts)
		return false;
	sp_dl = __hts->sched_prop & SCHED_PROP_DEADLINE_MASK;

	return (p->prio < (MAX_RT_PRIO >> 1) &&
		(sp_dl < SCHED_PROP_DEADLINE_LEVEL3));
}
""",
        "ts_null_crit",
    )

    # R5 find_idx_from_task 的 pcp 分支跳过边界兜底
    t, _ = sub_text(
        t,
        """	if (p->nr_cpus_allowed == 1 || is_migration_disabled(p)) {
		cpu = cpumask_any(p->cpus_ptr);
		idx = cpu + MAX_GLOBAL_DSQS;
		return idx;
	}
""",
        """	if (p->nr_cpus_allowed == 1 || is_migration_disabled(p)) {
		cpu = cpumask_any(p->cpus_ptr);
		/* HMBIRD_GUARD:pcp_cpu：掩码为空/离线时 cpumask_any 返回 nr_cpu_ids，
		 * 这里直接 return 会绕过下面的 idx 兜底，调用方拿它索引
		 * per_cpu(pcp_ldsq, cpu) 就是越界写 */
		if (unlikely(cpu < 0 || cpu >= nr_cpu_ids))
			return DEFAULT_CGROUP_DL_IDX;
		idx = cpu + MAX_GLOBAL_DSQS;
		return idx;
	}
""",
        "pcp_cpu",
    )

    if t != orig:
        saver(p, t)
    return True


def rule_gamesafe(root):
    """S1~S3：只在游戏/高负载才被打开的附加机制"""
    # S1 心跳超时自动退出
    sub_any(
        hmbird_files(root),
        "int heartbeat_enable = 1;\n",
        "int heartbeat_enable = 0; /* HMBIRD_GUARD:gamesafe_hb 心跳超时只记日志，不再异步关调度 */\n",
        "gamesafe_hb",
        required=False,
    )
    # S2 watchdog_enable 非 0 时所有任务都判超时
    sub_any(
        hmbird_files(root),
        "\t\tif (unlikely(time_after(jiffies,\n\t\t\t\tlast_runnable + hmbird_watchdog_timeout)) || watchdog_enable) {\n",
        "\t\t/* HMBIRD_GUARD:gamesafe_wdt 去掉 || watchdog_enable：该开关一开等于把全部任务判成卡死 */\n"
        "\t\tif (unlikely(time_after(jiffies,\n\t\t\t\tlast_runnable + hmbird_watchdog_timeout))) {\n",
        "gamesafe_wdt",
        required=False,
    )
    # S3 帧率感知 yield
    sub_any(
        hmbird_files(root),
        "\tyield_opt_params.enable = enable_tmp;\n",
        "\tyield_opt_params.enable = 0; /* HMBIRD_GUARD:gamesafe_yield 不启用帧率感知 yield */\n",
        "gamesafe_yield",
        required=False,
    )


def rule_core_c(root, strict, cgroup_dl):
    p = os.path.join(root, "kernel/sched/core.c")
    t = loader(p)
    if t is None:
        print("  ! core.c: 文件不存在")
        MISSED.append("core.c")
        return
    orig = t

    # R6 挂载钩子缺 css->cgroup / kn 校验
    t, _ = sub_text(
        t,
        """	if (!css || !rt_prio(prio))
		return;

	if (!(hmbird_get_sched_prop(p) & SCHED_PROP_DEADLINE_MASK)) {
""",
        """	if (!css || !css->cgroup || !css->cgroup->kn || !rt_prio(prio)) /* HMBIRD_GUARD:cgroup_kn */
		return;

	if (!(hmbird_get_sched_prop(p) & SCHED_PROP_DEADLINE_MASK)) {
""",
        "cgroup_kn",
    )

    # R7 读 deadline：u8 索引 + 不校验 kn->id
    t, _ = sub_func(
        t,
        r"static u64 cgroup_read_hmbird_deadline\(struct cgroup_subsys_state \*css,\n\t+struct cftype \*cft\)\n",
        """static u64 cgroup_read_hmbird_deadline(struct cgroup_subsys_state *css,
						struct cftype *cft)
{
	int i;

	/* HMBIRD_GUARD:dl_range：kn->id 是 cgroup_ids_table 的下标，必须先判界；
	 * 原先用 u8 存索引，i < 0 恒不成立，兜底形同虚设 */
	if (!css || !css->cgroup || !css->cgroup->kn ||
	    css->cgroup->kn->id < 0 || css->cgroup->kn->id >= NUMS_CGROUP_KINDS)
		return (u64) HMBIRD_BPF_DSQS_DEADLINE[DEFAULT_CGROUP_DL_IDX];

	i = cgroup_ids_table[css->cgroup->kn->id];
	if (i < 0 || i >= MAX_GLOBAL_DSQS)
		i = DEFAULT_CGROUP_DL_IDX;

	return (u64) HMBIRD_BPF_DSQS_DEADLINE[i];
}
""",
        "dl_range",
    )

    if not cgroup_dl:
        # C1 摘掉 cpu.hmbird.deadline 这个用户态可写通道（游戏框架正是往这里写）
        t, _ = sub_text(
            t,
            """	{
		.name = "hmbird.deadline",
		.read_u64 = cgroup_read_hmbird_deadline,
		.write_u64 = cgroup_write_hmbird_deadline,
	},
""",
            "\t/* HMBIRD_GUARD:no_dl 已按 HMBIRD_CGROUP_DL=0 摘除 cpu.hmbird.deadline */\n",
            "no_dl",
            required=False,
        )
        t, _ = sub_text(
            t,
            "#ifdef CONFIG_HMBIRD_SCHED\n\t\thmbird_change_rt_sched_prop(css, task, task->prio);\n#endif\n",
            "#ifdef CONFIG_HMBIRD_SCHED\n\t\t/* HMBIRD_GUARD:no_dl 已按 HMBIRD_CGROUP_DL=0 断开挂载钩子 */\n#endif\n",
            "no_dl",
            required=False,
        )

    if t != orig:
        saver(p, t)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("root", help="内核 common 源码根目录")
    ap.add_argument("--game-safe", default="1", choices=["0", "1"])
    ap.add_argument("--cgroup-dl", default="1", choices=["0", "1"])
    ap.add_argument("--dry-run", action="store_true")
    a = ap.parse_args()

    root = os.path.abspath(a.root)
    if not os.path.isdir(os.path.join(root, "kernel/sched")):
        print(f"::warning title=风驰加固::{root} 下没有 kernel/sched，跳过")
        return 0
    game_safe = a.game_safe == "1"
    cgroup_dl = a.cgroup_dl == "1"
    print(f"风驰加固：root={root} game_safe={int(game_safe)} cgroup_dl={int(cgroup_dl)}")

    if a.dry_run:
        print("dry-run：不落盘")

    rule_sched_h(root, True)
    ported = rule_hmbird_c(root, True, game_safe)
    if game_safe:
        rule_gamesafe(root)
    rule_core_c(root, True, cgroup_dl)

    if MISSED:
        msg = "、".join(MISSED)
        if ported:
            print(f"::error title=风驰加固失败::移植补丁的热路径标题变了（{msg}），加固没打上，别拿这个包去刷")
            return 3
        print(f"::warning title=风驰加固::跳过未匹配项 {msg}（非移植补丁机型，属正常）")
    print("风驰加固完成")
    return 0


if __name__ == "__main__":
    sys.exit(main())
