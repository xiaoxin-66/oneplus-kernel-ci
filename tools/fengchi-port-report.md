# Ace 5（sm8650 / 6.1.141）风驰移植报告

对象：`oneplus_ace5_b`，源码 `OnePlusOSS/android_kernel_common_oneplus_sm8650`，分支按设备表前缀动态发现的真实分支 `oneplus/sm8650_b_16.0.0_ace_5`（GitHub 上没有 `oneplus/sm8650` 这个分支名，表里那列是前缀）。

## 一、哪个上游补丁最能移植过来

把上游 `SCHED_PATCH` 的全部补丁对同一棵 Ace 5 源码做 `patch -p1 --dry-run -F 3`，按「hunk 命中率」排序（F3 是最宽的模糊度）：

| 上游补丁 | 去重后等价 | hunk 成功 | hunk 失败 |
|---|---|---|---|
| `fengchi_oneplus_13_global` | 仅此一个 | **76 / 80** | 4 |
| `fengchi_oneplus_ace5_pro` / `fengchi_oneplus_13` | 同一份（md5 相同） | 75 / 80 | 5 |
| `fengchi_oneplus_ace5_pro_b` / `_13_b` / `_13t_b` / `_ace_6` / `_pad_2_pro_b` / `_pad_3_b` | 同一份 | 72 / 78 | 6 |
| `fengchi_oneplus_13s` / `_13t` | 同一份 | 72 / 80 | 8 |
| `fengchi_oneplus_13s_b` | 仅此一个 | 72 / 80 | 7 |
| `fengchi_oneplus_pad_2_pro` / `_pad_3` | 同一份 | 36 / 58 | 22 |

**结论：`fengchi_oneplus_13_global` 最贴合**，只剩 4 处不匹配，选它做移植基线。

（顺带说明为什么现在包里“没有风驰”：`Feature Compatibility Guard` 只要源码里出现 `config SCHED_CLASS_EXT` 就直接走 scx 直通、一个补丁都不打。Ace 5 的 6.1 树自带 sched_ext，所以永远短路到 scx，产物名却还带 `_FENGCHI_SCX`。这次已改成：**仓库里有本机型移植补丁时优先走 port**。）

## 二、4 处不匹配的原因与处理

| 位置 | 原因 | 处理 |
|---|---|---|
| `include/linux/sched.h` task_struct KABI 段 | 上游要把 `ANDROID_KABI_RESERVE(1)(2)` 换成 `CONFIG_SLIM_SCHED` 下的 `sched_prop` / `scx` 字段 | Ace 5 树**已经有**（编号是 `ANDROID_KABI_USE(2)(3)`，1 被 `saved_state` 占了）→ 该 hunk **直接丢弃**，不改 |
| `kernel/sched/core.c` `__do_set_cpus_allowed()` | 上游是 6.6 版本：`struct affinity_context *ctx`，并且已移除 `SCHED_CHANGE_BLOCK` 宏 | Ace 5 的 6.1 仍是 `(p, new_mask, flags)` + `SCHED_CHANGE_BLOCK`，语义等价 → 该 hunk **丢弃**，保留原逻辑 |
| `kernel/sched/core.c` `rt_mutex_setprio()` | 同上，上游是把 `SCHED_CHANGE_BLOCK` 展开成显式 dequeue/put_prev/enqueue | 同上 → **丢弃** |
| `kernel/sched/core.c` `scheduler_tick()` | 上游要把 `scx_notify_sched_tick()` 换成 hmbird，并在 CONFIG_SMP 段里用 `hmbird_enabled()` 门控 | **必须改**（ext.c 被删了，scx 接口不存在了）→ 已按 6.1 手工改：`hmbird_notify_sched_tick()`、`if (!hmbird_enabled())` 门控；上游那句 `scheduler_tick_handler(NULL, NULL)` **保留**（该函数是补丁自带的 `kernel/sched/hmbird/hmbird_shadow_tick.c` 实现的 shadow tick 钩子，头文件已被 core.c 引入，6.1 上合法） |
| `kernel/sched/ext.c` 整文件删除 | 上游删的是它自己那版 ext.c（3978 行），和 6.1 的 ext.c 内容不同，`patch` 没法按内容删 | 直接删文件；`build_policy.c` 里 `#include "ext.c"` 已被补丁换成 hmbird 的 5 个 .c，链路是通的 |

另外 `init/Kconfig` 的 `CONFIG_SCHED_CLASS_EXT` 段、`kernel/Kconfig.preempt` 新增 `config HMBIRD_SCHED`、`gki_defconfig`/`defconfig` 打开 `CONFIG_HMBIRD_SCHED=y`，这些 hunk 都正常命中。

## 三、验证到什么程度

已做：

- `patch -p1 -F 0`（**零模糊**）打在干净源码上：**exit 0，0 个 FAILED，0 个 .rej**。
- 抽样确认：`kernel/sched/ext.c` 已删除、`scheduler_tick()` 里是 `hmbird_notify_sched_tick()`、`core.c` 里已无任何 `scx_` 引用。
- 产物名会变成 `_FENGCHI_PORT`，不再用会误导的 `_FENGCHI_SCX`。

没做（重要）：

- **没有编译验证**。这个环境里没有 aarch64 工具链 + defconfig，编不了内核。所以这只是「能干净打上去」的移植，不是「一定能编过」。
- 第一次跑 CI 时如果编译报错，报错点会直接指向 hmbird 与 6.1 API 的差异，按错误逐个改就行；`check_rejects.sh` 会在打补丁阶段先拦截半残状态，不会产出带病包。

## 四、怎么用

仓库里放好 `patches/fengchi/oneplus_ace5_b.patch` 后，选 Ace 5 + 打开风驰开关，构建会走 port 路径并直接用这份补丁（`-F 3`，有 reject 直接失败）。产物名后缀 `_FENGCHI_PORT`。

想回退到“不真打补丁、只靠 vendor 的 sched_ext”：把该补丁文件移走即可，逻辑会自动回到 scx 直通。
