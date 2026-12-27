# Ace 5（ossi / PKG110）风驰真值报告

> 数据来源：真机 `/proc/config.gz`、`/proc/kallsyms`、`/sys/kernel/btf/vmlinux`、
> `/vendor/lib/modules/*.ko`、`lsmod`、`cpu/*/topology`。
> 全部在未刷任何第三方内核的原厂机上采集。

内核：`6.1.141-android14-11-o-gb0878e0704d9 #1 SMP PREEMPT Fri Apr 10 07:22:12 UTC 2026`
模块 vermagic：`6.1.141-android14-11-o-g28503fa74f29`

**内核 commit 与模块 commit 不同是一加的常态**（17.0.1.200 同样是 `gdc612721d560` vs `gc2caebd65330`），
真机照常加载 628 个模块。vermagic 尾部差异被放宽，实际只认 CRC。

---

## 1. 原厂内核本身就是 HMBIRD

```
CONFIG_HMBIRD_SCHED=y
CONFIG_SLIM_SCHED       不存在
CONFIG_SCHED_CLASS_EXT  不存在
CONFIG_EXT_GROUP_SCHED  不存在
CONFIG_MODVERSIONS=y
CONFIG_MODULE_SIG_FORCE 未开
CONFIG_DEBUG_INFO_BTF=y
CONFIG_SCHED_MC=y   CONFIG_SCHED_CLUSTER 未开   CONFIG_SCHED_SMT 未开
CONFIG_NR_CPUS=32   CONFIG_ARM64_VA_BITS=39
```

## 2. 内核侧 hmbird 是薄接口，不是调度器

真机内核里的 hmbird 符号只有这些：

```
B hmbird_dir                     （__ksymtab_hmbird_dir 已导出）
B hmbird_panic_blk
D hmbirdcore_debug
d hmbird_stat_fops
t hmbird_stats_open / hmbird_stats_show / hmbird_panic_handler
T __traceiter_android_vh_hmbird_init_task / _update_load / _update_load_enable
D __tracepoint_android_vh_hmbird_*（3 组）+ __SCK__tp_func_*
```

对比 `Numbersf/SCHED_PATCH` 的 `kernel/sched/hmbird/hmbird.c`（4314 行）：
里面是 `hmbird_dispatch_q` / `hmbird_rq` / `hmbird_ops` / `hmbird_pick_idle_cpu` /
`hmbird_update_task_ravg` / `hmbird_shadow_tick` 等**完整调度器**。

**两者不是同一种东西。整包移植补丁 `fengchi_oneplus_ace5_pro.patch` 已废弃。**

## 3. ext.c 没被删，scx_* 全在

真机内核全局符号：

```
scx_scheduler_tick  scx_notify_sched_tick  scx_pre_fork  scx_fork  scx_post_fork
scx_cancel_fork  sched_ext_free  scx_check_setscheduler  scx_tg_online
scx_ops_error_type  scx_debug_open  scx_switch_log  scx_get_md_info
scx_watchdog_workfn  scx_err_exit_workfn  scx_debug_show  scx_ops_disable_workfn
```

导出给模块的（`__ksymtab`）：`__scx_ops_enabled`、`scx_sched_rq_stats`、
`scx_get_md_info`、`scx_irq_work_lastq_ws`、`task_is_scx`、`set_sugov_tl_scx`，
外加 7 组 `android_vh_scx_*` 厂商 hook。

## 4. CPU 是 2+3+2+1 四簇

```
cpu0,1   2.2656G  cluster 0  cap=379
cpu2,3,4 3.1488G  cluster 1  cap=923
cpu5,6   2.9568G  cluster 2  cap=867
cpu7     3.3024G  cluster 3  cap=1024
policy0=0,1   policy2=2,3,4   policy5=5,6   policy7=7   gov=uag
```

`CLUSTER_SEPARATE_IDX (8)` 在 4 簇机器上是越界值，不能直接沿用。
（该常量在 `oplus_bsp_sched_ext.ko` 内部，内核侧不需要改。）

## 5. `oplus_bsp_sched_ext.ko` 的 126 个 UND 全部闭环

真机模块 `oplus_bsp_sched_ext.ko`（87,840 B，md5 `872fa4ad161e5d086c89c989d3e403d0`）
的 UND 符号 126 个，除 7 个由同组模块互相提供外，其余全部由内核提供：

| 缺失符号 | 提供者 |
|---|---|
| `register_walt_ops` / `sched_ravg_window` / `waltgov_cb_data` / `walt_rq` | `sched-walt.ko`（`__ksymtab` ✅） |
| `register_hmbird_sched_ops` | `oplus_bsp_sched_assist.ko`（FUNC GLOBAL 132B） |
| `msm_minidump_add_region` | `minidump.ko` |
| `get_hmbird_cpu_exclusive` | `oplus_bsp_game_opt.ko` |

**WALT 是模块化的**：`sched_walt.ko` 自带数据面，内核不需要 WALT。

## 6. OnePlusOSS 公开树 ≠ 真机源码

`android_kernel_common_oneplus_sm8650 @ oneplus/sm8650_b_16.0.0_ace_5`：

- `gki_defconfig`：`CONFIG_SLIM_SCHED=y` + `CONFIG_SCHED_CLASS_EXT=y`（无 HMBIRD）
- `kernel/sched/ext.c`：`EXPORT_SYMBOL` 0 处、`DECLARE_HOOK` 0 处、
  `ext_module_loaded` / `scx_notify_sched_tick` / `task_is_scx` / `scx_sched_rq_stats` 全 0 处

公开树是"去一加化"的精简版，真机是完整版。

## 7. 构建产物符号覆盖（接口路线）

`ILH_FENGCHI_PORT` 构建的 `Image`（36,645,376 B，md5 `9099249d7a86bb6d9c16dc2e55a9d467`）：

- 126 个 UND 命中 **119**，剩余 7 个为模块互供（见上表）
- 含 `hmbird_dir` / `hmbirdcore_debug` / `hmbird_stats_open` / `hmbird_stats_show` /
  3 组 `android_vh_hmbird_*` / `ext_module_loaded` / `scx_sched_rq_stats` / `task_is_scx`

**结论：接口路线产物的符号面已经满足原厂整套调度模块，不需要 4314 行 hmbird 补丁。**

## 8. boot.img 打包必须保证 AVB0 结构完整

原厂 boot（16.0.7.200）：`kernel_size=35,695,104` → 结束 35,699,200，
`AVB0` 在 **35,700,736**，vbmeta 2496 B，末尾 64 B 为 AVBf footer。

新内核 36,645,376 B 比原厂大 950 KB，**直接 in-place 写 kernel 会碾平 AVB0**，
bootloader 找不到 vbmeta → 直接进 fastboot。

正确做法（`scripts/gen-boot.py`）：kernel 写 4096 起，vbmeta 搬到
`align_up(4096+kernel_size,4096)`，重写 AVBf footer，按分区大小补零。

**自校验**：用原厂 kernel 走同一流程重建，得到 md5 `33edf02c858db8f3a471bbba4346db92`，
与原厂 boot.img 逐字节一致。

## 9. 采集脚本

`scripts/kf-collect.sh`：一次性采集 config / kallsyms / BTF / 拓扑 / 模块 / dmesg / boot 头。
