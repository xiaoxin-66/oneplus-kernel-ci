# Ace 5 原厂风驰（HMBIRD）内核侧接口审计（真值版）

> 2026-12-27 生成。数据全部来自原厂 16.0.7.200 的 boot.img（6.1.141-android14-11-o-gb0878e0704d9）
> 与真机采集（kallsyms / BTF），不依赖上游 SCHED_PATCH 的 6.6 源码。

## 0. 素材与复算方式

| 素材 | 说明 |
|---|---|
| 原厂 boot.img | `Ace5系统16.0.7.200.zip` → kernel 35,695,104 B，`Linux version 6.1.141-android14-11-o-gb0878e0704d9` |
| 原厂 BTF | `/sdcard/vmlinux.btf`，134,329 个类型（`tools/btf-dump.py`） |
| 原厂 kallsyms | `/tmp/kf/kallsyms.txt`，475,175 行（真机） |
| 原厂模块 | `oplus_bsp_sched_ext.ko` 87,840 B；126 个 UND |
| 复算 | `vmlinux-to-elf` 重建 ELF 符号 → capstone 扫 BL，得**调用点真值** |

## 1. 原厂整机（内核 + 模块）hmbird/scx 相关 `__ksymtab` 导出 31 项

`hmbird_dir`、`__scx_ops_enabled`、`scx_get_md_info`、`scx_irq_work_lastq_ws`、
`scx_sched_rq_stats`、`task_is_scx`，以及 6 组 `android_vh_scx_*` tracepoint
（select_cpu_dfl / update_task_scale_time / check_preempt_curr_scx / task_fits_cpu_scx /
cpu_exclusive / consume_dsq_allowed）+ 3 组 `android_vh_hmbird_*` tracepoint。

其中 24 项属内核（再排除模块互供的 7 项）。在 `main` 现行薄接口补丁（`patches/fengchi/oneplus_ace5_b.patch`）里：
内核侧导出**全部覆盖**（缺的 7 项是模块互供，不该由内核出）。

## 2. `oplus_bsp_sched_ext.ko` 的 126 个 UND 归属

| 来源 | 数量 |
|---|---:|
| 内核（无模块名） | 119 |
| `sched_walt`（walt_rq / sched_ravg_window / register_walt_ops / waltgov_cb_data） | 4 |
| `oplus_bsp_game_opt`（get_hmbird_cpu_exclusive） | 1 |
| `minidump`（msm_minidump_add_region） | 1 |
| `oplus_bsp_sched_assist`（register_hmbird_sched_ops） | 1 |

> 结论：内核侧只需 119 个导入；7 个是模块互供（不归内核）。

## 3. 原厂 hmbird 内部符号（BTF 真值）

函数（6 个）：
- `hmbird_stats_open(struct inode *, struct file *)`
- `hmbird_stats_show(struct seq_file *, void *)`
- `hmbird_panic_handler(struct notifier_block *, unsigned long, void *)`
- `__traceiter_android_vh_hmbird_{update_load,init_task,update_load_enable}`

结构（2 个）：
- `struct hmbird_switch_t`（32 B）：switch_at / is_success / end_state / switch_reason（4×u64）
- `struct hmbird_sched_info`（52 B）：lock / curr_idx[2] / rtime[10]

## 4. 调用点真值（capstone 反汇编原厂 Image 得到）

| tracepoint | 原厂调用者（次数） |
|---|---|
| `android_vh_hmbird_init_task` | scx_ops_prepare_task (1) |
| `android_vh_hmbird_update_load` | dequeue_task_scx, put_prev_task_scx, set_next_task_scx, task_tick_scx (4) |
| `android_vh_hmbird_update_load_enable` | ext_ctrl (3), scx_ops_disable_workfn (1) |
| `android_vh_scx_select_cpu_dfl` | select_task_rq_scx (1) |
| `android_vh_scx_consume_dsq_allowed` | balance_scx (2) |
| `android_vh_scx_cpu_exclusive` | cpu_cluster (1) |
| `android_vh_scx_update_task_scale_time` | **0（原厂也没人调用）** |
| `android_vh_get_util` | get_cpus_max_util, set_next_task_scx, select_task_rq_scx, check_misfit_task_on_little (4) |
| `android_vh_task_fits_cpu_scx` | task_can_run_on_rq (1) |
| `android_vh_scheduler_tick` | scheduler_tick (1) |
| `android_vh_tick_nohz_idle_stop_tick` | tick_nohz_idle_stop_tick (1) |
| `android_rvh_before_do_sched_yield` | do_sched_yield (1) |

## 5. main 现行薄接口补丁的缺口（相对原厂）

1. **`android_vh_tick_nohz_idle_stop_tick` 没有任何调用点**：补丁只 DECLARE + EXPORT 了 tracepoint，
   没在 `tick_nohz_idle_stop_tick()` 里 trace（原厂 1 处）。→ 模块挂的 probe 永远收不到。
