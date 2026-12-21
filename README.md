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

## 支持机型（37 台，全自动）

机型清单在 `configs/devices.tsv`，一行一台：内部标识、中文名、平台、分支关键字、是否参与全自动。

| 平台 | 机型 |
| :--- | :--- |
| SM8750 | 一加 13 / 13S / 13T、Ace5 Pro、Ace6、平板 2 Pro、平板 3 |
| SM8650 | 一加 12 / 13R、Ace5、Ace3 Pro、平板 2、平板 Pro |
| SM8550 | 一加 11 / 12R / Open、Ace3、Ace2 Pro |
| SM8475 | 一加 11R / 10T、Ace2、Ace Pro |
| SM8450 | 一加 10 Pro |
| SM8350 | 一加 9 / 9 Pro / 9RT |
| SM8850 | 一加 15 / 15T、平板 3 Pro、平板 4 |
| MT6991 | 一加 Ace5 至尊版 |
| MT6897 | 一加 Nord CE5 |
| MT6878 | 一加平板 Go2、Nord CE6 Lite、Turbo 6X |
| SM6375 | 一加 Nord CE4 Lite、Nord CE3 Lite |

37 台机型的分支全部逐一核对过 OnePlusOSS 真实分支，0 个错配。

**全自动模式**：`device` 默认就是「自动构建全部机型」，点 Run workflow 什么都不用改，会展开成 37 个并行任务（按 `max_parallel` 控制并发，默认 4），每台单独出一份刷入包。

**中文选项**：Actions 里所有下拉项都是中文，脚本内部用 `lib/common.sh` 的中文归一化层转成内部参数，例如「极速（浅克隆）」→ true、「跳过」→ false、「不集成（纯净内核）」→ None、「伪官方随机（推荐）」→ fake。

**官方 manifest 优先**：OnePlusOSS 的单仓库其实是薄树（内核本体在 `android_kernel_common_oneplus_*`），所以流水线会先尝试用 `OnePlusOSS/kernel_manifest` + 机型 xml（如 `oneplus_ace5_pro_b.xml`）通过 `repo` 拉完整官方树，失败才回退单仓库克隆 + 第三方补缺。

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

