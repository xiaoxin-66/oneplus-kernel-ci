# 一加 Ace 5 风驰逆向：内核真值报告

数据来源：`Ace5系统16.0.7.200.zip` / `Ace5系统17.0.1.200.zip` 里的 `boot.img` → 解出原始 arm64 Image → 直接解析内核自带的 BTF。
**不是源码推测，是内核二进制里的类型真值。**

---

## 一、先纠正一个前提：你给我的两个包，modules 和 boot.img 不是同一次构建

| 包 | modules/ 里 ko 的 vermagic | boot.img 内核 `linux_banner` |
|---|---|---|
| 16.0.7.200 | `6.1.141-android14-11-o-g28503fa74f29` | `6.1.141-android14-11-o-gb0878e0704d9` |
| 17.0.1.200 | `6.1.157-android14-11-o-gc2caebd65330` | `6.1.157-android14-11-o-gdc612721d560` |

hash 段对不上（`28503fa74f29` ≠ `b0878e0704d9`）。文件时间也差 18 天（modules 12-07，boot 12-25）。
**后果**：`__versions` 的 CRC 是按 modules 那次构建算的，跟 boot.img 这份内核不配套。拿这种组合去对齐 CRC，方向从一开始就是错的。

---

## 二、核心结论：Ace 5 的内核里根本没有 WALT

BTF 包含内核**所有**函数名、变量名、字段名（含 static）。逐项查两版内核：

| 符号 | 6.1.141 | 6.1.157 | 说明 |
|---|---|---|---|
| `walt`（任意字符串） | **0** | **0** | strtab 里查无此词 |
| `sched_ravg_window` | **0** | **0** | |
| `register_walt_ops` | **0** | **0** | |
| `walt_rq` / `waltgov_cb_data` | **0** | **0** | |
| `minidump` | **0** | **0** | 连 `msm_minidump_add_region` 都没有 |
| `register_hmbird_sched_ops` | **0** | **0** | |

同时确认内核里**确实有什么**（对照组，证明解析有效）：

- sched_ext 完整内置：`scx_ops_disable_workfn`、`scx_ops_enable_task`、`scx_ops_prepare_task`、`scx_fork`、`scx_scheduler_tick`、`__scx_update_idle`、`scx_sched_rq_stats`(14044B)、`sched_ext_entity`(264B)
- hmbird 只有 8 个符号，全是外围件：
  `hmbird_panic_handler`、`hmbird_stats_open`、`hmbird_stats_show`、`hmbird_sched_info`、`hmbird_switch_t`，
  以及 3 个 vendor hook：`__traceiter_android_vh_hmbird_init_task` / `_update_load` / `_update_load_enable`
- 而 `hmbird_dir`、`__scx_ops_enabled`、`iso_masks`、`task_is_scx`、`scx_get_md_info`、`non_ext_task`、`ext_module_loaded` 明文可查（2–3 次）

**所以风驰的主体不在内核里，全在 `oplus_bsp_sched_ext.ko`（87 KB）这一个模块里。**

---

## 三、为什么原厂模块在自编译内核上装不上：缺 3 个配套模块

`oplus_bsp_sched_ext.ko` 的符号表里，这 6 个是 `UND GLOBAL DEFAULT`（硬引用，不是弱引用）：

```
UND sched_ravg_window           UND waltgov_cb_data
UND walt_rq                     UND register_walt_ops
UND register_hmbird_sched_ops   UND msm_minidump_add_region
```

`.modinfo` 写得很清楚：`depends=sched-walt,oplus_bsp_game_opt_oki,oplus_bsp_sched_assist,minidump`

而实际情况：

- 16.0.7.200 的 `modules/`：**432 个 ko**，`modules.dep` 432 行，路径前缀 `/vendor/lib/modules/`，**没有** sched-walt / sched_assist / minidump
- 17.0.1.200 的 `modules/`：**442 个 ko**，同样没有
- 内核 BTF 里也没有（第二节）

**结论：这 3 个模块不在 `/vendor/lib/modules`，也不在 vmlinux。它们必然在另一个分区（`/odm_dlkm`、`/system_dlkm` 或 `vendor_boot.img` 的 ramdisk），而这两个 zip 里没带。**

这就是"补丁打进去也起不来"的最后一层原因：不是 CRC，不是 vermagic，是**内核侧和模块侧都缺提供者**。

---

## 四、跨版本兼容：结构体基本没变，只有一处

