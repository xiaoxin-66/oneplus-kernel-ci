# 全机型 `test_task_ux` 符号冲突排查

排查对象：`test_task_ux`（风驰补丁与 OnePlus `vendor_dlkm` 侧同名符号可能冲突，触发 `exports duplicate symbol`，表现为卡第一屏 / 闪一下重启）。

数据来源：上游风驰补丁库 `SCHED_PATCH` 全 14 个补丁原文 + 本仓库 `tools/device-platforms.tsv` 的 59 台机型 + `build.yml` 的风驰路径判定。

## 结论

- 14 个补丁里 **7 个**出现 `test_task_ux`，且全部只是**函数声明**（`+bool test_task_ux(struct task_struct *task);`），**没有任何 `EXPORT_SYMBOL`**。
- 这 7 个补丁（`oneplus_13` / `oneplus_13_global` / `oneplus_13s` / `oneplus_13t` / `oneplus_ace5_pro` / `oneplus_pad_2_pro` / `oneplus_pad_3`）**都不在 59 台机型表里**；表里对应机型用的是带 `_b` 的补丁。
- 7 个 `_b` 补丁与 `oneplus_ace_6` 补丁里**没有**该符号。
- 其余 52 台没有专属风驰补丁（走 scx 直通或风驰不支持），源码里也不会引入该符号。
- **但这条静态推导已经被实机推翻**：朋友那台 Ace 5 刷原包卡住、把 `Image` 里 `test_task_ux` 的最后一个字节 `x`(0x78) 改成 `y`(0x79) 后正常开机，证明该符号**确实在这台机的 Image 里**。
- 结论修正：这个符号不是从风驰补丁来的，而是从**一加 vendor 侧的调度代码**（`vendor/oplus/... sched` 一类，进 `Image` 时带 `EXPORT_SYMBOL`）来的——这部分不在 `OnePlusOSS` 的 common 内核树里，所以只搜 `kernel/`、`include/` 会漏检。原厂之所以不冲突，是那部分在官方镜像里以模块形式存在，本流水线编进了内核。
- **最终取证（已定位到具体文件行号）**：这个导出就在 `OnePlusOSS/android_kernel_common_oneplus_sm8650` 的 `oneplus/sm8650_b_16.0.0_ace_5` 分支里，`block/blk-mq.c`：
  - `bool test_task_ux(struct task_struct *task)`（定义）
  - `EXPORT_SYMBOL_GPL(test_task_ux)`（导出）
  - 整段包在 `#ifdef CONFIG_BLK_MQ_USE_LOCAL_THREAD` 内，而这个 config 在 `block/Kconfig` 里是 `bool` + `select BLOCKIO_UX_OPT` + **`default y`**，即默认就编进去、跟我们任何开关无关。
  - 引用方：`block/blk-core.c`（两处调用）、`fs/f2fs/checkpoint.c`（一处调用）、`include/linux/blk-mq.h`（`extern` 声明 + `#else` 分支的 `static inline` 版本）。函数体内部调 `dm_bufio_shrink_scan_bypass()`，由 vendor 侧模块提供。
- 因此冲突链是：**这条 OS 源码默认导出 `test_task_ux` + OTA（16.0.7.200）的 vendor_dlkm 里有同名导出模块** → 两处重复导出。原厂出厂镜像不是用这条 OSS 分支现编的，所以碰不上；我们一编就撞。风驰/KSU/SUSFS/ZRAM/后缀全都不参与。
- 因为引用方散在 4 个文件里，源码层改名必须**先定位导出文件、再把所有引用该符号的 `.c/.h` 一起改**，只改 `blk-mq.c` 会直接编不过（守卫已按此改，见 `build.yml`）。
- 因此「全机型有没有」不能靠补丁表推断，只能靠**逐台产物自证 + 自动修**（下两节）。`Symbol Conflict Guard`（源码层按 `EXPORT_SYMBOL` 改名）现在已经能覆盖这一例（源码就在 common 树里），但对**只存在于 vendor 模块、源码不在 common 树**的同名导出仍然无效，那种只能靠产物层改名。

> 注：Ace 5（`oneplus_ace5_b`）走 scx 直通、不打风驰补丁，所以在**打补丁这一层**查不到它；它的符号来自 vendor 调度代码，这也是为什么按补丁表推「没有」是错的。

