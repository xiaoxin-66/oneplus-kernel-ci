# Android 17 系统支持（36 机型）

> 2026-12-29 生成，2026-12-30 补入 Pad 3 / Pad 4。数据来自用户提供的 21 个 17 系统分区包（各机型 `boot.img` / `dtbo.img` / `init_boot.img`）。
> 配套数据仓库（36 机型全量基线）：https://github.com/xiaoxin-66/oneplus-android17-baseline

## 结论

- Android 17 系统（`ro.bootimage.build.version.release=17`，SDK 37）的这 36 个仓库机型，内核都还是原来的 KMI 代（android12-5.10 ~ android17-6.18），没有新的 KMI；原来的 `KERNEL_MM` 数值判断直接适用。
- 17 系统的 `boot.img` 始终是 **header v4 / page 4096 / ramdisk 0**（generic ramdisk 在 `init_boot`），并且**内嵌 AVB0 + AVBf footer**——和 16 系统一致；现有 `ak3-inplace-boot.py`（hdr v4 且 ramdisk 0 时保持 ramdisk 为空）和 `gen-boot.py` 模板方式可以直接用。
- `device-platforms.tsv` 的「Android 大版本」已从 16 → 17；`FILE.md` 的这 36 个机型移到 `# Android17`。
- 没有发现需要改构建/刷入代码的地方；17 系统的内核串、KMI 与 `androidXX-<KERNEL_VERSION>` 推导规则一致。

