# ⚠️ 本目录的整包移植补丁已废弃

2026-12-27 真机取证（未刷任何第三方内核的原厂 Ace 5）证实：

- 原厂内核本身就是 `CONFIG_HMBIRD_SCHED=y`，且**没有** `CONFIG_SLIM_SCHED` / `CONFIG_SCHED_CLASS_EXT`
- 内核侧 hmbird 只是**薄接口**：`hmbird_dir` / `hmbird_panic_blk` / `hmbirdcore_debug` /
  `hmbird_stat_fops` / `hmbird_stats_open/show` / `hmbird_panic_handler` + 3 组 `android_vh_hmbird_*` tracepoint
- `kernel/sched/ext.c` 没被删：`scx_scheduler_tick` / `scx_notify_sched_tick` / `scx_fork` 等 20 个全局符号在，
  导出 `__scx_ops_enabled` / `scx_sched_rq_stats` / `scx_get_md_info` / `scx_irq_work_lastq_ws` /
  `task_is_scx` / `set_sugov_tl_scx` + 7 组 `android_vh_scx_*` hook
- 调度器主体在 `oplus_bsp_sched_ext.ko`（126 个 UND 里 119 个由内核提供，
  剩 7 个由 `sched-walt.ko` / `sched_assist.ko` / `minidump.ko` / `game_opt.ko` 互供）
- WALT 也是模块化的（`sched_walt.ko` 自带 `walt_rq` / `register_walt_ops` / `sched_ravg_window` / `waltgov_cb_data`），
  内核不需要 WALT

因此 `Numbersf/SCHED_PATCH` 的整包移植（`kernel/sched/hmbird/hmbird.c` 4314 行、删 `ext.c`、
`scx_notify_sched_tick` → `hmbird_*` 改名、删 `SCHED_CHANGE_BLOCK` 老宏）与真机实现不是一回事，
**不要再打进内核**。

| 文件 | 处置 |
|---|---|
| `ace5-core-fix.patch` | 为打整包补丁而写的收敛补丁，**已无用途**，仅作战绩留档 |
| `ace5-hmbird-interface.patch`（薄接口版，12,141 B） | 方向正确，对应真机的 hmbird 设施 |
| `ace5-hmbird-interface.patch`（整包版，271,742 B） | 即 ci41 那份，会删 `ext.c`，与真机不符 |

正确路线：**薄接口 + 原厂模块**。`Build #95`（`ILH_FENGCHI_PORT`，Image 36,645,376 B /
md5 `9099249d7a86bb6d9c16dc2e55a9d467`）已实测符号覆盖 119/126，且 Image 内**没有**
`hmbird_dispatch_q` / `task_is_top_task` 等业务代码，确认走的是薄接口路线。

- 完整数据：`docs/fengchi-truth.md`
- 真机采集：`scripts/kf-collect.sh`
- boot.img 打包：`scripts/gen-boot.py`（反向复现原厂 md5 `33edf02c858db8f3a471bbba4346db92`，逐字节一致）

下文 README 保留为历史记录，其中「hmbird 业务代码整包移进内核」的描述已不代表当前方案。