## 逐机型明细

| 机型 | 芯片 | Android | 风驰补丁 | 补丁含 test_task_ux | 结论 |
|---|---|---|---|---|---|
| `oneplus_nord_n30_se_5g_v` | mt6833 | 15 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |
| `oneplus_10r_v` | mt6895 | 15 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |
| `oneplus_nord_3_b` | mt6983 | 16 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |
| `oneplus_ace_v` | mt6895 | 17 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |
| `oneplus_ace_race_v` | mt6895 | 17 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |
| `oneplus_10_pro_b` | sm8450 | 17 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |
| `oneplus_10t_v` | sm8475 | 15 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |
| `oneplus_11r_b` | sm8475 | 16 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |
| `oneplus_ace2_b` | sm8475 | 17 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |
| `oneplus_pad_lite_b` | mt6789 | 16 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |
| `oneplus_pad_mt6983_b` | mt6983 | 17 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |
| `oneplus_ace_2v_b` | mt6983 | 17 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |
| `oneplus_ace_pro_v` | sm8475 | 17 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |
| `oneplus_11_b` | sm8550 | 17 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |
| `oneplus_12r_b` | sm8550 | 16 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |
| `oneplus_ace2_pro_b` | sm8550 | 17 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |
| `oneplus_ace3_b` | sm8550 | 17 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |
| `oneplus_open_b` | sm8550 | 16 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |
| `oneplus_nord_ce4_b` | sm7550 | 16 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |
| `oneplus_n6_b` | mt6835 | 16 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |
| `oneplus_n6x_b` | mt6835 | 16 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |
| `oneplus_12_b` | sm8650 | 17 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |
| `oneplus_pad_go_2_b` | mt6878 | 16 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |
| `oneplus_turbo_6x_b` | mt6878 | 17 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |
| `oneplus_nord_ce4_lite_5g_b` | sm6375 | 16 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |
| `oneplus_nord_ce6` | sm7635 | 16 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |
| `oneplus_nord_ce6_lite_b` | mt6878 | 16 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |
| `oneplus_turbo_6v` | sm7635 | 17 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |
| `oneplus_nord_4_b` | sm7675 | 16 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |
| `oneplus_ace_3v_b` | sm7675 | 17 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |
| `oneplus_pad_mt6897_b` | mt6897 | 16 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |
| `oneplus_13r_b` | sm8650 | 16 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |
| `oneplus_ace3_pro_b` | sm8650 | 17 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |
| `oneplus_ace5_b` | sm8650 | 17 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |
| `oneplus_pad_pro_b` | sm8650 | 17 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |
| `oneplus_pad2_b` | sm8650 | 17 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |
| `oneplus_nord_ce5_b` | mt6897 | 16 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |
| `oneplus_nord_5_b` | sm8635 | 16 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |
| `oneplus_ace5_pro_b` | sm8750 | 17 | 专属补丁 `fengchi_oneplus_ace5_pro_b.patch` | 无 | ✅ 无该符号 |
| `oneplus_13_b` | sm8750 | 17 | 专属补丁 `fengchi_oneplus_13_b.patch` | 无 | ✅ 无该符号 |
| `oneplus_13t_b` | sm8750 | 17 | 专属补丁 `fengchi_oneplus_13t_b.patch` | 无 | ✅ 无该符号 |
| `oneplus_13s_b` | sm8750 | 16 | 专属补丁 `fengchi_oneplus_13s_b.patch` | 无 | ✅ 无该符号 |
| `oneplus_pad_2_pro_b` | sm8750 | 17 | 专属补丁 `fengchi_oneplus_pad_2_pro_b.patch` | 无 | ✅ 无该符号 |
| `oneplus_pad_3_b` | sm8750 | 16 | 专属补丁 `fengchi_oneplus_pad_3_b.patch` | 无 | ✅ 无该符号 |
| `oneplus_ace5_race_b` | mt6989 | 17 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |
| `oneplus_ace5_ultra_b` | mt6991 | 17 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |
| `oneplus_pad2_mt6991_b` | mt6991 | 16 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |
| `oneplus_ace_6` | sm8750 | 17 | 专属补丁 `fengchi_oneplus_ace_6.patch` | 无 | ✅ 无该符号 |
| `oneplus_turbo_6` | sm8735 | 17 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |
| `oneplus_nord_6` | sm8735 | 16 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |
| `oneplus_ace_6t` | sm8845 | 17 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |
| `oneplus_15r` | sm8845 | 16 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |
| `oneplus_15` | sm8850 | 17 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |
| `oneplus_15t` | sm8850 | 17 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |
| `oneplus_pad_3_pro` | sm8850 | 17 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |
| `oneplus_pad_4` | sm8850 | 16 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |
| `oneplus_ace6_ultra` | mt6993 | 17 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |
| `oneplus_16` | sm8975 | 17 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |
| `oneplus_16_aosp` | sm8975 | 17 | 无专属补丁（scx 直通 / 风驰不支持） | 无 | ✅ 不引入该符号 |

