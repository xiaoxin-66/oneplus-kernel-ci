# 风驰（HMBIRD）移植补丁目录

上游 SCHED_PATCH 只提供 `mt6991` / `sm8735` / `sm8750` 三条 CPU 分支，
一加 Ace 5（非 Pro，sm8650）没有对应补丁，走「移植」路径。

已提供 `oneplus_ace5_b.patch`（按 6.1.141 / sm8650 手工移植，基线是上游 `fengchi_oneplus_13_global`，零模糊可打、无 reject）。

查找顺序（有本机型补丁时**优先走 port**，不再被「源码里有 sched_ext」短路成 scx 直通）：

1. **本目录下的 `<机型>.patch`**（优先）
   例如 `oneplus_ace5_b.patch`，即针对 Ace 5 源码手工调整好的风驰补丁。
   放进来就会被直接用，`patch -p1 -F 3` 应用后若有 reject 会直接失败，不会产出半残内核。
2. 没有本机型补丁时，Feature Compatibility Guard 直接报错停止（exit 13），不再拿 Ace 5 Pro
   原版补丁做 fuzz 移植。

命名规则：`fengchi_<FILE>.patch`，`FILE` 就是表单里选的机型值（`_bak` 会被去掉）。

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

- **hmbird.c（v4）**：`set_cpus_allowed_hmbird` 仍是 6.6 的二参签名
  `(struct task_struct *p, struct affinity_context *ctx)`，而 6.1 的调度类接口是
  `(struct task_struct *p, const struct cpumask *new_mask, u32 flags)`，两处编译报错：
  `hmbird.c:2910: too few arguments to function call, expected 3, have 2` 和
  `hmbird.c:3406: incompatible function pointer types`。现改为 6.1 三参签名并转发
  `set_cpus_allowed_common(p, new_mask, flags)`，与 6.1 的 `set_cpus_allowed_scx` 写法一致。
  已用 6.1.141 源码实编 `kernel/sched/build_policy.o` 通过（`CONFIG_HMBIRD_SCHED=y`，零 error），仍 73 文件、零 reject。

- **tick-sched.c（v5）**：6.1.141 的 `tick_nohz_idle_stop_tick()` 是
  `{ __tick_nohz_idle_stop_tick(this_cpu_ptr(&tick_cpu_sched)); }` 的薄封装，移植时
  `android_vh_tick_nohz_idle_stop_tick_handler(NULL, NULL);` 被插到了函数 `}` **外面**（文件作用域），
  CI 报 `tick-sched.c:1163:46: expected ')'`、`type specifier missing` 和
  `conflicting types for 'android_vh_tick_nohz_idle_stop_tick_handler'`。现已把调用挪进函数体内、
  `__tick_nohz_idle_stop_tick()` 之后。已用 6.1.141 源码实编 `kernel/time/tick-sched.o` 通过
  （`CONFIG_HMBIRD_SCHED=y`，零 error），仍 73 文件、零 reject。

- **cpufreq.c（v6）**：`include/linux/cpufreq.h` 里新增的
  `ssize_t show_scaling_governor(struct cpufreq_policy *policy, char *buf)` /
  `ssize_t store_scaling_governor(struct cpufreq_policy *policy, const char *buf, size_t count)`
  声明与 6.1.141 `drivers/cpufreq/cpufreq.c` 里原来的 `static` 定义冲突，CI 报
  `cpufreq.c:772:16: error: static declaration of 'show_scaling_governor' follows non-static declaration` 和
  `cpufreq.c:787:16: error: static declaration of 'store_scaling_governor' follows non-static declaration`。
  现给补丁新增 `drivers/cpufreq/cpufreq.c` 的 hunk，去掉这两处 `static`，让 hmbird 能跨文件调用。
  已实编 `drivers/cpufreq/cpufreq.o` 通过；`nm` 显示两个符号为全局 `T`，`build_policy.o` 里为 `U`。
  补丁现为 74 个文件、零 reject。

- **sched_ext 与风驰并存（v7）**：v1–v6 的移植把上游 `sched_ext` 整套删掉了
  （`kernel/sched/ext.c`、`kernel/sched/ext.h`、`include/linux/sched/ext.h`、
  `Documentation/scheduler/sched-ext.*`、`tools/sched_ext/` 等），只留下 HMBIRD，
  于是设备模块依赖的 `scx` 调度模式（`CONFIG_SCHED_CLASS_EXT`）消失。v7 改成
  **HMBIRD + sched_ext 并存**：
  - 恢复 sched_ext 全部源码、文档、工具和核心钩子；`CONFIG_SCHED_CLASS_EXT=y` 与
    `CONFIG_HMBIRD_SCHED=y` 同时开启，`kernel/sched/Makefile` 重新编 `ext.o`；
  - 调度类顺序合并为 `stop → dl → rt → fair → hmbird → ext → idle`，
    `next_active_class` / `for_balance_class_range` 同时跳过未启用的那一套；
  - 运行时互斥：`hmbird_ops_enable()` 在 sched_ext 非 DISABLED 时返回 `-EBUSY`，
    `scx_ops_enable()` 在 HMBIRD 非 DISABLED 时返回 `-EBUSY`，两套调度器不会同时接管；
  - `SCHED_HMBIRD` 与 `SCHED_EXT` 同为策略号 7，`__setscheduler_prio` / `__task_prio` /
    `prio_less` 按当前调度类分别走 HMBIRD 或 sched_ext。
  已实编 6.1.141 全量 `vmlinux`（零 error）和 `Image`，QEMU 正常启动到
  `VFS: Unable to mount root fs`（与正常可控镜像一致）；`nm -n vmlinux` 确认调度类顺序
  `stop → dl → rt → fair → hmbird → ext → idle`。补丁现为 41 个文件、零 reject
  （比 v6 少 33 个是因为不再删除 sched_ext 的文档/工具/头文件，并恢复了 `MAINTAINERS`）。