2. **`android_vh_get_util` 的调用点型不吻合**：原厂 4 处（get_cpus_max_util / set_next_task_scx /
   select_task_rq_scx / check_misfit_task_on_little），补丁是 partial_dynamic_ctrl×2 +
   check_misfit_task_on_little + set_next_task_scx；缺 `get_cpus_max_util`（整个函数都没有）、
   `select_task_rq_scx` 的调用。
3. **`android_vh_hmbird_update_load_enable` 调用点不吻合**：原厂在 `ext_ctrl` 里 3 次 + `scx_ops_disable_workfn` 1 次；
   补丁只剩 `update_load_enable()` 的 2 个调用（disable/enable 主路径），`ext_ctrl` 没有调。
4. **原厂 hmbird 内部件缺**：`hmbird_panic_handler` / `hmbird_panic_blk` / `struct hmbird_switch_t` 没有
   （它们不导出、模块也不 import，属于「完整原厂」的边角，不影响原厂模块加载）。
5. `android_vh_scx_update_task_scale_time` 原厂就没有调用者（补丁不调是对的，别「补」）。
6. `scx_consume_dsq_allowed` / `task_fits_cpu_scx` / `scx_select_cpu_dfl` 补丁的调用者函数名与
   原厂不同（consume_hmbird_global_dsq / task_fits_cpu_scx / scx_select_cpu_dfl），属重构命名，
   待逐地址核对调用条件后再判是否等价（下一环）。
7. 结构体真值对照：`sched_ext_entity` 264 B / 23 成员，与补丁后的 `include/linux/sched/ext.h`
   一致；`scx_sched_rq_stats` 48 B、`scx_sched_task_stats` 64 B 也一致。

## 6. 「完整原厂风驰补丁」建议范围

以本审计为准，在 `oneplus_ace5_b.patch` 上补齐 1–4 的缺口（优先级 1→2→3→4），
并把 6 的调用者逐地址核对。补完后再按原厂 BTF 复核字段/签名，最后 main 构建验证。

> 注：本文件是审计第一版（静态真值 + 调用点）。改补丁前需 user 确认范围。

## 7. v1 补丁（2026-12-27）

已把上节「最确定」的两条补进 `patches/fengchi/oneplus_ace5_b.patch`：

- `kernel/time/tick-sched.c`：`tick_nohz_idle_stop_tick()` 开头补
  `trace_android_vh_tick_nohz_idle_stop_tick(NULL);`（对应原厂 1 处调用）
- `kernel/sched/ext.c`：`select_task_rq_scx()` 补
  `trace_android_vh_get_util(-1, p, &util);`（对应原厂 select_task_rq_scx 的 1 处）

待下一轮（需要按原厂控制流逐块比对，不能盲改）：
- `ext_ctrl` 内 `android_vh_hmbird_update_load_enable` 的 3 处调用（原厂：false/true/false）
- `get_cpus_max_util` 函数整体移植 + 其内部的 get_util 调用
- `hmbird_panic_handler` / `hmbird_panic_blk` / `struct hmbird_switch_t`

## 8. 参考机 /proc/hmbird_sched 清单对比（0.zip → k_proc.txt）

参考机（0.zip 的 k_proc.txt，2026-12-26 02:22 抓）列出 27 个条目；main 补丁的
`kernel/sched/hmbird_sched_proc_main.c::hmbird_proc_init()` 只建 21 个。

缺 6 个：`cpu7_tl`、`highres_tick_ctrl_dbg`、`scx_shadow_tick_enable`、`yield_opt`、
`slim_freq_gov/`（目录）、`slim_walt/`（目录）。

其中 `cpu7_tl` / `highres_tick_ctrl_dbg` 在 `hmbird_sched_proc_main.c` 里已有变量定义但没建 proc 节点；
`scx_shadow_tick_enable` / `yield_opt` 全树搜不到（需要先找实现再补）。

注：该参考机的 oplus_bsp_sched_ext.ko 是 49152（不是原厂 87840），来源是改过的机器，
不能当原厂 BTF 一样的硬真值；但 /proc 节点是用户态会读的接口面，值得对齐。

## 9. vendor_boot 补齐：7 个模块互供符号全部兑现

`vendor_boot.zip` → `vendor_boot.img`（201,326,592 B，Android vendor_boot v4）
→ vendor_ramdisk 18,494,119 B（legacy LZ4）→ 62,839,552 B cpio（494 项）。

`lib/modules/` 里就有：`sched-walt.ko`（884,384）、`oplus_bsp_sched_assist.ko`（468,048）、
`minidump.ko`（180,536）、`oplus_bsp_game_opt.ko`（290,800）、`oplus_bsp_sched_ext.ko`（87,840，
md5 `872fa4ad161e5d086c89c989d3e403d0`，与 kf3 一致）。

逐条对上了 126 UND 里「模块互供」的 7 个：
- sched-walt.ko → `walt_rq`、`sched_ravg_window`、`register_walt_ops`、`waltgov_cb_data`
- oplus_bsp_sched_assist.ko → `register_hmbird_sched_ops`
- minidump.ko → `msm_minidump_add_region`
- oplus_bsp_game_opt.ko → `get_hmbird_cpu_exclusive`

