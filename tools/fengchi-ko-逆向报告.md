# 逆向 oplus_bsp_sched_ext.ko：Ace 5 上风驰到底在哪一层

被分析文件（用户提供，来自 Ace 5 ColorOS 16）：
- `oplus_bsp_sched_ext.ko`（86KB）
- `oplus_bsp_game_opt.ko`（284KB）

工具：`readelf -sW` / `readelf -x __versions` / `strings`（未 strip，符号完整）

## 一、关键发现：风驰在 Ace 5 上是“模块”，不是“内核内置”

模块调试字符串里保留了编译时的源码相对路径：

```
../vendor/oplus/kernel/cpu/sched_ext/hmbird/hmbird_misc.c
```

即风驰（HMBIRD）的调度核心是以**外部模块**形式编译的，源码位于厂商树 `vendor/oplus/kernel/cpu/sched_ext/hmbird/`，不随内核源码公开。

模块自己实现的全局函数（`readelf` 中 GLOBAL + FUNC）：

| 符号 | 作用 |
|---|---|
| `sched_ext_init` / `sched_ext_exit` | 模块 init/exit |
| `hmbird_misc_init` / `hmbird_sysctrl_init` | hmbird 主体、sysfs/proc 控制 |
| `scx_shadow_tick_init` / `shadow_tick_timer_init` / `start_shadow_tick_timer` | shadow tick |
| `scheduler_tick_no_balance` | 关掉负载均衡的 tick（模块版） |
| `android_vh_tick_nohz_idle_stop_tick_handler` | tick 停止钩子（模块版） |
| `scx_cpufreq_init` / `scx_gov_update_cpufreq` / `set_sugov_tl_scx` | scx 版 cpufreq governor |
| `hmbird_skip_yield_handler` / `run_scx_irq_work_rollover` | yield 优化、irq_work |

模块依赖：`depends=sched-walt,oplus_bsp_game_opt,oplus_bsp_sched_assist,minidump`（少一个都加载不了）。

## 二、模块要求内核提供的符号（127 个导入符号中的风驰相关部分）

| 内核符号 | 用途 | 本仓库移植补丁 |
|---|---|---|
| `hmbird_dir` | 内核侧 proc/sysfs 根 | ✅ 有且有 `EXPORT_SYMBOL_GPL` |
| `non_ext_task` | scx 状态变量 | ✅ 已导出 |
| `task_is_scx` | 判断任务是否在 scx 类 | ✅ 已导出 |
| `scx_get_md_info` | 取 scx 元数据 | ✅ 已导出 |
| `__scx_ops_enabled` | scx 启用静态键 | ✅ 已导出 |
| `register_hmbird_sched_ops` | 模块把 sched ops 注册进内核 | ❌ 补丁里完全没有 |
| `get_hmbird_cpu_exclusive` | 独占核查询 | ❌ 补丁里完全没有 |
| `ext_module_loaded` | 标记模块已加载 | ❌ 补丁里完全没有 |

tracepoint（模块用 `register_trace_*` 挂载，内核必须 `EXPORT_TRACEPOINT_SYMBOL_GPL`）：

`android_vh_hmbird_init_task`、`android_vh_hmbird_update_load`、`android_vh_hmbird_update_load_enable`、`android_vh_scheduler_tick`、`android_vh_tick_nohz_idle_stop_tick`、`android_vh_get_util`、`android_rvh_before_do_sched_yield`

补丁定义了其中 4 个（`__tracepoint_...` 有出现），但**没有任何 `EXPORT_TRACEPOINT_SYMBOL_GPL`**，模块拿不到符号即 `Unknown symbol`。

## 三、加载条件（比符号更硬的一道门）

```
vermagic=6.1.141-android14-11-o-g28503fa74f29 SMP preempt mod_unload modversions aarch64
__versions 条目数：127（sched_ext）/ 124（game_opt）
```

- `modversions` 说明内核开启 `CONFIG_MODVERSIONS`，每个导入符号都带 CRC（例：`cpu_number` 的 CRC 是 `0xd3acb9f8`）。
- 自编译内核即便源码/config 完全相同，`module_layout` 与结构相关符号的 CRC 也会变 → 模块拒绝加载并打印 `disagrees about version of symbol module_layout`。
- `-g28503fa74f29` 是厂商内部提交号，公开仓的分支 HEAD 不是这个哈希 → vermagic 字符串也对不上。

**结论：只要这两项不解决，原厂模块一个都装不上；而 ColorOS 开机早期依赖 minidump / sched-walt / game_opt / sched_assist，加载失败就表现为卡第一屏或无限重启——这与“风驰代码写错”是两回事。**

## 四、两条可选路线

### 路线 A（推荐）：内核只提供框架，风驰交给原厂模块

1. 内核保留 `kernel/sched/ext.c`（sched_ext 本体），补 4 个导出：保留现有 4 个 + 增加 `ext_module_loaded`；
2. 新增 `register_hmbird_sched_ops()`、`get_hmbird_cpu_exclusive()` 两个包装，供模块注册 ops；
3. 导出 7 个 tracepoint；
4. **不把 6.6 的 `kernel/sched/hmbird/*` 编进内核**（避免与模块同名函数 `scheduler_tick_no_balance`、`android_vh_tick_nohz_idle_stop_tick_handler` 双份实现）；
5. 解决加载门：`LOCALVERSION` 对齐成 `-android14-11-o-g28503fa74f29`，并把 `kernel/module/version.c::check_version()` 打补丁恒返回 0（保留 vermagic 里的 `modversions` 词，不改 `CONFIG_MODVERSIONS`）。

### 路线 B（当前做法）：内核内置整套 hmbird

必须同时满足：①屏蔽 CRC 校验；②补齐上面 3 个缺失符号；③处理与模块同名函数的冲突；④模块仍需能加载（否则 `depends` 链断）。改动面比 A 大，且两套调度实现同时存在，稳定性差。

## 五、还缺的输入

要正确实现 `register_hmbird_sched_ops()`、`get_hmbird_cpu_exclusive()`、`ext_module_loaded` 的**原型与语义**，需要原厂内核的 BTF 或符号表：

- 原厂 `boot.img`（解出 vmlinux，`vmlinux-to-elf` 恢复 kallsyms + `bpftool btf dump`）
- 或真机上 `/sys/kernel/btf/vmlinux`

没有它只能写“形状对、语义空”的桩：模块能加载、能开机，但风驰不生效。
