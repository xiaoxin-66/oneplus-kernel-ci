# oneplus-kernel-ci

一加机型内核的 GitHub Actions 构建流水线。设计原则只有一个：**默认产物必须能开机**，所有增强功能都是可失败、可跳过的旁路。

## 目录

```
.github/workflows/build.yml    构建入口
.github/workflows/cleanup.yml  运行记录与缓存清理
lib/common.sh                  公共函数
scripts/disk_clean.sh          Runner 磁盘清理
scripts/repo_sync.sh           源码 + AOSP clang 工具链
scripts/apply_patches.sh       Root 管理器内核层 / SUSFS / 配置片段
scripts/build.sh               编译与产物归一化
scripts/pack_ak3.sh            AnyKernel3 打包(含刷入界面文本)
configs/                       可选的机型配置片段
```

## 支持机型（51 台，全自动）

机型清单在 `configs/devices.tsv`，一行一台：内部标识、中文名、平台、manifest 分支、机型 xml、分支关键字、是否参与全自动。

| 平台 | 机型 |
| :--- | :--- |
| SM8850 | 15、15T、平板 3 Pro、平板 4 |
| SM8845 | 15R、Ace6T |
| SM8750 | 13、13S、13T、Ace5 Pro、Ace6、平板 2 Pro、平板  3 |
| SM8735 | Nord 6、Turbo 6 |
| SM8650 | 12、13R、Ace3 Pro、Ace5、平板 2、平板 Pro |
| SM8635 | Nord 5 |
| SM8550 | 11、12R、Ace2 Pro、Ace3、Open |
| SM8475 | 10T、11R、Ace2、Ace Pro |
| SM8450 | 10 Pro |
| SM8350 | 9、9 Pro、9RT |
| MT6991 | Ace5 至尊版、平板 2（天玑） |
| MT6897 | Nord CE5、平板（天玑） |
| MT6878 | 平板 Go2、Turbo 6X、Nord CE6 Lite |
| MT6835 | N6、N6X |
| SM7675 | Ace3V、Nord 4 |
| SM7635 | Nord CE6、Turbo 6V |
| SM7550 | Nord CE4 |
| SM6375 | Nord CE4 Lite 5G、Nord CE3 Lite 5G |

51 台机型全部对齐 OnePlusOSS 官方仓库：38 台直接使用官方 `kernel_manifest` 机型 xml（完整内核树，无需猜分支），13 台（9/9 Pro/9RT、Nord CE5、Ace5 至尊版、N6/N6X、平板 Go2、Nord CE6 Lite、Turbo 6X、平板（天玑）、平板 2（天玑）、Nord CE3 Lite）无 manifest 入口，走单仓库克隆 + 第三方补缺。分支关键字已逐条比对真实分支，0 个错配。

**全自动模式**：`device` 默认就是「自动构建全部机型」，点 Run workflow 什么都不用改，会展开成 51 个并行任务（按 `max_parallel` 控制并发，默认 4），每台单独出一份刷入包。

**中文选项**：Actions 里 37 个输入项全部是中文，脚本内部用 `lib/common.sh` 的中文归一化层转成内部参数，例如「极速（浅克隆）」→ true、「跳过」→ false、「不集成（纯净内核）」→ None、「伪官方随机（推荐）」→ fake。

## 选项一览（37 项，全中文）

