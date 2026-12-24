# Ace 5（sm8650 / 6.1.141）风驰移植：真实源码实验与审计

## 0. 环境与对象

- 真实源码：`OnePlusOSS/android_kernel_common_oneplus_sm8650`，分支 `oneplus/sm8650_b_16.0.0_ace_5`（稀疏检出 73MB，只取补丁涉及目录）
- 待验证补丁：`patches/fengchi/oneplus_ace5_b.patch`（43 文件，含新增 `kernel/sched/hmbird/` 10 个文件）
- 对照补丁：上游风驰补丁仓库（`UP_SRC_SCHED`）的 `sm8750`（`fengchi_oneplus_ace5_pro.patch`，74 文件）、`sm8735`（`fengchi_oneplus_nord_6.patch` / `fengchi_oneplus_turbo_6.patch`）

## 1. 应用实验（真实源码，不是静态推断）

| 补丁 | 文件数 | 零模糊可打 | 失败 | 说明 |
|---|---|---|---|---|
| 本仓库移植版 `oneplus_ace5_b.patch` | 43 | **43** | 0 | `git apply --check` rc=0；实际 apply rc=0，仅 2 处行尾空行告警 |
| 上游 `sm8750` Ace5Pro 版 | 74 | 32 | 41 | 失败含 `core.c` / `ext.c` / `sched.h` / `gki_defconfig` / `msm_drv.c` |
| 上游 `sm8735` Nord 6 版 | — | — | 全部 | 补丁头前缀是反的（`diff --git b/… a/…`），正打报 No such file；反打 `tick-sched.c` / `sched.h` 仍失败 |

结论：**拼接不可行**。上游任何一份单独或组合都无法在 6.1 树上完整落地，本仓库这份是当前唯一“整份可打”的版本。

## 2. 缺哪些上游文件、要不要补

本地缺 34 个文件，其中代码/配置类 24 个，实际只有两个可能相关：

| 文件 | 情况 | 结论 |
|---|---|---|
| `init/Kconfig` | 上游 hunk 在 6.1 树上下文漂移，打不上 | 不需要：`CONFIG_HMBIRD_SCHED` 已由 `gki_defconfig` 直接开 |
| `kernel/bpf/bpf_struct_ops_types.h` | 6.1 树里**没有这个文件**（6.2+ 才引入） | 不存在也就无从拼，且 hmbird 代码不使用 `bpf_struct_ops` |
| `tools/sched_ext/*` | 用户态示例 | 与内核无关 |

## 3. 结构审计（针对“能编过但不开机”的常见坑）

| 检查项 | 实测 | 结论 |
|---|---|---|
| `task_struct` oem 槽位 | 共 6 格（0–5）；`OTS_IDX=0`，`HMBIRD_TS_IDX=1`；全树无其它 `android_oem_data1[1]` 使用者 | 不冲突 |
| `struct rq` oem 槽位 | 共 16 格（0–15）；`HMBIRD_OPS_IDX=14`、`HMBIRD_RQ_IDX=15`；树内无其它使用者 | 正好用满最后两格，不越界 |
| 编译单元 | `Makefile` 新增 `obj-y += ext.o`；`build_policy.c` 去掉 `#include "ext.c"`，改包含 5 个 hmbird `.c` | 不重复编译、`ext_sched_class` 仅一处定义 |
| 兼容符号 | `task_is_scx` / `non_ext_task` / `scx_get_md_info` 由 `ext.c` 定义并 `EXPORT_SYMBOL_GPL`（补丁所加）；`scx_switched_all` 为 `ext.h` 宏；`scheduler_tick_no_balance` / `stop_shadow_tick_timer` 由 `hmbird_shadow_tick.c` 提供 | 无悬空符号 |
| 调度类链 | `vmlinux.lds.h` 在 fair 与 ext 之间插入 `__hmbird_sched_class`，与 `sched_init()` 的 `sched_class_above(hmbird, ext)` 断言一致 | 顺序自洽 |
| 运行时默认 | `hmbird_enabled()` 读 `__hmbird_ops_enabled`，默认关闭；但 `hmbird_pre_fork()` 对每个 fork 任务 `kmalloc` 一份 entity | 默认不影响调度行为，只有内存开销 |

## 4. 无法在此环境完成的验证

本环境为 2 核 / 3GB 内存 / 9.6GB 可用磁盘，且无 aarch64 工具链（无 clang、无 `aarch64-linux-gnu-gcc`），**无法编译 arm64 GKI 内核**（通常需要 ~20GB 磁盘 + 16GB 内存）。因此本文所有结论停留在“应用级 + 结构级”，编译与真机开机必须由 CI / 真机给出。

## 5. 归因实验（新增开关）

`build.yml` 新增 `vars.HMBIRD_ENABLE`：

- `1`（默认）：风驰补丁应用 + `CONFIG_HMBIRD_SCHED=y`（正常移植构建）
- `0`：补丁全留、只把 `CONFIG_HMBIRD_SCHED` 改为 not set（对照构建）

判定表：

| 原样（=1） | 对照（=0） | 结论 |
|---|---|---|
| 不开机 | 能开机 | 补丁代码本身可用，问题在 hmbird 运行时（`hmbird_pre_fork` / shadow tick / msm_drv 调用） |
| 不开机 | 不开机 | 与 hmbird 无关，查 KPM 改写 Image、boot 打包、版本串 |
| 能开机 | 能开机 | 原问题为偶发或旧包，重新全量验证 |

取开机日志：`adb shell su -c "cat /sys/fs/pstore/console-ramoops*"`，或从 recovery 取 `/sys/fs/pstore/`。

---

## 结论更新：风驰在原厂是模块，不是内核代码

用原厂 `boot.img` 解出的内核 BTF + kallsyms 复核后，前面的分析需要修正：

1. `oplus_bsp_sched_ext.ko` 的调试字符串暴露源码路径 `../vendor/oplus/kernel/cpu/sched_ext/hmbird/hmbird_misc.c`
   —— 风驰调度核心以厂商外部模块形式发布，公开内核源码里没有。
2. 原厂内核只提供框架与导出符号：`hmbird_dir`、`ext_module_loaded`、`scx_sched_rq_stats`、`__scx_ops_enabled`、
   `non_ext_task`、`scx_irq_work_lastq_ws`、`task_is_scx`、`scx_get_md_info`，以及 9 个 scx/hmbird tracepoint。
3. 模块 127 个导入符号里，120 个来自内核，7 个来自隔壁模块（`sched-walt` / `minidump` / `sched_assist`），
   其中 `register_hmbird_sched_ops`、`get_hmbird_cpu_exclusive` 由 `oplus_bsp_sched_assist.ko` 提供，
   **不归内核管**，所以移植补丁里不需要实现它们。
4. 结构体 `hmbird_rq`(248) / `hmbird_entity`(280) / `hmbird_dispatch_q`(96) / `hmbird_sched_rq_stats`(56) /
   `hmbird_sched_task_stats`(64) 已从 BTF 还原（见仓库根 `fengchi-abi-stock.h`），与本仓库补丁里的定义逐字段一致
   —— ABI 同代，结构体不是不开机的原因。

因此现在的默认方案（`VENDOR_EXT_ABI=1` + `VENDOR_ABI_BYPASS=1` + `HMBIRD_ENABLE=0`）是：
内核只补符号壳，风驰交给原厂模块；把 6.6 hmbird 编进内核只在 `HMBIRD_ENABLE=1` 时走，作为可选路径。