| 仓库机型 | 17 系统内核串 | KMI | boot 内核 | init_boot os_version |
| --- | --- | --- | --- | --- |
| `oneplus_10_pro_b` | `5.10.236-android12-9-o-g3317261f9fa1` | android12-5.10 | 45 MB | — |
| `oneplus_11_b` | `5.15.197-android13-8-o-01222-g5db9a745ae6b` | android13-5.15 | 51 MB | 17.0.0 |
| `oneplus_12_b` | `6.1.157-android14-11-o-g9cea0a157758` | android14-6.1 | 34 MB | 17.0.0 |
| `oneplus_13_b` | `6.6.118-android15-8-ge10635625ae9-abogki577807702-4k` | android15-6.6 | 35 MB | 17.0.0 |
| `oneplus_13t_b` | `6.6.118-android15-8-ge10635625ae9-abogki577807702-4k` | android15-6.6 | 35 MB | 17.0.0 |
| `oneplus_15` | `6.12.69-android16-6-g5fd39602326e-ab16372235-4k` | android16-6.12 | 40 MB | 17.0.0 |
| `oneplus_15t` | `6.12.69-android16-6-gb1d12d482d76-ab16966461-4k` | android16-6.12 | 40 MB | 17.0.0 |
| `oneplus_16` | `6.18.21-android17-5-g5489049a8442-ab16881216-4k` | android17-6.18 | 41 MB | 17.0.0 |
| `oneplus_ace_v` | `5.10.236-android12-9-o-g72f67a3adb5a` | android12-5.10 | 19 MB | — |
| `oneplus_ace_race_v` | `5.10.226-android12-9-o-g18972ebc96a3` | android12-5.10 | 19 MB | — |
| `oneplus_ace_pro_v` | `5.10.236-android12-9-o-g273ff3162568` | android12-5.10 | 45 MB | — |
| `oneplus_ace2_b` | `5.10.246-android12-9-o-g374dd24caf16` | android12-5.10 | 45 MB | — |
| `oneplus_ace2_pro_b` | `5.15.197-android13-8-o-01215-gebb3f44fc108` | android13-5.15 | 50 MB | 13.0.0 |
| `oneplus_ace_2v_b` | `5.10.246-android12-9-o-g288c2c3287ed` | android12-5.10 | 19 MB | — |
| `oneplus_ace3_b` | `5.15.197-android13-8-o-01222-g5db9a745ae6b` | android13-5.15 | 51 MB | 17.0.0 |
| `oneplus_ace3_pro_b` | `6.1.157-android14-11-o-gfa18a61ca1b1` | android14-6.1 | 34 MB | 17.0.0 |
| `oneplus_ace_3v_b` | `6.1.157-android14-11-o-gfa18a61ca1b1` | android14-6.1 | 34 MB | 17.0.0 |
| `oneplus_ace5_b` | `6.1.157-android14-11-o-gdc612721d560` | android14-6.1 | 34 MB | 17.0.0 |
| `oneplus_ace5_pro_b` | `6.6.118-android15-8-g9bc34d5b0c79-abogki537459655-4k` | android15-6.6 | 35 MB | 17.0.0 |
| `oneplus_ace5_race_b` | `6.1.172-android14-11-o-gf87ad508a2ff` | android14-6.1 | 16 MB | 14.0.0 |
| `oneplus_ace5_ultra_b` | `6.6.118-android15-8-gb1422e39c313-abogki552867473-4k` | android15-6.6 | 16 MB | 15.0.0 |
| `oneplus_ace_6` | `6.6.118-android15-8-ge10635625ae9-abogki577807702-4k` | android15-6.6 | 35 MB | 17.0.0 |
| `oneplus_ace_6t` | `6.12.69-android16-6-gb1d12d482d76-ab16966461-4k` | android16-6.12 | 40 MB | 17.0.0 |
| `oneplus_ace6_ultra` | `6.12.69-android16-6-gb1d12d482d76-ab16966461-4k` | android16-6.12 | 19 MB | 16.0.0 |
| `oneplus_pad_mt6983_b` | `6.1.172-android14-11-o-gf87ad508a2ff` | android14-6.1 | 16 MB | 14.0.0 |
| `oneplus_pad2_b` | `6.1.118-android14-8-gb1422e39c313-abogki552867473-4k` | android14-6.1 | 16 MB | 15.0.0 |
| `oneplus_pad2_mt6991_b` | `6.6.118-android15-8-gb1422e39c313-abogki552867473-4k` | android15-6.6 | 16 MB | 15.0.0 |
| `oneplus_pad_2_pro_b` | `6.6.89-android15-8-g5a0ffb447c1d-ab13771415-4k` | android15-6.6 | 34 MB | 15.0.0 |
| `oneplus_pad_3_b` | `6.6.118-android15-8-gc4127a25dcf3-ab15863337-4k` | android15-6.6 | 35 MB | 17.0.0 |
| `oneplus_pad_3_pro` | `6.12.69-android16-6-gb1d12d482d76-ab16966461-4k` | android16-6.12 | 40 MB | 17.0.0 |
| `oneplus_pad_4` | `6.12.69-android16-6-g5fd39602326e-ab16372235-4k` | android16-6.12 | 40 MB | 17.0.0 |
| `oneplus_pad_pro_b` | `6.1.157-android14-11-o-g0b12acfd4d40` | android14-6.1 | 34 MB | 17.0.0 |
| `oneplus_turbo_6` | `6.6.118-android15-8-g9bc34d5b0c79-abogki537459655-4k` | android15-6.6 | 35 MB | 17.0.0 |
| `oneplus_turbo_6v` | `6.1.157-android14-11-o-g5f64f501685f` | android14-6.1 | 34 MB | 17.0.0 |
| `oneplus_turbo_6x_b` | `6.1.157-android14-11-o-g9f3e0d04f8d6` | android14-6.1 | 16 MB | 14.0.0 |

## 看到的差异（vs 16 系统）

- 内核小版本变化（例如 Ace 5：`6.1.141-android14-11` → `6.1.157-android14-11`；Ace 3：`5.15.197-android13-8` 不变）。
- `init_boot.img` 的 `os_version` 已置为 17.0.0（`boot.img` 的 os_version 多数是 0/旧值，这是正常的：boot 的 os_version 字段不代表系统版本）。
- boot 结构、分区大小、AVB 布局均未变：所有 boot 的 AVB0 紧跟 kernel（4096 对齐），末尾 64B 是 AVBf footer，`vbmeta_size` 按机型 1600~2496B（见各 json）。

## 17 系统 boot 模板

已从这 36 张 17 系统 `boot.img` 生成 `scripts/boot-tmpl/<机型>_17.0.0.stub/.json`（header 4096B + 内嵌 vbmeta，`kernel_off=4096`、`vbmeta_size` 按原图）。用法：

```sh
python3 scripts/gen-boot.py Image out.img --dev oneplus_12_b --os 17.0.0
python3 scripts/boot-check.py out.img
```