| 分组 | 选项 | 说明 |
| :--- | :--- | :--- |
| 机型 | 机型 | 默认「自动构建全部机型」，也可单选一台或自定义 manifest |
| 机型 | 自定义 manifest 地址 / 分支 | 只有选「自定义 manifest」时生效 |
| 机型 | 动态清单仓库所有者 | 默认 OnePlusOSS，换镜像源时改这里 |
| 机型 | 指定内核分支 | 留空自动匹配；填了就按填的克隆 |
| 源码 | 官方源码补缺 / 自定义补缺源码 | 官方树不全时按候选顺序只补缺失文件 |
| Root | Root 管理器 / 管理器分支 | SukiSU Nova、FinaSU、BaKaSU、KernelSU、KernelSU-Next 或纯净内核 |
| Root | 内核模块实现方式 | KPM 走官方 setup.sh 注入，KPN 走手动集成（drivers/kernelsu + Makefile/Kconfig） |
| Root | 管理器版本标识 / 内置分支名 | 版本标识默认 `HuiMiao`（仅往版本串里加这一段）；内置分支名传给 setup.sh |
| SUSFS | 集成 SUSFS / 下载方向 / 回退 / SUSFS-DEV | 补丁按内核主次版本匹配，匹配不上整段跳过；回退支持提交哈希、次数、-1 关闭 |
| 编译 | 极速编译 | 用树内预置 clang 直接 make，跳过官方脚本整套检查（默认开启） |
| 源码 | 克隆方式 | 极速（浅克隆）/ 完整（全量） |
| 内核 | 内核版本后缀 / 后缀模式 | 自定义优先，留空按伪官方随机 / 纯随机 / 不加后缀 |
| 内核 | SUBLEVEL 覆写 | 改 `Makefile` 的 SUBLEVEL 并同步显示版本 |
| 内核 | 构建时间串 | 填 `F` 用当前 UTC，`-1` 关闭，也可手写整串 |
| 内核 | defconfig | 留空自动选 `gki_defconfig` |
| 存储 | ZRAM 总开关 / 压缩算法 / 大小 | 算法支持 lz4kd、lz4、lzo、zstd；5.10 自动跳过 |
| 打包 | dtbo 替换 | 默认跳过，替换属风险项 |
| 增强 | BBG 关键分区写入保护 | 从上游补丁库取补丁，`git apply --check` 通过才打 |
| 增强 | NETFILTER 网络功能拓展 | 追加 iptables/nftables/conntrack 等配置项 |
| 增强 | CCM 拥塞控制 | 追加 BBR、FQ、ECN 等配置项 |
| 增强 | 升级 LZ4 上游 | 跑上游 `apply_lz4_oplus.sh`，失败保持原样 |
| 增强 | NoMount 元模块 | 跑上游内核侧 setup 脚本，失败跳过 |
| 增强 | Unicode 不可见字码点修复 | 按内核版本取 6.1+ / 6.1- 补丁，检查通过才打 |
| 增强 | 风驰驱动 HMBIRD | 按平台分支取 `fengchi_<机型>.patch`，检查通过才打 |
| 增强 | DroidSpaces 容器支持 | 追加 namespace/cgroup/overlay 配置项 |
| 增强 | Re-Kernel | 上游对 5.10+ 是 LKM 模块方案，不进内核，如实跳过 |
| 运行 | 空间清扫 / 本次缓存 | 可关掉磁盘清理和 ccache，便于排查 |
| 运行 | 并行数 | 全自动模式的 `max-parallel`，默认 4，上限压到 20 |

**增强项一律"能做就做、做不了就跳过"**：每个补丁都先 `git apply --check`（失败再 `patch --dry-run`），两份检查都不过就整段跳过并打警告，绝不写半截补丁——这是保证刷入能开机的底线。

**官方 manifest 优先**：OnePlusOSS 的单仓库其实是薄树（内核本体在 `android_kernel_common_oneplus_*`），所以流水线直接按机型表里的 manifest 分支 + 机型 xml（如 `oneplus/sm8750` + `oneplus_ace5_pro_b.xml`）用 `repo` 拉完整官方树，失败才回退单仓库克隆 + 第三方补缺。

**暂未覆盖**：Nord N30 SE 5G、10R、Nord 3、Ace、Ace 竞速版、Ace5 竞速版、Ace6 至尊版、平板 Lite、平板（MT6983）、Ace2V 在 OnePlusOSS 没有可用的内核分支或 manifest xml，硬塞会直接编译失败，故未列入；后续官方放源再加一行即可。


## 支持的 Root 管理器（可自选）