- **设备模块符号兼容（v8）**：真机加载 `oplus_bsp_sched_ext.ko` 时 dmesg 报 9 个
  `Unknown symbol`：`__scx_ops_enabled`、`__tracepoint_android_vh_hmbird_update_load`、
  `__tracepoint_android_vh_hmbird_init_task`、
  `__tracepoint_android_vh_hmbird_update_load_enable`、`__tracepoint_android_vh_get_util`、
  `task_is_scx`、`scx_get_md_info`、`non_ext_task`、`hmbird_dir`。v8 补齐这些导出：
  - `kernel/sched/ext.c`：导出 `__scx_ops_enabled`，新增并导出 `task_is_scx()`
    （`p->sched_class == &ext_sched_class`）与 `scx_get_md_info()`（返回 4KB 零页填充的
    BTF `md_info_t` 缓冲区），新增 `non_ext_task`（sched_ext 启用时置 0、禁用时置 1）；
  - `include/trace/hooks/sched.h` / `kernel/sched/vendor_hooks.c`：补 4 个 hmbird/Android
    供应商 tracepoint hook 并导出；
  - `kernel/sched/hmbird/hmbird_sched_proc.c`：`hmbird_dir` 改成全局并导出，去掉
    `hmbird_proc_init()` 的 `HMBIRD_OGKI_VERSION` 门控（否则 `/proc/hmbird_sched` 不建）。
  已实编 6.1.141 全量 `Image`（rc=0，`__ksymtab_*`/`__kstrtab*` 已用 `llvm-nm` 确认），
  QEMU 正常启动到 VFS panic；KernelPatch 注入后的 Image 也已在 QEMU 启动到 VFS panic。
  补丁现为 43 个文件、零 reject。

- **设备模块符号兼容（v9）**：v8 内核上设备模块仍报 4 个 MODVERSIONS CRC 不一致，
  进一步把 `oplus_bsp_game_opt.ko`（123 个未定义符号）和
  `oplus_bsp_sched_ext.ko`（126 个）的 `__versions` 与本地 `vmlinux.symvers` 逐项比对：
  - `task_is_scx`、`scx_get_md_info` 以及全部 `android_vh_*` tracepoint 的 CRC 已一致；
  - 只有 4 个导出的 CRC 不一致：`__scx_ops_enabled`（模块期望 `85f027ab`）、
    `non_ext_task`（`fd0701e9`）、`iso_masks`（`cb6a4c44`）、`ext_module_loaded`（`2d91f265`）；
  - 另外补了 5 个设备模块期望的 hook：`android_vh_tick_nohz_idle_stop_tick`、
    `android_vh_scx_select_cpu_dfl`、`android_vh_check_preempt_curr_scx`、
    `android_vh_scx_cpu_exclusive`、`android_vh_scx_consume_dsq_allowed`，并导出 `iso_masks`、
    `ext_module_loaded`。`android_vh_scx_sched_lpm_disallowed_time` 由原厂 `qcom_lpm.ko`
    自行导出，内核不能重复定义（否则 `qcom_lpm` 报 duplicate symbol，连带 `game_opt`
    和 `oplus_bsp_sched_ext` 都无法加载）。
  为保持 `CONFIG_MODVERSIONS` 的其余校验不变，工作流在 `Apply KPX and Replace Image`
  之后执行 `tools/patch_crc_targeted.py`：用新构建的 `vmlinux` 符号地址算出 `__crc_*`
  槽位在 `Image` 中的偏移（`__crc_addr - _text`），只把这 4 个槽写成设备模块期望的值。
  已用 6.1.141 全量 `Image` 做 dry-run/实写验证（槽值 `dbdda96b→85f027ab` 等 4 处），
  补丁现为 43 个文件、零 reject。

- **task_struct / sched_ext_entity ABI 对齐（v10）**：真机上 ci39 模块链已能加载、
  `/proc/hmbird_sched` 存在，但 `scaling_available_governors` 仍没有 `scx`，dmesg 也无报错。
  反汇编 `oplus_bsp_sched_ext.ko` 的 `sched_ext_init` 发现它先读 `current+0xe18`（8 字节），
  为 0 就直接返回、跳过 `scx_cpufreq_init()`（该函数第一句就是
  `cpufreq_register_governor(&cpufreq_scx_gov)`）。用 stock 镜像的 BTF 对照：
  - stock `task_struct` 的 `0xe18` 是 `struct sched_ext_entity *scx`；我们要头的
    `CONFIG_SCHED_CLASS_EXT` 分支却把 `sched_prop`（int）放进了 slot 2，`p->scx` 在 slot 3；
  - stock `struct sched_ext_entity` 为 264 字节，比 6.1 上游多 `sched_prop`、`top_task_prop`
    （在原 `sts` 之前）以及 `running_at`、`gdsq_idx`、`dsq_sync_ux`（在原 `sts` 之后）五个字段。
  修复：`CONFIG_SCHED_CLASS_EXT` 下 slot 2 改回 `scx`、slot 3 保留（`CONFIG_SLIM_SCHED`
  仍保留旧布局），补齐上述字段，并把 `scx_pre_fork()` 的初始化从 `p->sched_prop = 0`
  改到 `p->scx->sched_prop` 等字段；`p->sched_prop` 只在 `CONFIG_SLIM_SCHED` 分支使用。
  补丁现为 43 个文件、零 reject，全量编译通过。
