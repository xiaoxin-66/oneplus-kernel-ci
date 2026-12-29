# 风驰（HMBIRD）移植补丁目录

## 2026-12-26 新增：`ace5-hmbird-interface.patch`（接口补丁）

默认的 `STOCK_SCHED=1` 路线不再只靠「符号壳」糊过去，内核会真补接口：

| 补丁 | 字节 | 做什么 | 打在 |
|---|---|---|---|
| `ace5-hmbird-interface.patch` | 271742 | hmbird 业务代码整包移进内核，然后删原厂 ko | `kernel_platform/common` |
| `ace5-hmbird-interface.patch` | 12141 | 只补 10 个符号 + 3 个 tracepoint，策略仍由原厂 ko 跑 | `kernel_platform/common` |

接口补丁由 `Feature Compatibility Guard` 自动打（`repo sync` 之后、`bazel` 之前），
先 `patch -p1 -F0 --dry-run` 试、通过才实打，任何一步不成立就 warning 并回落符号壳，不会让构建失败。
成功了会设 `HMBIRD_IFACE_APPLIED=1`，`Vendor Ext ABI Compat` 随即跳过，避免重复定义。
仓库变量 `HMBIRD_IFACE=0` 可关闭。

**为什么打在 common**：`pineapple.bzl` 的 `define_msm_la(variant="gki")` 走 `define_abi_targets=True`，
`_define_image_build` 里 `build_boot = False if define_abi_targets else True` ——
**boot.img 的内核直接取 `//common:kernel_aarch64`**，msm-kernel 只编 vendor 模块（含 `sched-walt.ko`）。
只有 common 的 `gki_defconfig` 带 `CONFIG_SCHED_CLASS_EXT=y` / `CONFIG_SLIM_SCHED=y`。

**和整包补丁互斥**：要重回内核内置风驰就设 `HMBIRD_MODE=patch`（走 `ace5-hmbird-interface.patch`），
默认 auto/stock 走接口补丁。

---

> **2026-12-25 起本目录不再默认生效**：Ace 5（`oneplus_ace5_b` / `oneplus_ace5`）在前置检查里被判成
> `STOCK_SCHED=1`，`SUP_HMBIRD=0`、`SCHED_MODE=stock`，勾不勾 `SCHED_HMBIRD` 都不会打这里的补丁，
> 也不再校验补丁文件是否存在。风驰改回由原厂 `oplus_bsp_sched_ext.ko` 提供
> （符号壳 `VENDOR_EXT_ABI=1` + 定向改 4 个 `__kcrctab`，见 `tools/patch_crc_targeted.py`）。
> 补丁文件与下面所有记录仍然保留，要走回内核内置只需把守卫里的 `STOCK_SCHED=1` 那行删掉（恢复 `PORT_FILE=1`）。
>
> 历史说明（`HMBIRD_ENABLE=1` 时代）：`HMBIRD_ENABLE=1`（仓库变量，默认值）且勾选 `SCHED_HMBIRD` 时，
> `Apply SCHED_HMBIRD` 会打这里的补丁，内核自带风驰（ci41 实测可开机、有 scx）。
> 想改回「风驰交给原厂 `oplus_bsp_sched_ext.ko`」就把 `HMBIRD_ENABLE` 设成 `0`，
> 此时整步被跳过，符号壳由 `scripts/hmbird-compat.py` 补（该兼容层只在 `HMBIRD_ENABLE!=1` 时执行）。

当前 `ace5-hmbird-interface.patch` 是 **ci41 实机可开机那一份**（271742 字节，md5 `0730d7212723e1a2b93102d491743db1`，44 个文件）。

和之前 270115 字节的 ci34 版相比，它多改了 `include/linux/sched/ext.h`，这一处是能不能开机的关键：

| 项 | ci34 版（43 文件） | ci41 版（44 文件） |
|---|---|---|
| `sched_prop` 放哪 | `task_struct` 里，靠 `#if defined(CONFIG_SLIM_SCHED) \|\| defined(CONFIG_SCHED_CLASS_EXT)` 抢 KABI slot 2 | 挪进 `struct sched_ext_entity`（`ext.h`），`task_struct` 在 `SCHED_CLASS_EXT` 下只用 slot 2 放 `scx`、slot 3 改 `RESERVE` |
| 对 SLIM_SCHED 的依赖 | 必须同时开 SLIM 才能编过 | 补丁顺手删掉 `CONFIG SLIM_SCHED` 选项，不再依赖它 |
| 原厂模块符号 | 未导出 `iso_masks` | `iso_masks`、`ext_module_loaded` 都 `EXPORT_SYMBOL_GPL` |
| 运行期引用 | `p->sched_prop` | `p->scx->sched_prop` / `top_task_prop` / `running_at` / `gdsq_idx` / `dsq_sync_ux` |

已在真实源码（`OnePlusOSS/android_kernel_common_oneplus_sm8650` 分支 `oneplus/sm8650_b_16.0.0_ace_5`）上核对：
`patch -p1 -F 0` 44/44 文件全部通过，**零模糊、零 reject**。

上游 SCHED_PATCH 只提供 `mt6991` / `sm8735` / `sm8750` 三条 CPU 分支，
一加 Ace 5（非 Pro，sm8650）没有对应补丁，走「移植」路径。

已提供 `ace5-hmbird-interface.patch`（按 6.1.141 / sm8650 手工移植，基线是上游 `fengchi_oneplus_13_global`，零模糊可打、无 reject）。

查找顺序（有本机型补丁时**优先走 port**，不再被「源码里有 sched_ext」短路成 scx 直通）：

1. **本目录下的 `<机型>.patch`**（优先）
   例如 `ace5-hmbird-interface.patch`，即针对 Ace 5 源码手工调整好的风驰补丁。
   放进来就会被直接用，`patch -p1 -F 3` 应用后若有 reject 会直接失败，不会产出半残内核。