| 选项 | 上游仓库 | 版本串风格 | 品牌化后的显示 |
| :--- | :--- | :--- | :--- |
| SukiSU Nova（推荐） | `SukiSU-Nova/SukiSU-Nova` | `v$(VERSION_TAG)-<sha>@<branch>` | `v3.0.0-HuiMiao@builtin-new[cde5ddcb]` |
| FinaSU | `LyraVoid/FinaSU` | `v<tag>-<sha>@<branch>` | `v2.1.1-HuiMiao@builtin-new` |
| BaKaSU | `Baka-SU/BakaSU` | `CONFIG_KSU_FULL_NAME_FORMAT` 模板 | 配置片段写入 `v%TAG_NAME%-HuiMiao@builtin-new[%COMMIT_SHA%]` |
| KernelSU | `tiann/KernelSU` | 同 SukiSU | 同上 |
| KernelSU-Next | `KernelSU-Next/KernelSU-Next` | 同 SukiSU | 同上 |
| 不集成（纯净内核） | — | — | 刷入界面对应项如实显示未集成 |

原 `SukiSU-Ultra` 上游已整体并入并改名为 `SukiSU-Nova`（旧地址会 301 到新仓库），所以选项里只保留「SukiSU Nova」；填 `SukiSU`、`SukiSU Ultra` 之类的旧叫法也会自动归到 Nova。

集成方式：优先跑各仓库自带的 `kernel/setup.sh`（传内置分支名；BaKaSU 无参数即取最新 tag），失败则走源码兜底——普通管理器克隆到 `KernelSU/` 再软链 `drivers/kernelsu`；BaKaSU 因为 Kbuild 强制要求 submodule，会改用 `git submodule add` 方式接入，否则它会直接 abort。

## 刷入后版本显示（只加 HuiMiao，其余不动）

管理器「内核完整版本」读的是内核侧编译进去的版本串。流水线只在**版本标签后面插入一段 `-HuiMiao`**，sha、分支、方括号、`if` 判断等上游原有结构一律不碰：

| 管理器 | 上游原串 | 改后 |
| :--- | :--- | :--- |
| SukiSU Nova | `v$(VERSION_TAG)-$(sha)@$(branch)` | `v3.0.0-HuiMiao-cde5ddcb@builtin-new` |
| FinaSU | `v$(tag)-$(sha)@$(branch)` | `v2.1.1-HuiMiao-<sha>@main` |
| BaKaSU | `%TAG_NAME%-%COMMIT_SHA%` | 配置片段写 `%TAG_NAME%-HuiMiao-%COMMIT_SHA%` |
| KernelSU / KernelSU-Next | 未定义 `KSU_VERSION_FULL` | 保持上游原样，只打一条提示 |

配套表现（以 Ace5 Pro / 6.6.118 为例）：

| 位置 | 显示 |
| :--- | :--- |
| 内核版本 | `6.6.118-android15-8-gxxxxxxxxxxx-4k`（`uname -r`，跟「内核版本后缀」有关） |
| 内核完整版本 | `v3.0.0-HuiMiao-cde5ddcb@builtin-new` |

想换品牌名就改「管理器版本标识」，脚本已存在 `HuiMiao` 时会自动跳过，重复跑不会插两遍。

## 编译失败时怎么看原因

`make` 失败时上层只会抛出 `kernel/Makefile:242: __sub-make Error 2`，真因被包在递归调用里。现在流水线会自动做三件事：

1. 编译阶段用 `--output-sync=target`，日志不再互相穿插；
2. 失败时在步骤日志里打印「关键报错行 + 触发点前 30 行上下文 + 日志尾部 60 行」；
3. 同一份摘要写进 Job Summary（Actions 运行页那一段），并上传 `out/build.log`。

## 极速编译（复刻参考仓库 FAST_BUILD）

默认开启，编译顺序变成：**极速编译 → 官方脚本 → 通用 make**，前一步失败自动回落下一步，不会卡死。

极速编译具体做了什么：