合计：59 台 —— 命中含符号补丁 **0** 台；有补丁但不含符号 **7** 台；无补丁 **52** 台。

## 为什么这条链路很难出现「重复导出」

符号要进到 `Image` 的导出表，只有三条路，逐条看：

1. **scx 直通**（Ace 5 等走这条）：`build.yml` 的 `SCHED_HMBIRD` 步骤在 `SCHED_MODE=scx` 时直接 `exit 0`，原文注释就是「scx 直通模式：不修改调度器源码」。不打补丁 → 不引入这个符号。
2. **原版路径**：按 `fengchi_${机型}.patch` 取补丁；表里 7 台命中的是 `_b` 版本，14 个补丁里 `_b` 三个字面出现 `test_task_ux` 的次数是 **0**。
3. **移植路径**：先找仓库内 `patches/fengchi/<机型>.patch`，没有就用 `fengchi_oneplus_ace5_pro_b.patch`；同样是 `_b`，不含该符号。

另外这 7 个含符号的基名补丁里，全部只出现两次，都是 `include/linux/sched/sa_common.h` 里的**声明**（`bool test_task_ux(struct task_struct *task);`），整库 `EXPORT_SYMBOL` 里带 `task_ux` 的命中数为 **0** —— 光有声明不会产生导出表项。

## 产物自证（不靠推断）

构建时新增 `SYMBOL_SCAN_LIST`（默认 `test_task_ux test_task_ux_depth`），`Verify Kernel Release and Exports` 步骤会把这几个符号在本台 `Image` 里的出现次数（整名匹配，`_depth` 不算）写进 Actions Summary，每台机型一张表。

再配合 `SYMBOL_PATCH_IMAGE=1`（默认开）：一旦扫到，就地在 `Image` 里**等长改名**（`test_task_ux` → `test_task_uy`），改完复查旧名归零、否则从 `.symbak` 还原并中止，不产带病包。Summary 里会多一行「改名 N 处」。

本地核对任何包（含别人产的包）：

```
解压 zip 取出 Image
bash tools/scan-image-symbols.sh Image test_task_ux test_task_ux_depth
```

若手上有 `vmlinux`，同一脚本会解析 `__ksymtab_strings` + `__ksymtab`，直接判定「该名字是不是被内核导出」，比数出现次数可靠。

## 关于「只改 1 个字节把 ux 改成 uy」

这个手法**只在一种情况下有效**：那个字符串确实在 `__ksymtab_strings` 里、并且被 `__ksymtab` / `__ksymtab_gpl` 的条目指向（即真的是导出名）。此时改字符串 = 改导出名，同名冲突随之消失。

两种无效 / 有风险的情况：

- 字符串只是声明、日志或调用点上的文本，改它不会有任何作用，而“改完能开机”就是别的因素造成的（例如本来那次失败是偶发、或换包时顺带改了别的）。
- 内核内部有按名字查找的调用（`symbol_get("test_task_ux")` 之类），改名后这些查找会静默失败；同理，若某个 vendor 模块是 **import** 这个名字，改名会让它解析不到。

实机已经验证过这条路可行（Ace 5 改这一字节后正常开机）。已内置成两步：

- 构建期自动改：`SYMBOL_PATCH_IMAGE=1`，扫到就等长改名 + 复查归零，失败还原不打包。
- 事后修老包：`bash tools/rename-image-symbol.sh Image`，用法与上面一致，改完带 `.symbak` 备份。