2. 没有本机型补丁时，退回用 `fengchi_oneplus_ace5_pro_b.patch`（Ace 5 Pro 原版）做 fuzz 移植，
   能完整应用视为移植成功；留下 reject 就停在那一步并列出 `.rej` 文件，
   这时把 reject 内容按 Ace 5 源码改好、导出成本目录的 `ace5-hmbird-interface.patch` 再跑即可。

命名规则：`fengchi_<FILE>.patch`，`FILE` 就是表单里选的机型值（`_bak` 会被去掉）。

## 进游戏就关机重启（Ace 5，2026-12-25）

补丁本身能开机，但**一进游戏就关机重启**。原因不在「开机路径」，而在「只有游戏里才走」的那几条：

风驰在待机时几乎不活跃——`scx_enable`、`yield_opt_params.enable`、`partial`/`isolate` 默认全是 0，
全部靠用户态在游戏启动时写 `/proc/hmbird_sched/*` 与 `cpu.hmbird.deadline` 打开。
所以崩点集中在用户态把风驰拉起来之后的热路径：

| 函数 | 缺陷 | 现象 |
|---|---|---|
| `task_is_top_task` / `get_top_task_prop` / `reset_top_task_prop`（`include/linux/sched.h` 内联） | `get_hmbird_ts(p)` = `p->android_oem_data1[1]`，未初始化/已释放时是 `NULL`，直接解引用 | tick / 抢占路径 page fault |
| `is_critical_system_task`（`hmbird.c`） | 同上，且它每个 tick 都被 `check_preempt_curr_hmbird` 调 | 同上 |
| `find_idx_from_task`（`hmbird.c`）绑核分支 | `cpumask_any()` 空掩码返回 `nr_cpu_ids`，这里直接 `return` 绕过 `done:` 的 idx 兜底 | 拿 `cpu` 当 `per_cpu(pcp_ldsq, cpu)` 下标 → 越界写 |
| `hmbird_change_rt_sched_prop`（`core.c` 的 `cpu_cgroup_attach`） | 只判 `!css`，没判 `css->cgroup->kn` | 游戏切 cgroup 时 `strcmp(NULL)` |
| `cgroup_read_hmbird_deadline`（`core.c`） | `u8 i` + `i < 0` 死代码 + 不校验 `kn->id` 就索引 `cgroup_ids_table` | 读 `cpu.hmbird.deadline` 越界 |

修法不是改这份补丁文件（它要和 ci41 那份保持可开机基线一致），而是构建期就地加固：
`tools/hmbird-guard.py <内核源码根>`，由 `Harden HMBIRD` 步骤在 `Apply SCHED_HMBIRD` 之后调用，
幂等（改过的函数带 `/* HMBIRD_GUARD:<id> */` 标记），任何一条关键规则没打上就 `exit 3`，不产出半加固内核。

`--game-safe 1`（默认，对应 `HMBIRD_GAME_SAFE=1`）另外关掉三条只在游戏里打开的机制：

- 心跳超时自动退出（`hb_timer` → `HMBIRD_FATAL_INFO_FN` → 异步关调度，游戏里用户态心跳一断就等于自废调度）
- `check_rq_for_timeouts` 里的 `|| watchdog_enable`（这个开关一开，所有任务都被判成卡死）
- 帧率感知 yield（`yield_opt`，游戏切帧率时和 deadline 抢占互相打）

`--cgroup-dl 0`（对应 `HMBIRD_CGROUP_DL=0`）连 cftype 和挂载钩子一起摘掉，只保留风驰调度本体，用来做二分。

## 修正记录

- **msm_drv.c（v2）**：初版从上游 6.6 抄来的那段在 `IS_ERR(priv->event_thread[i].worker)` 分支里写了
  `hmbird_set_sched_prop(ev_thread->worker->task, SCHED_PROP_DEADLINE_LEVEL3)`，而 6.1 的 `msm_drm_init()`
  里**没有 `ev_thread` 这个变量**（那是 6.6 的写法），会直接编译失败；而且放在错误分支里 worker 必为 NULL。
  现已改成在 `sched_set_fifo(priv->event_thread[i].worker->task)` 之后、用
  `priv->event_thread[i].worker->task` 设置。补丁仍是 `patch -p1 -F 0` 零模糊、无 reject（73 个文件）。

- **include/linux/sched.h（v3）**：`hmbird_set_sched_prop` / `hmbird_get_sched_prop` 等一整套 inline 原先被插进了
  `task_nice` 的 kernel-doc 注释块里（`/**` 之后、`*/` 之前），整段处于注释状态、等于没定义，
  于是 `kernel/sched/core.c` 里 `#ifdef CONFIG_HMBIRD_SCHED` 内的调用报
  `call to undeclared function 'hmbird_set_sched_prop'`。现已把该块整体搬到 `task_nice()` 函数体之后
  （注释闭合之后），`#ifdef CONFIG_HMBIRD_SCHED` 与 `#endif` 成对，仍 73 文件、零 reject。

## 2026-12-29：对齐 Android 17 的 6.1.157 源码

Ace 5 的 17 系统源码走官方同板分支 `oneplus/sm8650_b_16.0.0_oneplus_13r`（6.1.157）。
`oneplus_ace5_b.patch` 已按它重锚 4 个文件：`include/linux/sched.h`（6.1.157 新增的 `task_dma_buf_info` KABI 槽 / `CONFIG_HMBIRD_SCHED` 分支）、`include/trace/hooks/sched.h`、`kernel/sched/vendor_hooks.c`、`android/abi_gki_aarch64_oplus`（尾部上下文）。6.1.141 的版本在 git 历史里。