`gen-boot.py` 的 17 模板与 16 模板同一格式：`stub_header_len=4096`，`vbmeta_size` 按原图（1600~2496，以 json 为准）。

## Root 路径

- 17 系统的 generic ramdisk 在 `init_boot.img`（8MB）里：`system/etc/ramdisk/build.prop` 写着 `ro.bootimage.build.version.release=17`、`ro.bootimage.build.version.sdk=37`；`boot.img` 的 ramdisk 依旧为 0。
- 走 KernelSU / SukiSU 的 LKM 模式时修补对象是 `init_boot.img`；本仓库的 AnyKernel3 走 boot 内核路径（只换 `boot.img` 的 kernel 段），`ak3-inplace-boot.py` 的 hdr v4 + ramdisk 0 处理在 17 系统上照样适用。
- `gen-boot.py` 的 `--os` 默认值已改成 `17.0.0`（要 16 模板可显式传 `--os 16.0.7.200`）。

## 原厂 17 系统内核配置基线（IKCONFIG）

从 17 系统 `boot.img` 的内核里解 `IKCFG_ST ... IKCFG_ED`（gzip）：36 个机型里有 32 个带嵌入配置（3 个 lz4 内核没带：`oneplus_ace_v` / `oneplus_ace_2v_b` / `oneplus_ace_race_v`；`oneplus_16_aosp` 未单独提取）。

- 原厂 config **没有** `CONFIG_KSU` / `CONFIG_KSU_SUSFS` / `CONFIG_KPM` / `CONFIG_TCP_CONG_BBR3` —— 这些是我们的增量；android17 上游也暂时没有 `gki-android17-6.18` 的 SUSFS 分支。
- 32 个都有 `CONFIG_MODVERSIONS=y`、`CONFIG_IKCONFIG=y`、`CONFIG_SECURITY_SELINUX=y`；`CONFIG_DEBUG_INFO_BTF=y` 29 个；`CONFIG_LTO_NONE=y` 26 个、`CONFIG_LTO_CLANG` 6 个。
- 结论：17 系统原厂并不带 SUSFS/KSU，所以跳过 SUSFS 补丁时必须同时把 `CONFIG_KSU_SUSFS` 关掉（否则会报 `linux/susfs.h: file not found`）。

## 原厂导出符号基准（stock-exports）

已用 vmlinux-to-elf 从 36 个机型的 17 系统 boot 内核里恢复出 `__ksymtab_*` 导出符号，写入 `stock-exports/<机型>.txt`（共 36 份，7,246~15,713 条/机型，`oneplus_ace5_b.txt` 从 16 系统 8,209 条更新为 17 系统 8,377 条）。

CI 新增 **Symbol Align Check** 步骤（`continue-on-error: true`）：构建后拿 `stock-exports/${DEV}.txt` 与产物 Image 做 `tools/symalign.py` 比对，写 `$RUNNER_TEMP/symalign-${DEV}.json`，缺失只告警不炸构建。`tools/verify.sh` 由 PASS=148/FAIL=132 变为 **PASS=150/FAIL=130**。

## 16 → 17 系统内核配置差异（Ace 5 实比）

对比 `Ace5系统16.0.7.200` 与 17 系统 Ace 5 的 IKCONFIG：**只有 4 个新开关**（其余 2177 项逐项一致，只差 `CONFIG_UNUSED_KSYMS_WHITELIST` 里的编译机路径）：

- `CONFIG_IPC_NS` / `CONFIG_POSIX_MQUEUE` / `CONFIG_POSIX_MQUEUE_SYSCTL` —— 只有 9 个 17 机型有（12 / ace3pro / ace5 / ace5竞速版 / ace3v / pad mt6983 / padpro / turbo6v / turbo6x）
- `CONFIG_UDMABUF` —— 26 个机型有
- 其余 6 个机型 4 项都没有

结论：17 系统的内核配置基本沿用 16 系统，没有结构性变化。CI 的 Add Configuration Settings 现在按 `tools/android17-config-delta.tsv` 给对应机型补上这 4 个开关（与原厂 17 config 一致），其余机型不动。

## 6.18 构建踩坑（OnePlus 16 实测）