1. **用树内预置 clang**：从 `kernel_platform/prebuilts*/clang/host/linux-x86/clang-*` 里挑，不用每次下载 toolchain；找不到才用 `CLANG_DIR` / 系统 clang。
2. **ccache 包在编译器外层**：生成 `cc-wrapper`，`CC` / `HOSTCC` 都指向它，命中缓存时单文件编译近乎零成本。
3. **thin LTO 缓存**：生成 `ld-wrapper`，给 `ld.lld` 加 `--thinlto-cache-dir` 和 3G 缓存策略，重复链接大幅提速。
4. **去掉拖慢编译的开关**：`-no-canonical-prefixes`、`-fno-stack-protector`、`-fdebug-prefix-map` / `-ffile-prefix-map`（路径重映射，ccache 命中率更高）、`-O2 -pipe`、`-Wno-error`。
5. **pahole 自适应**：树内有就用预置的，没有就自动关 `CONFIG_DEBUG_INFO_BTF`，避免 BTF 生成阶段报错。
6. **Build 日志按目标分段**：`--output-sync=target`，失败时能直接看到真正的 `error:` 行，不会再被 `__sub-make Error 2` 挡住。

## 官方构建入口优先

manifest 拉下来的完整树（`kernel_platform/`）自带一加入口：`kernel_platform/oplus/build/oplus_build_kernel.sh sun perf`。它内部已经把 KMI/GKI 的 defconfig 组合、dtbo、签名串起来了，直接 `make Image` 反而容易失败。

现在 `build.sh` 会先找这个脚本，找到就走官方入口（`LOCALVERSION` 用环境变量注入后缀），产物从 `kernel_platform/out` 里回收、版本从 `kernel.release` 读取；官方入口跑不起来才回落到通用 `make Image`。

## 源码不完整时自动补缺拼接

官方 OnePlusOSS 仓库有时不全（分支被删、只放部分模块、某机型分支还没发布），以前这会直接克隆失败或编译报错。

现在 `repo_sync.sh` 会先做完整性检查，逐一核对内核主树必备标记：

```
Makefile  Kbuild  init/Makefile  kernel/Makefile  mm/Makefile  fs/Makefile
drivers/Makefile  net/Makefile  arch/arm64/Makefile  arch/arm64/configs
scripts/Makefile.build  include/linux/kernel.h
```

缺任一项即判定源码不完整，按以下顺序尝试第三方源码补齐（`rsync --ignore-existing`，**只补缺失文件，绝不覆盖官方已有文件**）：

1. `thirdparty_repo` 手填的仓库（逗号分隔，支持 `url@分支`，优先级最高）
2. `LineageOS/android_kernel_oneplus_<soc>`（完整可编译主树，首选填充源）
3. `OnePlusOSS/android_kernel_common_oneplus_<soc>`（公共模块）
4. `OnePlusOSS/android_kernel_modules_and_devicetree_oneplus_<soc>`（模块与设备树）

补齐后再次校验；若关键目录仍缺，**直接失败并说明缺什么**，不会白跑 40 分钟再报编译错误。官方仓库完全拉不到时，也会走这条路径，用第三方树拼出完整源码并给出「非纯官方树」的风险警告。

| 场景 | 行为 |
| :--- | :--- |
| 官方完整 | 通过检查，纯官方树编译 |
| 官方缺文件 | 自动补缺，日志列出补齐数量与来源 |
| 官方仓库不可用 | 全量从第三方拼，输出风险警告 |
| 补缺关闭且关键文件缺 | 立即失败，提示具体缺失项 |
| 补缺仍不完整 | 立即失败，提示用 `thirdparty_repo` 指定 |

补缺数量与来源会写入 `TP_FILLED` / `TP_FROM` 环境变量，可在日志和打包环节查证。

## 编译流程

```
repo_sync.sh  →  apply_patches.sh  →  build.sh  →  pack_ak3.sh
   取源码            打补丁/接SUSFS      make 编译      打包 AK3 刷机包
```