| 结构体 | 6.1.141 | 6.1.157 | 判定 |
|---|---|---|---|
| `struct rq` | 3840 B / 84 字段 | 3840 B / 84 字段 | **完全一致** |
| `struct sched_class` | 216 B / 27 字段 | 216 B / 27 字段 | **完全一致** |
| `struct sched_ext_entity` | 264 B | 264 B | **完全一致** |
| `struct cfs_rq` | 384 B | 384 B | **完全一致** |
| `struct root_domain` | 1864 B | 1864 B | **完全一致** |
| `struct task_struct` | 4800 B / 216 字段 | 4800 B / 216 字段 | 仅 1 处偏移 +8 |

`task_struct` 那处差异的具体位置：

```
offset 3608  union <anon>     141@3608 → 157@3616   (Δ+8)
offset 3616  android_kabi_reserved3   仅 141 版独立存在
```

即 157 版把 KABI 保留槽并进了匿名 union。**风驰关心的所有字段两版完全同偏移**：

```
prio@132  static_prio@136  normal_prio@140  rt_priority@144
se@192    rt@512           dl@592           sched_class@832
policy@1160  cpus_ptr@1168  migration_disabled@1200
on_cpu@76    on_rq@128      comm@2120
```

**回答你的问题：低系统版本的模块能上高系统版本，结构上安全——前提是 CRC 按目标内核重算，而不是照抄。**

---

## 五、我需要你给的文件（这是唯一的卡点）

三个模块必须从**跑着原厂系统的真机**上拉，或者从对应分区镜像里解。请在手机上执行：

```bash
# 1) 先确认这三个模块到底在哪个目录
su -c 'for d in /vendor/lib/modules /vendor_dlkm/lib/modules /odm_dlkm/lib/modules /system_dlkm/lib/modules; do echo "== $d"; ls "$d" 2>/dev/null | grep -iE "walt|assist|minidump|sched_ext"; done'

# 2) 全盘找（找不到就说明在内核里，那结论要改）
su -c 'find / -xdev \( -name "*walt*.ko" -o -name "*sched_assist*.ko" -o -name "*minidump*.ko" \) 2>/dev/null'

# 3) 确认风驰到底加载成功没有（这条最关键）
su -c 'lsmod | grep -iE "sched_ext|walt|assist|minidump"'
su -c 'dmesg | grep -iE "sched_ext|walt|assist|minidump|Unknown symbol|disagrees about version"'
```

需要给我的文件，按优先级：

1. **`sched-walt.ko`**（提供 `register_walt_ops`、`walt_rq`、`sched_ravg_window`、`waltgov_cb_data`）
2. **`oplus_bsp_sched_assist.ko`**
3. **`minidump.ko`**（提供 `msm_minidump_add_region`）
4. **`vendor_boot.img`**（如果上面 find 在 `/vendor/lib/modules` 找不到，ko 很可能在这个 ramdisk 里；你两个 zip 都没带它）
5. 上面第 3 条命令的输出

有了这 4 个，剩下的我全自动做：解析它们全部 `UND` 符号 → 与自编译内核导出表求差 → 缺的生成 `EXPORT_SYMBOL` 补丁 → 按目标内核重算 CRC → 产出刷机包。

---

## 六、现在就能定的补丁路线

| 路线 | 做法 | 状态 |
|---|---|---|
| **A. 整组搬模块**（推荐） | sched_ext + sched-walt + sched_assist + minidump 四个一起进 `vendor_dlkm`，内核补 `EXPORT_SYMBOL` 缺口，CRC 按自编译内核重算 | 缺那 3 个 ko，等你给 |
| **B. 全自研补丁** | 用 `patches/fengchi/oneplus_ace5_b.patch`（自带 4300 行 hmbird 完整实现），按本报告的 BTF 真值校正后编进 6.1.157，然后删原厂模块 | 真值表已产出，可开工 |
| **C. 移植 6.6 源码** | 需要 6.6 的 hmbird 源码 | OSS 树里没有（`kernel/sched/ext.c` 只剩两行注释掉的 include） |

B 路线本报告已经给了全部前置材料：`patches/fengchi/ace5-btf-groundtruth.json` 里是 `rq` / `sched_class` / `sched_ext_entity` / `task_struct` / `cfs_rq` / `root_domain` 在两版内核里的**逐字段偏移真值**，补丁里任何结构体访问都能拿它核对，不用猜。

---

*生成工具：`tools/btf-dump.py`（纯标准库，直接从 Image 解 BTF）*
