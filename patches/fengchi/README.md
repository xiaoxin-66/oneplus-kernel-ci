# 风驰（HMBIRD）移植补丁目录

> **本目录默认生效**：`HMBIRD_ENABLE=1`（仓库变量，默认值）且勾选 `SCHED_HMBIRD` 时，
> `Apply SCHED_HMBIRD` 会打这里的补丁，内核自带风驰（ci41 实测可开机、有 scx）。
> 想改回「风驰交给原厂 `oplus_bsp_sched_ext.ko`」就把 `HMBIRD_ENABLE` 设成 `0`，
> 此时整步被跳过，符号壳由 `scripts/hmbird-compat.py` 补（该兼容层只在 `HMBIRD_ENABLE!=1` 时执行）。

当前 `oneplus_ace5_b.patch` 是 **ci41 实机可开机那一份**（271742 字节，md5 `0730d7212723e1a2b93102d491743db1`，44 个文件）。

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

已提供 `oneplus_ace5_b.patch`（按 6.1.141 / sm8650 手工移植，基线是上游 `fengchi_oneplus_13_global`，零模糊可打、无 reject）。

查找顺序（有本机型补丁时**优先走 port**，不再被「源码里有 sched_ext」短路成 scx 直通）：

1. **本目录下的 `<机型>.patch`**（优先）
   例如 `oneplus_ace5_b.patch`，即针对 Ace 5 源码手工调整好的风驰补丁。
   放进来就会被直接用，`patch -p1 -F 3` 应用后若有 reject 会直接失败，不会产出半残内核。
2. 没有本机型补丁时，退回用 `fengchi_oneplus_ace5_pro_b.patch`（Ace 5 Pro 原版）做 fuzz 移植，
   能完整应用视为移植成功；留下 reject 就停在那一步并列出 `.rej` 文件，
   这时把 reject 内容按 Ace 5 源码改好、导出成本目录的 `oneplus_ace5_b.patch` 再跑即可。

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