1. **repo_sync.sh**：`git ls-remote` 动态选分支 → 浅克隆源码 → 完整性检查 → 缺文件时第三方拼接补齐 → 定位内核根目录 → 下载 AOSP clang（r510928 → r547379 → r487747c → r522817 顺序回退）
2. **apply_patches.sh**：按需接入 SUSFS（按内核主次版本匹配 `susfs4ksu`，失败自动跳过）、Root 方案走官方 `kernel/setup.sh`
3. **build.sh**：`make O=out ARCH=arm64 CC=clang LLVM=1`，产物自动归一化为 `Image` / `Image.gz`，dtb 缺失不中断
4. **pack_ak3.sh**：注入机型、内核版本、Root 方案、制作人与频道菜单，输出可刷 zip

## 使用

1. 仓库 `Settings → Actions → General`，Workflow permissions 选 **Read and write permissions** 并保存。
2. `Actions → Kernel Build Action → Run workflow`，选机型和开关。
3. 产物在 `Release` 与 `Artifacts` 里，文件名 `AK3_<机型>_<Root>_<内核版本>_<时间>.zip`。


## 刷入界面

刷入时顶部横幅显示：机型 / 代号 / 内核版本 / Root 方案 / **制作人 HuiMiao** / 构建时间。

写入完成后会出现作者频道菜单，用音量键选择：

| 界面 | 音量上 | 音量下 | 电源键(锁屏键) |
| :--- | :--- | :--- | :--- |
| 是否前往总频道 | 前往 | 跳过 | 退出 |
| 选择频道 | QQ 频道 | TG 频道（需要 VPN） | 退出 |

20 / 30 秒无操作按“跳过 / 退出”处理，菜单不会卡住刷入流程。

- QQ 频道号：`HX00000OvO`（在 QQ「频道」里搜索）
- TG 频道：`@OnePlusXingQiu`（需先连 VPN）

recovery 内没有浏览器、QQ、Telegram，菜单只负责把链接打印到屏幕，重启后需手动打开。

## 开机安全设计

- **不替换 dtbo**：`patch_dtbo` 默认关闭。dtbo 与具体固件版本强绑定，换错是最常见的卡开机原因。
- **不伪造补丁**：所有补丁在应用前先 `--dry-run`，不匹配就跳过；不存在“强行打进去”的路径。
- **配置片段可失败**：未知 kconfig 符号只会被丢弃并警告，不影响编译产物结构。
- **Root 层可缺失**：`setup.sh` 失败即回退为纯净内核，仍可正常开机。
- **AK3 保留 `patch_vbmeta_flag=auto`**：由 AK3 自行处理 AVB 标记，不手工改 vbmeta。
- **`devicecheck` 关闭**：避免 recovery 环境 `getprop` 异常导致误判中止；机型正确性由你自己在构建时选定。

## 无法保证的部分

内核能否开机还取决于：源码树与目标固件版本是否一致、厂商 GKI 与 vendor 模块的 ABI 是否匹配、你设备的实际分区布局。CI 只能保证“编译产物结构正确、刷入脚本逻辑正确”，**不能替代真机验证**。首次刷入务必先备份 boot 分区。

## 已知限制（无法靠代码消除）

1. **只编译内核与 dtb，不含 vendor 配置**：仅有 `gki_defconfig` 时编出的是 GKI 通用配置，能开机但相机、指纹等依赖 vendor 模块的功能需要配套 vendor_dlkm 才能完整。
2. **必须与设备 boot/vendor_boot 结构匹配**：跨大版本刷入（如 15 的设备刷 16 的内核）即使编译成功也可能不开机，换版本前先确认设备当前系统版本。
3. **AVB/verity 未做签名**：AK3 只做 `patch_vbmeta_flag=auto`，若设备启用了严格校验或处于回锁状态，刷完需要自行 disable verity 或格式化 data。
4. **SUSFS 补丁按内核版本匹配**：匹配不上会自动跳过，这是设计行为，不是 bug。
5. **无法真机验证开机**：仓库能保证脚本不出错、失败有明确原因、不产半成品，但开机与否最终取决于设备状态。