→ 早先「三个模块不在 /vendor/lib/modules、可能在 vendor_boot」的悬案关闭。
（UND 数：sched-walt 354 / assist 167 / minidump 133 / game_opt 123 / sched_ext 126）

## 10. 原厂 /proc/hmbird_sched 真值（2026-12-27 22:43 抓，uname gb0878e0704d9）

原厂机（未刷内核）的 `/proc/hmbird_sched` 确认有 27 个顶节点 + 两个子目录：
`slim_freq_gov/`（scx_gov_ctrl、slim_gov_debug）、`slim_walt/`（frame_per_sec、slim_walt_ctrl、
slim_walt_dump、slim_walt_policy）。→ 之前 0.zip 的 27 项清单是真原厂，不是改机。

关键默认值（真值）：
- `hmbirdcore_debug` = **1**（补丁原为 0，已改）
- `heartbeat_enable` = **1**（补丁原为 0，已改）
- `cpu7_tl` 70、`misfit_ds` 90、`cpuctrl_high/low` 55/40、`parctrl_high/low` 55/40、
  `parctrl_high_ratio_l/low_ratio_l` 65/50、`isoctrl_high/low` 75/60 —— 与补丁一致
- `scx_gov_ctrl` 1、`frame_per_sec` 125、`slim_walt_ctrl/dump/policy` 0 —— 一致
- `yield_opt` = `{"enable":0; "frame_per_sec":120; "headroom":10}`（补丁里还没有这个节点）
- `highres_tick_ctrl_dbg` 0、`scx_shadow_tick_enable` 0（= highres_tick_ctrl）等为 0

v2 随手补了：cpu7_tl、highres_tick_ctrl_dbg、scx_shadow_tick_enable（指向 highres_tick_ctrl）、
slim_freq_gov/、slim_walt/ 两目录及 6 个子节点（含 slim_walt_ctrl 专用 ops）。
仍缺：`yield_opt`（要连同 6.6 上游的 yield_opt 实现一起移植，暂未动）。

## 11. 最终归因（2026-12-28，模块 init 反汇编实锤）

对原厂 `oplus_bsp_sched_ext.ko` 的 `hmbird_sysctrl_init`（0x2948，436B）反汇编，
结合 `kallsyms` 变量归属 + 内核字符串表，确认 `/proc/hmbird_sched` 的分工：

| 归属 | 节点 |
|---|---|
| **内核**（21 个） | scx_enable、partial_ctrl、cpuctrl_high/low、slim_stats、hmbirdcore_debug、slim_for_app、misfit_ds、save_gov、heartbeat、heartbeat_enable、watchdog_enable、isolate_ctrl、parctrl_high/low、isoctrl_high/low、iso_free_rescue、parctrl_high_ratio_l/low_ratio_l、hmbird_stats |
| **模块**（12 个） | scx_shadow_tick_enable（data=&highres_tick_ctrl）、highres_tick_ctrl_dbg、cpu7_tl、slim_walt/{slim_walt_ctrl,slim_walt_dump,slim_walt_policy,frame_per_sec}、slim_freq_gov/{slim_gov_debug,scx_gov_ctrl}、yield_opt |

→ **v2 把模块的 12 个节点补进内核是错的**：模块 init 用 `proc_create_data(..., hmbird_dir, ...)`
创建这些节点，内核先建会同名冲突，模块的节点建不起来，用户态写进去的数值进不到模块逻辑。
→ **v3 = v1 + 2 个默认值修正（hmbirdcore_debug=1、heartbeat_enable=1），不再补模块节点。**

其余三项归因：

- **ext_ctrl 的 update_load_enable**：原厂 3 次 trace（false/true/false）是 `scx_ops_enable`/
  `scx_ops_disable` 被内联进 `ext_ctrl` 的历史展开；trace 的 handler 是单条 ret，真正作用是
  `WRITE_ONCE(tick_sched_clock, 0)` + `atomic_set_release(&set_sched_clock_prepare, true)`。
  本补丁 `update_load_enable(true/false)` 两处已覆盖语义，**无需改动**。
- **get_cpus_max_util**：原厂是 static 内核函数（t，无导出），反汇编确认它内部用
  `trace_android_vh_get_util` 取 util（**不调 cpufreq**，比 6.6 上游简单）。本补丁
  `partial_dynamic_ctrl` 已等价实现，**无需单独移植**。
- **hmbird_panic_handler / hmbird_panic_blk / hmbird_switch_t / hmbird_sched_info**：内核 debug
  设施（panic 时给 minidump 抓 snapshot），不导出、模块不 import（126 UND 无这些符号）。
  复刻要连带 `md_info_t` + `get_hmbird_snapshot` 全套，panic 路径写错会二次崩溃。
  **判定：不做（风险大于收益），保持接口补丁最小面。**

→ 结论：**内核侧薄接口已完整**（符号 24 项 + 3 tracepoint + 21 proc 节点 + 2 默认值 + 2 调用点）。
  其余全是模块的活，不该由内核复刻。
