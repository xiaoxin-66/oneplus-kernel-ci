# vendor-modules — 原厂 vendor_dlkm 模块（给自编译内核用）

这里放的是原厂机器上 `/vendor/lib/modules/`（vendor_dlkm 分区）里的 `.ko`，构建时不会被编进内核，
只用来读 **`__versions`**，把我们自己内核 `Image` 里对应的 `__kcrctab` 槽位改成它期望的值
（`tools/patch_crc_all.py`），再用 `tools/vendor-abi-check.py` 把四道门查一遍。

## 现在有谁

| 文件 | 说明 |
|---|---|
| `vendor_dlkm.versions.txt` | **主清单**：442 个模块 × 27106 条导入，去重后 **4257 个符号**，同一符号在所有模块里 CRC 完全一致（冲突 0）。构建按这份清单全量对齐 |
| `oplus_bsp_sched_ext.ko` | 风驰本体（87840 B，vermagic `6.1.157-android14-11-o-gc2caebd65330`）。Ace 5 走 `SCHED_MODE=stock` 时风驰全靠它 |
| `oplus_bsp_sched_ext.versions.txt` | 上面那个 `.ko` 的 127 条清单（方便直接看，不用每次解 ELF） |
| `oplus_bsp_game_opt_oki.ko` | 给 `sched_ext` 提供 `get_hmbird_cpu_exclusive` 的模块（`modules.dep` 里 `sched_ext` 依赖它） |

> 早先那份 `6.1.141-android14-11-o-g28503fa74f29` 的 `oplus_bsp_sched_ext.ko` 已换掉：
> 你机器上实际的模块是 **6.1.157-c2caebd65330**，两份的 `walt_rq` CRC 不同（`f245cbc1` vs `a9fadbdf`），
> 拿旧的那份对齐等于白改。换掉之后清单冲突从 1 降到 0。

## 为什么是「全量 4257 条」而不是只管风驰

`CONFIG_MODVERSIONS=y` 的内核是**逐符号**校验 CRC 的：任何一个模块只要有一条对不上就整模块拒载。
所以自编译内核如果只对齐风驰那 127 条，其它模块（显示、触摸、音频、网络那一堆）照样全挂
—— 这正是历史上「5 秒黑屏」的真相。既然给了整份 vendor_dlkm，就按整份对齐：4257 条全写，再逐条核对。

## 原厂模块挂上自编译内核要过的四道门

| 门 | 要求 | 谁负责 |
|---|---|---|
| vermagic | 带 `__versions` 的模块不比 release 串（v6.1 `same_magic()` 先跳过第一段），只比 `SMP preempt mod_unload modversions aarch64` | 内核 `CONFIG_MODVERSIONS=y`（构建期强制）；串等长只影响 `uname -r` 显示。`tools/relax-vermagic.py` 会核对源码，厂商改坏才放宽成只比 X.Y.Z |
| 内核配置 | `MODULES=y`、`MODULE_UNLOAD=y`、`MODVERSIONS=y`；不能 `TRIM_UNUSED_KSYMS=y`、不能 `MODULE_SIG_FORCE=y`；**`CFI_CLANG` 必须与模块一致**（模块带 `__kcfi_typeid_*`，是 KCFI 编的） | 构建期 `scripts/config` 强制前三项、关后两项；CFI 由预检报结果 |
| 导入符号 | 4257 条里内核得自己导出绝大部分（`sched_ext` 用到的 125 条、`game_opt_oki` 的 125 条等） | 内核源码本身；`VENDOR_EXT_ABI` 符号壳只在源码真缺时补 |
| `__kcrctab` | 每条槽位等于模块 `__versions` 里的值 | `tools/patch_crc_all.py` 全量对齐 |

## `sched_ext` 的 `depends=` 里那几个模块到底是什么

`.modinfo` 写的是 `depends=sched-walt,oplus_bsp_game_opt_oki,oplus_bsp_sched_assist,minidump`，
但 `modules.dep`（depmod 按真实符号解析出来的）只写了两个：

```
/vendor/lib/modules/oplus_bsp_sched_ext.ko: /vendor/lib/modules/oplus_bsp_game_opt_oki.ko /vendor/lib/modules/qcom_lpm.ko
```

`vendor_dlkm` 里确实没有 `sched-walt.ko` / `oplus_bsp_sched_assist.ko` / `minidump.ko`
（全量 442 个 .ko 里搜不到），而 `sched_ext` 又确实导入了 `sched_ravg_window`、`walt_rq`、
`waltgov_cb_data`、`register_walt_ops`、`register_hmbird_sched_ops`、`msm_minidump_add_region`
这些符号 —— 结论是**它们由内核内置导出**（WALT、hmbird core、Qualcomm minidump 都在内核里），
所以不用再找这些 `.ko`，要做的是保证我们的内核照样导出它们。预检 `[门 3]` 会直接数出来。

## 怎么自己核一遍

```bash
python3 tools/patch_crc_all.py --selftest          # 脚本自检：解析 / 假 Image 改写 / 幂等 / 越界
python3 tools/patch_crc_all.py --dry-run           # 只看会改哪些槽（需要 vmlinux + Image）
python3 tools/vendor-abi-check.py                  # 四门体检（缺证据会明说，不假报通过）
```

构建里这两步都接了：`Patch Vendor Module CRC Slots`（全量 → 回落 4 槽）和 `Vendor Module ABI Preflight`。
跑完在 Actions 日志里搜 `[门 1]`～`[门 4]`。

## 想再加一份新机型 / 新 OTA 的清单

把整份 `/vendor/lib/modules/*.ko` 解压到一个目录，跑：

```bash
python3 tools/patch_crc_all.py --ko-dir <解压目录> --dump-versions /tmp/x.versions.txt
```

会把每个 `.ko` 的 `__versions` 合并成一份清单；同名不同 CRC 会告警并保留先出现的。

## 刷完在手机上确认

```bash
uname -r                                              # 显示值；模块加载不看它（看的是 __versions CRC）
lsmod | grep -c '\.ko'                                # 挂上的模块数量，明显偏少先看 dmesg
lsmod | grep -E 'sched_ext|game_opt_oki|msm_drm'
cat /sys/kernel/debug/sched_ext/root/ops 2>/dev/null   # 有内容才说明风驰真在跑
dmesg | grep -iE 'disagrees about version|Unknown symbol|version magic'
```

- `disagrees about version of symbol X` → 门 4 没过（把 X 发我）
- `version magic ... should be ...` → 门 1 没过（`uname -r` 与厂商串不等长，改 `SUFFIX` 让长度对齐）
- `Unknown symbol X` → 门 3 没过（我们内核没导出 X，需要补导出或加符号壳）

## 目录布局（两种都支持）

```
vendor-modules/*.ko, *.versions.txt              # 平铺（老布局）
vendor-modules/profiles/6.1.157/*.ko, *.versions.txt   # 按内核版本分档（当前布局）
vendor-modules/profiles/6.1.141/oplus_bsp_sched_ext.versions.txt
```

`tools/patch_crc_all.py` 与 `tools/vendor-abi-check.py` 会自动找档：没指定就取版本号最大的那一档（当前 `6.1.157`），也可以用 `--profile 6.1.141` 或环境变量 `MODULE_PROFILE` 强制指定。两档**不要混用**——`6.1.141` 与 `6.1.157` 的 `walt_rq` CRC 不同（`f245cbc1` vs `a9fadbdf`），混在一起会冲突。