- `CONFIG_GENDWARFKSYMS=y`：SukiSU 的 `kernel/kbuild-config/cflags.mk` 在非 DEBUG 构建里给 unity 的 `core/init.o` 加 `-g0`；该对象里有 KPM 的 `EXPORT_SYMBOL`，gendwarfksyms 要读它的 DWARF → 报 `dwarf_get_units failed: no debugging information?`。CI 在 `KERNEL_MM>=618` 时去掉这个 `-g0`。
- `CONFIG_WERROR=y` → `link-vmlinux.sh` 给 `resolve_btfids` 传 `--fatal_warnings`；KSU 集成后的 BTF 有同名重复类型（`WARN: multiple IDs found for 'module' ...`）→ `vmlinux.unstripped ... Error 255`。6.1/6.12 的老构建本来也有这几条 WARN，只是没有 `--fatal_warnings`。CI 在 6.18 里 `kcfg_set CONFIG_WERROR=n`。

## 自建 OnePlus 16 源码库（fork）

OnePlus 16 的 17 系统源码已 fork 到 `xiaoxin-66`（分支都是 `oneplus/sm8975_c_17.0_oneplus_16`）：

| fork 仓库 | 改动 |
|---|---|
| `xiaoxin-66/android_kernel_common_oneplus_sm8975` | 去掉 `scripts/Makefile.dtbs` 里旧 qcom-dtc 不认的 `-Wno-interrupt_map` |
| `xiaoxin-66/android_kernel_oneplus_sm8975` | 补 25 条缺失的 OPLUS 符号链接（`include/soc/oplus/*`、`include/linux/sa_*`、`include/linux/osi_healthinfo.h` → `sched_assist/` 等） |
| `xiaoxin-66/android_kernel_modules_and_devicetree_oneplus_sm8975` | 原样 fork（备用） |

CI 的 `make-public-manifest.py` 新增 `--fork-owner`：给 `oneplus_16` / `oneplus_16_aosp` 生成公共清单时，把设备清单里 `OnePlusOSS` 的 origin 项目换成 `xiaoxin-66` 的 fork。其余机型仍走 OnePlusOSS 原厂源。

## 17 大版本在构建里怎么生效（2026-12-29 修）

`ANDROID_VERSION` 原先只看清单 revision（OnePlusOSS 只有 16 源码分支 → `16.0.0`），`device-platforms.tsv` 里改的 17 只是解析失败时的兜底 —— 所以 Ace 5 用 17 选项编出来还是 `Android16.0.0(6.1.141)`，17 的原厂 config 增量也没生效。
现改为：机型表 Android 大版本与源码分支不一致时以机型表为准 → 17 机型 `ANDROID_VERSION=17.0.0`、`ANDROID_SHORT_VERSION=17`（`android17-config-delta.tsv` 的 4 个开关块随之生效）。
内核号：原厂 17 的 `6.1.157` 是 17 源码编出来的；OnePlusOSS 只有 16 分支（6.1.141），所以当前编出的内核串仍是 `6.1.141-*`（刷入时 AK3 Kver Align 会按原机改写）。
- 6.18 Kleaf 的产物在 `out/<variant>/dist/`：`Image` 有 4k（`msm-kernel-art-perf`）和 16k（`...perf16k`）两套，原厂内核串带 `-4k` → 只取非 16k 的那套；`vmlinux`/`vmlinux.symvers` 也在同一个 dist 里。Image 候选和 `patch_crc_targeted.py` 的 vmlinux 候选都已补 `out/*/dist/`。
- 17 系统原厂内核号（如 Ace 5 的 6.1.157，16 源码分支是 6.1.141）：新增 `tools/android17-kernel-versions.tsv`（36 机型），`Kernel Version Handling` 在没手填 `RESUBLEVEL` 时自动把 SUBLEVEL 对齐到原厂 17 的号 → 产物名 `Android17.0.0(6.1.157)`。
- 只改 SUBLEVEL 后 release 串后半段还是随机伪官方后缀（`6.1.157-android14-1-o-g…`），刷入后「关于手机 → 内核版本」跟原厂 17 的 `6.1.157-android14-11-o-gdc612721d560` 对不上：`SUFFIX` 留空时现在自动用 `tools/android17-kernel-versions.tsv` 第 3 列的整段后缀，release 串与原厂 17 逐字一致。
