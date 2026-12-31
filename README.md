# Kernel Build Action

一加全机型内核自动化构建 · 制作人 **HuiMiao / 灰渺**

仓库：`xiaoxin-66/oneplus-kernel-ci`　工作流：`Kernel Build Action`　许可：MIT

无需本地环境，在 GitHub 网页上选一个机型、点一次运行，就能拿到可直接刷入的 AnyKernel3 刷机包（带 SukiSU Nova / SUSFS 内核支持）。全部逻辑都在 Actions 里跑完，你只需要下载产物。

---

## 一、快速开始

1. 打开仓库的 **Actions** 页面，左侧选择 **Kernel Build Action**。
2. 点右上角 **Run workflow**，分支保持 `main`。
3. 在 `配置文件` 下拉里选你的机型（共 59 个选项，覆盖一加手机主线与 _b/_v 常用变体），其余参数保持默认即可。
4. 点绿色 **Run workflow** 开始构建。全程约 40~90 分钟（开了极速构建会更快）。
5. 构建完成后进入该次运行页面底部 **Artifacts**，下载 `AK3` 刷机包；开了 ZRAM 会多一个 ZRAM 模块包

> 只有你自己仓库的 Actions 才会跑你的构建，产物也只在你自己的 Artifacts 里，不会上传到别处。

---

## 二、参数说明

`Run workflow` 表单共 24 个输入（`DEVICES` 由 issue 勾选自动填入；手动运行留空就用 `FILE` 单台），全部有默认值，熟悉后按需改。

### 机型与版本标识

| 参数 | 类型 | 默认 | 说明 |
|---|---|---|---|
| `DEVICES` | 文本 | 空 | 多选机型（逗号/空格分隔）。issue 模板勾选后自动填这里；手动运行留空就只编 `FILE` 那一台 |
| `FILE` | 下拉 | `oneplus_15 · Android 17 · 6.12.69` | 单机型配置，59 个选项覆盖一加手机与平板常用机型（含 `_b` / `_v` / `_u` / `_t` / `_s` 变体）（Nord / Ace / 数字旗舰 / Pad）。选项文字带 `· Android 17 · 6.1.157` 的 Android 大版本 / 内核版本标注，`plan` 会自动剥掉后缀只留机型 id。勾选式入口（issue）送来的机型优先；只选 `FILE` 就只编这一台 |
| `SUFFIX` | 文本 | 空 | 自定义内核后缀。留空自动生成随机伪官方后缀，填 `-1` 关闭后缀 |
| `RESUBLEVEL` | 文本 | 空 | 自定义内核 SUBLEVEL 等级欺骗 |
| `BUILD_TIME` | 文本 | `Wed Jul 15 11:18:49 UTC 2026` | 自定义构建时间。填 `F` 使用当前 UTC 时间，填 `-1` 关闭 |
| `SU_MANAGER` | 下拉 | `SukiSU Nova` | Root 管理器内核层五选一：`SukiSU Nova` / `FinaSU` / `BaKaSU` / `KernelSU` / `KernelSU-Next`。详见第六节 |
| `KSU_META` | 文本 | `main/builtin/HuiMiao/` | 管理器内核标识，四段格式：`分支名/内置分支名/版本标识/回退提交`。**前两段可以填 `auto`**（或 `-`、留空），由工作流自动识别真实分支并写回环境变量与版本串 |

### Root 与内核模块

| 参数 | 类型 | 默认 | 说明 |
|---|---|---|---|
| `KPM` | 下拉 | `N/A` | 内核模块实现方式，可选 `KPM`（patch_linux 直接修补）、`KPN`（kptools + kpimg 打包）、`N/A` 关闭 |
| `SUSFS_CI` | 下拉 | `N/A` | SUSFS 模块下载方向：`CI` 从工作流产物取、`Release` 从发行版取、`N/A` 不装 |
| `SUSFS_META` | 文本 | 空 | 回退 SUSFS 版本，可填提交哈希或回退次数，`-1` 关闭 |
| `SUSFS_DEV` | 布尔 | 关 | 是否拉取 SUSFS-DEV 分支 |

### 补丁开关

| 参数 | 类型 | 默认 | 说明 |
|---|---|---|---|
| `LSM_BBG` | 布尔 | 开 | 关键分区写入保护（BBG） |
| `NETFILTER` | 布尔 | 开 | 网络功能拓展 |
| `CCM` | 布尔 | 开 | 网络拥塞控制（BBRv1 + BBRv3 + ECN） |
| `NOMOUNT` | 布尔 | 关 | NoMount 挂载元模块 |
| `UNICODE_BYPASS` | 布尔 | 关 | Unicode 不可见码点绕过读取漏洞修复（按内核版本自动选 6.1+ / 6.1- 补丁） |
| `SCHED_HMBIRD` | 布尔 | 关 | 风驰驱动 1.0 |
| `DROID_SPACES` | 布尔 | 关 | DroidSpaces 轻量级 Linux 容器支持 |
| `RE_KERNEL` | 布尔 | 关 | Re-Kernel |
| `ZRAM` | 文本 | `0/lz4kd/8589934592` | 三段格式：`开关/算法/大小`。`0` 关闭；如 `1/lz4kd/8589934592` 为开启 lz4kd 算法、8GB |
| `LZ4_UPDATE` | 布尔 | 关 | 是否把 LZ4 升级到上游最新 |
| `VENDOR_ABI_BYPASS` | 仓库变量 | `0` | 全局放行厂商模块 `__versions` CRC。**实测开这个会 5 秒黑屏**（不匹配的厂商模块也被加载），默认改回定向改 CRC 槽 |
| `VENDOR_EXT_ABI` | 仓库变量 | `1` | 给原厂 `oplus_bsp_sched_ext.ko` 补内核侧符号壳。只在 `HMBIRD_ENABLE=0` 时生效（`=1` 时补丁已自带这些符号，再补会重复定义） |
| `VENDOR_EXT_MODULE` | 仓库变量 | `remove` | 刷入后删掉原厂 sched_ext 模块，避免与内置风驰双份注册。**守卫按实际取证**：`Detect In-Kernel HMBIRD` 确认源码里有 hmbird 且 `CONFIG_HMBIRD_SCHED=y` 才动手；想 A/B 对照设 `keep` |

### 构建与缓存

| 参数 | 类型 | 默认 | 说明 |
|---|---|---|---|
| `FAST_BUILD` | 布尔 | 开 | 极速构建。失败会自动回落到官方脚本重试 |
| ~~`DYNAMIC_REPO`~~ | — | 已固定 `auto` | 该输入已移除，动态清单仓库 owner 自动跟随附录仓库，表单不再出现上游账号名 |
| `SPACE_NOCLEAN` | 布尔 | 关 | 停用工作区空间清扫（排查问题时可开） |
| `BUILD_NOCACHE` | 布尔 | 关 | 本次不读也不写缓存（缓存疑似污染时用） |

### 扩展功能（本仓库新增）

| 参数 | 类型 | 默认 | 说明 |
|---|---|---|---|

---

## 三、产物说明

### AnyKernel3 刷机包

命名格式沿用上游各管理器分支的写法：

```
AnyKernel3_<管理器>_<管理器版本号>_<机型显示名>_Android<大版本>(<内核版本>)<后缀>
```

- `<管理器>`：`SukiSUNova` / `BakaSU` / `FinaSU` / `KernelSU` / `KernelSUNext`
- `<管理器版本号>`：该管理器分支的提交数 + 偏移（SukiSUNova `+30996`、BakaSU `+30700`、其余 `+30000`），跟着上游一起涨
- `<后缀>`：ZRAM 算法、KPM/KPN、BBG、`_ILH`、DroidSpaces、Re-Kernel、LZ4、风驰标记（原版 `_FENGCHI` / 移植 `_AEC5FengchiPort`）

例如：`AnyKernel3_SukiSUNova_31500_OnePlus15_Android16(6.12.58)_LZ4UPD_FENGCHI`

刷入时在管理器里显示的文案（已换成我们自己的标识）：

刷入一开头，先用 7 行 `#` 像素字把「HuiMiao」打出来；点阵大小**自动适配屏幕**：读 `/sys/class/graphics/fb0/virtual_size`、`fb0/modes` 或 `wm size` 得到屏宽，1080p 用 1 倍、1440p 用 2 倍，平板最高 4 倍（读不到按 1080 处理），每行间隔 0.05 秒，然后接横幅：

```
   #   # #   #  #  #   #  #   ###   ###
   #   # #   #     ## ##     #   # #   #
   #   # #   #  #  # # #  #  #   # #   #
   ##### #   #  #  # # #  #  ##### #   #
   #   # #   #  #  #   #  #  #   # #   #
   #   # #####  #  #   #  #  #   # #   #
   #   #        #  #   #  #   ###   ###
```

像素字只用 ASCII 的 `#` 和空格：recovery 与各管理器的字体都是等宽，不会像 `█` 方块字符那样在某些 CJK 字体里宽度翻倍、整块画歪。想改节奏就在 `Rebrand Flash Text` 里调 `sleep 0.05`。

横幅同样是方框排版：一条 41 格框线，机型与版本都是真实回填（版本直接读包内 `Image` 的 `Linux version` 串）：

```
 ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    一加定制内核   ·   HuiMiao / 灰渺
    机型   oneplus_ace5_b
    版本   6.1.141-android14-11-o-g28503fa74f29-HuiMiao
    QQ 频道   HX00000OvO
    TG 频道   @OnePlusXingQiu   (需 VPN)
 ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
```

- `kernel.string`：`OnePlus Kernel by HuiMiao`
- 上游模板原来的 `=============` / `-----------------` ASCII 分隔线统一换成同一套框线，开合对应
- 结束横幅：`√ 刷 入 完 成` + `制作人 HuiMiao / 灰渺` + `首次开机会慢一点，耐心等` + `卡第一屏就回刷原厂 boot`
- 横幅插在 `properties` 块之后，不依赖上游某一行文案：换成原版 osm0sis 模板也照样出现

Magisk 检测、SUSFS 模块安装、音量键选择等交互逻辑保持原样，没有改动。

### AK3 内置开机画面

仓库 59 个机型中有 32 个机型文件（对应 33 个仓库机型选项）已带专属开机画面（完整对照见 [docs/ak3-splash.md](docs/ak3-splash.md)）。这些机型的 AK3 包根目录会多一个 `splash.img`：

- 构建时从本仓库 Release `splash-girl-v1` 下载对应素材，SHA-256 校验后放入包内。
- 刷入内核时，安装脚本会同步写入 `splash_a` / `splash_b`（没有 A/B 槽时写 `splash`），不会动 `splash_odm`。
- 写入前会尝试把原分区备份到 `/sdcard/<分区>_backup_<时间>.img`；`/sdcard` 不可写时跳过并在刷入界面提示。
- 其余 26 个仓库机型没有对应开机画面，包内不会带 `splash.img`，脚本自动跳过。

### 随包模块（一次刷入全搞定）

刷机包里现在自带 `modules/` 目录，**单独模块不用再去单独下载安装**：

| 包内文件 | 什么时候会有 | 刷入行为 |
|---|---|---|
| `modules/zram-<算法>.zip` | `ZRAM` 第一段填 `1` | 询问一次，音量上跳过 / 音量下安装 |

刷入流程：

1. 刷完内核，如果包内有 ZRAM 等可选模块，问一次：

```
   │ · 可选  zram-lz4kd.zip
   ├────────────────────────────────────────────────
   │   音量下 = 一起装上    音量上 = 跳过
   │   正在等按键 ...
```

安装器识别顺序：`ksud`（`/data/adb/ksud` → `/data/adb/ksu/bin/ksud` → `/data/adb/sukisu/ksud`），都没有则回落 `magisk --install-module`。

`SUSFS 模块`（`ksu_module_susfs_*.zip`）仍走原来的独立询问逻辑，和随包模块互不影响。ZRAM 模块仍单独产出压缩包。



### ZRAM 模块包

命名格式：`<仓库名>_ZRAM_<机型显示名>_HuiMiao_<内核版本>`，仅在 `ZRAM` 第一段填 `1` 时生成，刷完主包再刷这个包启用 ZRAM。

### 管理器里的版本号

默认 `KSU_META` 为 `main/builtin/HuiMiao/`，管理器「内核完整版本」显示为：

```
v3.0.0-HuiMiao@builtin-new[提交]
```

想换成别的标识，改 `KSU_META` 第三段即可；留空则不改版本串。

---

## 四、目录结构

```
.github/workflows/
  build.yml            # 主工作流（Kernel Build Action），全部构建逻辑
  cleanup.yml          # 清理工作流与缓存
patches/               # 各类内核补丁
  bbrv3/               # BBRv3 + sysctl 修补（5.10 / 5.15 / 6.1 / 6.6）
  ntsync/              # ntsync 及各版本兼容补丁
  susfs/               # SUSFS 兼容补丁
  kpm/patch_linux      # KPM 修补工具
  kpn/                 # KPN 工具（kptools-linux + kpimg-linux）
  fengchi/             # 风驰移植补丁（Ace 5 等上游没有分支的平台，见第七节）
  hmbird_patch.patch   # 风驰驱动
  ghost-task-for-midas.patch
  unicode_bypass_fix_6.1+.patch / 6.1-.patch
  fix_5.15.legacy      # 5.15 旧版本兼容
scripts/               # 工作流调用的辅助脚本
  SusfsCompat.kts / SusfsContext.kts   # SUSFS 兼容处理（Kotlin 脚本）
  defconfig_utils.sh                   # 内核配置合并
  maximize-build-space.sh              # 释放磁盘空间
  check_rejects.sh / check_unicode_format.py / cache_apt_pkgs.sh / cleanup-runs.sh
lib/ccache             # 自带 ccache 二进制，编译缓存用
ZRAM.zip               # ZRAM 模块源码包，流程会解压后编译
```

---

## 五、注意事项

**表单最多 25 个输入。** GitHub 对 `workflow_dispatch` 的输入数量有硬上限 25，超过整个工作流会判为无效、连 job 都不会启动。现在用了 23 个（删掉 `BUILD_ALL`、`HOT_SWITCH` 后），再加输入要留意别到 25，超了整个工作流会失效、新功能只能合并进现有参数。

**Actions 权限要开写。** 仓库 `Settings → Actions → General → Workflow permissions` 选 **Read and write**，否则产物上传和发版会失败。

**`ZRAM.zip` 必须提交进仓库。** 如果 `.gitignore` 里有 `*.zip`，这个包会被忽略，开了 ZRAM 会报找不到源码包。

**清理缓存的工作流要填显示名。** `cleanup.yml` 的 `workflow_name` 输入按工作流显示名匹配，这里要填 `Kernel Build Action`。

**极速构建失败是正常的兜底路径。** 极速构建（树内 clang + ccache）在部分老内核上会失败，流程会自动回落到官方脚本重编，日志里看到 `Fallback to Build Kernel` 成功即可。

**旧内核先跑最简版。** 5.10 / 5.15 机型第一次构建，建议 `KPM=N/A`、`SUSFS_CI=N/A`、所有补丁开关关、`ZRAM` 第一段填 `0`、`SUFFIX` 留空，先确认这版能开机，再逐项往上加（见第八节）。

**卡开机怎么办。** 刷入前务必备份原厂 `boot`（或 `init_boot`），异常时回刷原厂镜像即可恢复。首次开机时间会明显变长，这是正常的。

---

### 上游依赖仓库（要换镜像只改这 6 行）

构建过程会克隆几个上游仓库（刷机模板、风驰补丁、LZ4、清单附录、复刻源脚本）。它们的地址全部集中在 `.github/workflows/build.yml` 的 `jobs.build.env` 里：

| 变量 | 用途 |
|---|---|
| `UP_SRC_ACTIONBUILD` | 复刻源仓库：`scripts/`（defconfig 工具、SUSFS 兼容脚本）、`patches/`。**分支按 `SU_MANAGER` 自动切**（见第六节），所以每个管理器用的都是它自己那一版的脚本与补丁 |
| `UP_SRC_AK3` | 刷机模板：`anykernel.sh`、`tools/magiskboot`、SUSFS 模块安装 |
| `UP_SRC_SCHED` | 风驰补丁（`mt6991` / `sm8735` / `sm8750` 三分支） |
| `UP_SRC_LZ4` | LZ4 升级脚本 |
| `UP_SRC_APPENDIX` | 清单附录仓库（`owner|repo`），`DYNAMIC_REPO=auto` 时也按它的 owner 走 |

想全部换成自己的镜像，把这 6 行改成你的地址即可，其它代码不用动。`DYNAMIC_REPO` 默认 `auto`，表单上不再出现任何上游账号名。


### 清单解析兜底（解析失败不会炸在后面）

`Extract Manifest Info` 需要从清单 XML 的 `revision` 和仓库 README 里解析出 `CPU / ANDROID_VERSION / CPUD / BUILD_METHOD`。上游 README 改格式、清单缺字段时，以前会直接 `exit 1`，或者带着空参数一路跑到 `Build Kernel` 才报错。现在：

| 缺什么 | 兜底从哪来 |
|---|---|
| `CPU` / `ANDROID_VERSION` | `tools/device-platforms.tsv`（59 台机型真实平台表，先精确匹配，再退回去掉 `_v/_b/_bak` 的名字） |
| `CPUD` | 由机型名推导（`oneplus_ace5_b` → `oneplus_ace5`） |
| `BUILD_METHOD` | 默认 `gki_defconfig` |

- 用了兜底会在日志打 `::warning::`，并在 Job Summary 里记一行，一眼能看出这台用了兜底值。
- 如果机型表里也查不到该机型，仍然**硬失败**（不会静默产出错包）。
- 逻辑集中在 `scripts/manifest_fallback.sh`，可以单独跑：`bash scripts/manifest_fallback.sh oneplus_ace5_b cpu`。
- **只上传 build.yml 也能跑**：`Ensure Helper Scripts` 步骤内嵌了 `scripts/manifest_fallback.sh` 与 `scripts/ak3-extra-modules.sh` 的完整内容，仓库里没有这两个文件时自动写入（日志打 `notice`）；仓库里有就用仓库版本。`tools/verify.sh` 会比对两边是否一致，改了脚本忘记改内嵌会直接报错。


### 管理器安装包（保持上游原名，自动取最新）

刷机包根目录里的 apk 是**给你刷完自己装的管理器**，刷入脚本不会自动装它（recovery 里 `pm install` 不可靠）。文件名、版本号完全保持上游原样（如 `SukiSU_Nova_v3.0.1_35204-arm64-v8a-release.apk`），不改名、不改版本串。五个管理器（SukiSU Nova / FinaSU / BaKaSU / KernelSU / KernelSU-Next）走同一套取包逻辑。

- 取包方式：**SukiSU Nova 已迁到 Gitea 镜像（GitHub 仓库的 Actions 产物停在 2026-11-15），优先取镜像 manager-ci 预发布的 arm64-v8a APK（跟 main 最新提交一致），没有就取 releases/latest 的通用 APK；其余四个管理器照上游分支写法取 workflow 产物**：
  ```bash
  # 仓库 / workflow 文件 / 产物名，按管理器一一对应（与上游分支原文相同）
  SukiSU Nova → shirkneko/SukiSU（Gitea 镜像：优先 manager-ci 预发布的 arm64-v8a APK，没有则 releases/latest 通用 APK）
  FinaSU      → LyraVoid/FinaSU        + build-manager.yml    + manager
  BaKaSU      → Baka-SU/BaKaSU         + build-manager.yml    + Manager-release
  KernelSU    → tiann/KernelSU         + build-manager.yml    + manager
  KernelSU-Next → KernelSU-Next/KernelSU-Next + build-manager-ci.yml + manager

  RUN_ID=$(gh api "repos/$REPO/actions/workflows/$WF/runs?branch=$BR&status=success&event=push&per_page=1" --jq '.workflow_runs[0].id')
  ART_URL=$(gh api "repos/$REPO/actions/runs/$RUN_ID/artifacts" --jq ".artifacts[] | select(.name == \"$ART\") | .archive_download_url" | head -n1)
  curl -fL -H "Authorization: token $GITHUB_TOKEN" -o "${ART}.zip" "$ART_URL"
  unzip -j -o "${ART}.zip" "*.apk" -d ./AnyKernel3/
  ```
- 拿不到就照上游原句收工，不改道、不扫别的分支、不猜产物名、不碰 release：
  - `No successful workflow run found on branch <分支>. Skipping download.`
  - `No artifact '<产物名>' found in run <id>. Skipping download.`
- 内核层同理：`curl -LSs "https://raw.githubusercontent.com/<repo>/${KSU_MANAGER_BRANCH}/kernel/setup.sh" | bash -s "$KSU_BUILTIN_BRANCH"`（KernelSU / KernelSU-Next 的 URL 带上游那个 `refs/heads/`）；**SukiSU Nova 例外**：Gitea 镜像的 setup.sh 是整仓 clone 会断流，改为直接浅克隆 `builtin` 分支并接入 Makefile/Kconfig。`KSUVER` = 该仓库 `git rev-list --count` + 固定偏移（Nova 30996 / BaKaSU 30700 / 其余 30000）。
- 关于版本：编进内核的 `KSUVER` 和包里 apk 的名字都由各自上游算出来，不再做额外比对（上游怎么做就怎么做）；如果两边不同步，日志里能看到实际取到的包名和 `KSUVER`，自行判断。

### 内核版本串（vermagic）：不一致到底会不会挡模块

先给结论（2026-12-25 对 Linux v6.1 源码核对，见文末「release 串不一样到底会不会挡模块」）：

- **带 `__versions`（`CONFIG_MODVERSIONS=y` 编出来的）模块，release 串不参与比较。** 上游 `same_magic()` 在 `has_crcs` 时会 `strcspn` 跳过第一段，只比后面的 `SMP preempt mod_unload modversions aarch64`。
- 也就是说 `-g9e10265f1fc42c`、`-HuiMiao`、随机后缀这些**不会让 `vendor_dlkm` 的模块拒载**；历史上「串不一致 → 卡第一屏」的真实原因是 `__kcrctab` 逐符号校验失败（CRC 对不上才是模块加载失败的那一把刀）。
- release 串仍然建议对齐：`uname -r` / 「关于手机」显示一致、`KVER_PATCH` 的等长替换逻辑才生效、老内核（`MODVERSIONS=n`，此时会退化成整串 `strcmp`）也不会踩坑。

两条修法，建议**先用第一条**：

1. **构建时对齐（干净、零风险）**：表单里 `SUFFIX` 直接贴原厂整段，例如
   `android14-0-o-g9e10265f1fc42c`（就是"关于手机 → 内核版本"里 `6.1.141-` 之后的部分）。
   填以 `android` 开头的值时会走**整段模式**，不再拼 `KANDROID_VERSION`，编出来的串与原厂逐字相同。
   留空时会生成随机伪官方后缀，位数和 hash 不可能跟原厂一样——带 modversions 的模块照样能加载，但显示不一致，**能填就填**。
2. **安装时对齐（兜底）**：`KVER_PATCH=1`（默认）时，AK3 会解出原机内核的整串，与包内 `Image` 的整串比对：
   - 完全一致 → 直接刷；
   - 长度相同、只有 hash 不同 → `magiskboot hexpatch` 把整串（`Linux version` 与 vermagic 两处）等长替换成本机的；
   - 长度不同（例如带 `-HuiMiao`、随机后缀位数不对）→ 无法等长改写，**默认告警后继续刷**（2026-12-22 实测：Ace 5 用与 Stock 不同串的包能正常开机）；要严格拦截则把 `KVER_STRICT` 设成 `1`，那时会中止不写 boot。

改完后刷入界面会打印三行：`包内内核版本 / 本机内核版本 / 已改写为`，刷之前就能确认。

### 6.12（Android 16 / Kleaf）能不能编

能，但走的是 bazel 而不是 make：

| 项 | 6.12 的行为 |
|---|---|
| 清单 | `OnePlusOSS/kernel_manifest` 的 `oneplus/sm8850` 分支，含 `oneplus_15.xml` / `oneplus_15t.xml` / `oneplus_pad_3_pro.xml` / `oneplus_pad_4.xml`；同源镜像仓库有同名分支，内容一致 |
| 版本 | `android_kernel_common_oneplus_sm8850` 的 `…_16.0.0_oneplus_15` = `6.12.58`，`…_16.0_oneplus_15t` = `6.12.38`；`build.config.constants` 里 `BRANCH=android16-6.12` |
| 构建 | `FAST_BUILD=true` 的 make 路径在 6.12 上跑不通，已改成**检测到 6.12 自动回落**官方 bazel（`build_with_bazel.py -t canoe perf`） |
| 变体脚本 | `oplus/bazel/oplus_modules_variant.sh` 在 sm8850 树里不存在，已改成**有才调**，不会再因为 `No such file` 直接失败 |
| 双保险 | bazel 失败会自动用 `oplus/build/oplus_build_kernel.sh` 重试 |
| 自动跳过 | ZRAM 模块（补丁只到 6.6）、风驰（`SCHED_PATCH` 无 sm8850）、BBRv3（补丁只到 6.6） |

### 向前兼容（Android 17 / 新内核不用改代码）

所有版本判断都改成了数值比较，不再写死某个 KMI：

| 机制 | 变量 | 例子 |
|---|---|---|
| 内核版本数值 | `KERNEL_MM` = 主×100 + 次 | `5.10→510`、`6.6→606`、`6.12→612`、`6.17→617` |
| 系统大版本 | `KMI_ANDROID` | `android17-6.17 → 17` |

判断规则：`>= 612` 一律按 Kleaf/Bazel 处理（FAST 快编译跳过、SUSFS 走 `SusfsCompat` 预处理、ntsync 删除并补 `put_ipc_ns` 导出、不写 `CONFIG_TCP_CONG_BBR3`、不写 `CONFIG_BPF_STREAM_PARSER`）。

**功能是否可用改成看补丁在不在**，而不是看版本号：

- BBRv3：存在 `patches/bbrv3/0001-net-tcp-backport-BBRv3-to-<KMI>.patch` 才开 → 上游哪天补了 android17 的补丁，自动就生效。
- ZRAM：`SukiSU_patch/other/zram/zram_patch/<内核版本>/` 目录存在才开。
- SUSFS：先 `git ls-remote` 拉上游真实分支表，再按下面的顺序挑，找到就以**分支里实际的补丁文件名**（`50_add_susfs_in_<分支名>.patch`）去拷去打：

  | 顺序 | 候选 | 覆盖场景 |
  |---|---|---|
  | 1 | `gki-<androidX>-<KV>-dev`（勾了 `SUSFS_DEV` 时） | 上游 dev 分支 |
  | 2 | `gki-<androidX>-<KV>` | 完全匹配（绝大多数机型） |
  | 3 | 同 `<KV>` 的其它 android 代，同代优先、再高代到低代 | `android17-6.12` 用 `gki-android16-6.12`、`android13-6.1` 用 `gki-android14-6.1` |
  | 4 | `gki-<KV>` | 上游偶尔存在的通用分支 |
  | 5 | `kernel-<KV>` | 4.9 / 4.14 / 4.19 / 5.4 老机型（上游只有 `kernel-*`） |

  全部落空才跳过，且跳过后**不再设置 `CONFIG_KSU_SUSFS=y`**（以前会设，内核里没钩子，管理器里就显示「SUSFS 不支持」）。

低版本不受影响：`< 6.1` 仍走向下兼容（不改版本串、`Image.gz`、关 LZ4 升级），5.10/5.15 的 `fix_5.15.legacy`、`unicode_6.1-`、`vfs_statx` 适配全部保留。

### Android 17 与高低版本兼容

**现状（2026-12）**：上游已经放出 Android 17 / 6.18 的 OnePlus 16 清单：`OnePlusOSS/kernel_manifest` 的 `oneplus/sm8975` 分支有 `oneplus_16.xml`，动态清单仓库的 `oneplus/sm8975` 分支有 `oneplus_16_aosp.xml`。本仓库已把 `oneplus_16` / `oneplus_16_aosp` 加入机型表；其余 Android 17 机型继续按版本无关逻辑处理。

**2026-12-29 更新**：又收到 32 个机型的 Android 17 系统分区（boot / init_boot / dtbo），加上 `oneplus_16_aosp` 共 33 个仓库机型选项，已全部登记为 Android 17：`tools/device-platforms.tsv` 的 Android 大版本改为 17、`FILE.md` 移到 `# Android17`。这些机型的 17 系统内核仍沿用原来的 KMI（android12-5.10 ~ android17-6.18），boot 仍是 header v4 / ramdisk 0 / 内嵌 AVB0 + AVBf，现有构建与 AnyKernel3 刷入流程不用改代码；逐机型基准见 [docs/android17-support.md](docs/android17-support.md)。

**2026-12-30 更新**：补入一加 Pad 3（`oneplus_pad_3_b`，6.6.118）与 Pad 4（`oneplus_pad_4`，6.12.69）的 C17 分区后，Android 17 机型由 33 增至 35 个；`tools/device-platforms.tsv`、`tools/android17-kernel-versions.tsv`、`tools/android17-config-delta.tsv`、17 系统 boot 模板、`stock-exports` 与 `FILE.md` 已同步。两机原厂 17 config 均为 `CONFIG_UDMABUF=y`，均无 `CONFIG_IPC_NS` / `CONFIG_POSIX_MQUEUE` 族开关。

**2026-12-31 更新**：补入一加 Pad 2 天玑版（`oneplus_pad2_mt6991_b`，6.6.118-android15-8-gb1422e39c313-abogki552867473-4k）的 C17 分区，17 内核号表、配置增量（UDMABUF=y，无 IPC_NS/POSIX_MQUEUE）、17 boot 模板（vbmeta 1664B）、stock-exports（9,116 条）与 FILE.md 同步；同时把之前错挂到骁龙版 `oneplus_pad2_b` 名下的同一份数据改挂到天玑版，`oneplus_pad2_b`（sm8650，骁龙版）退回 Android 16，等它的 17 分区包（Android 17 机型数仍为 35）。

OnePlus 16 的 OnePlusOSS 清单目前还引用了尚未公开的 CLO 6.0 分支（`ks-kernel.lnx.6.0.r2-rel` 等），直接同步会在 `Initialize Repo and Sync` 失败。工作流会先探测清单里的 CLO 分支；不可用时保留 OnePlusOSS 主清单，从 AOSP kernel manifest（`common-android17-6.18-2026-06`）取出同名公共项目，生成 `.repo/local_manifests/oneplus_public.xml` 替换这些 CLO 项目，并在构建日志和摘要里标出「清单回退」（产物名带 `(AOSP-Fallback)`）。`external/qcom-dtc` 例外：它改用公开的 CLO `kernel.build.lnx.3.0.r2-rel` 分支（4.0 分支尚未公开），因为 AOSP dtc 缺少 `soc-repo/BUILD.dtc` 需要的 `version_non_gen.h` 和 `fdtoverlaymerge.c`。等 OnePlus 公开这些分支后会自动恢复使用 OnePlusOSS 清单。

另外，OnePlus 16 的 `soc-repo` 目前缺少 `arch/arm64/boot/dts/vendor` 和 `drivers/power/oplus` 两个符号链接（OnePlus 15 的 `soc-repo` 有）：前者会让 Kleaf 报 `//soc-repo/arch/arm64/boot/dts/vendor:qcom/platform_map.bzl` 无效，后者会让 `Kconfig.msm` 找不到 `drivers/power/oplus/Kconfig`。工作流在同步后检测到目标存在且链接缺失时会自动补上。

已做的版本无关化：

| 机制 | 作用 |
|---|---|
| `KERNEL_MM` 数值比较（5.10=510 / 6.12=612 / 6.17=617 / 7.0=700） | 所有「6.12 及以上」的判断都走数值，17 的 6.17 / 7.x 自动命中，不需要再改条件 |
| KMI 推导兜底 | 清单里 `build.config` 没有 `BRANCH=` 时，用 `Makefile` 的 `VERSION/PATCHLEVEL` + 清单 Android 版本拼出 `android17-6.17`，不会因为少一行 BRANCH 就空跑 |
| 功能门控按版本收缩 | BBRv3 / ZRAM 只在 5.10 / 5.15 / 6.1 / 6.6 出现；风驰只在有上游补丁的机型出现；LZ4 只到 6.12（更高版本未验证，自动跳过而不是打补丁硬失败） |
| 低版本兼容 `LEGACY_COMPAT` | 内核 < 6.1 自动开：不改内核版本串、镜像按 `Image.gz` 交包、关 LZ4 升级，避免 `vendor_dlkm` vermagic 不匹配卡开机 |
| 机型表兜底 | 59 台机型的平台 / Android 大版本都在 `tools/device-platforms.tsv`，清单解析失败也能继续；查不到才硬失败 |

给 Android 17 机型刷的时候按这个顺序来：先 `KPM=N/A` + 全部补丁关，确认能开机，再逐项加。

## 六、Root 管理器（五选一：SukiSU Nova / FinaSU / BaKaSU / KernelSU / KernelSU-Next）

`SU_MANAGER` 决定把哪个 Root 管理器的内核层编进内核，一次只能选一个。

| 管理器 | 仓库 | setup.sh 调用方式 | 版本文件 |
|---|---|---|---|
| `SukiSU Nova`（默认） | `shirkneko/SukiSU`（Gitea 镜像） | 跳过 setup.sh，兜底浅克隆 `builtin`（整仓 clone 在镜像上会断流） | `kernel/kbuild-config/version.mk` |
| `FinaSU` | `LyraVoid/FinaSU` | `setup.sh <内置分支>` | 同 Nova |
| `BaKaSU` | `Baka-SU/BaKaSU` | 内置分支是 `builtin-new` 时**不带参数**（取最新 tag），否则传分支 | 布局不同，找不到就保留上游原串并提示 |
| `KernelSU` | `tiann/KernelSU` | `setup.sh <内置分支>`（主分支 `main`） | 同 Nova |
| `KernelSU-Next` | `KernelSU-Next/KernelSU-Next` | `setup.sh <内置分支>`（默认分支是 `dev`，`master` 也有） | 同 Nova |

### 管理器版本集成（每个管理器取它自己那一版脚本）

上游的构建脚本仓库是按管理器分分支维护的：`SukiSU-Nova`（默认）/ `BakaSU` / `FinaSU` / `KernelSU` / `KernelSU-Next`。这条流水线会按你选的 `SU_MANAGER` 自动去对应分支取 `scripts/` 和 `patches/`，所以你编哪个管理器，用的就是那个管理器调好的补丁集，不会拿 SukiSU 的脚本去编 BaKaSU。

- 分支映射：`SukiSU Nova→SukiSU-Nova`、`BaKaSU→BakaSU`、`FinaSU→FinaSU`、`KernelSU→KernelSU`、`KernelSU-Next→KernelSU-Next`
- 取不到该分支（改名 / 网络）会打黄色警告并回退到本仓库里的副本，不会整条挂掉
- 每次构建日志会打印实际用的分支和最新提交（`git log -1`），产物名里的管理器版本号也是按这条分支的提交数算的

### 集成顺序（三级回落，不会因为一步失败就整包报废）

1. **分支自动识别（先做）**：用 `git ls-remote` 把仓库的真实分支列表和默认分支拉下来，然后
   - 管理器分支：填 `auto` / `-` / 留空 → 直接用仓库默认分支；填了但仓库里没有 → 打 warning 并自动回落到默认分支。
   - 内置分支：填 `auto` / `-` / 留空 → 按 `builtin-new` → `builtin` → 管理器分支 的顺序挑第一个存在的；填了但不存在 → 回落到默认分支。
   - 识别结果会写进 `KSU_MANAGER_BRANCH` / `KSU_BUILTIN_BRANCH` / `KSU_BRANCH_SOURCE` 三个环境变量，并写进 Job Summary 的表格，版本串里的 `@` 后面用的就是识别出来的内置分支。
2. **官方 `kernel/setup.sh`**：按识别出的分支拉；万一拉不到，再按 `识别分支 → 仓库默认 → main → master → dev` 依次试。所以某个管理器把分支改了名（KernelSU-Next 是 `dev`、KernelSU 是 `main`、BaKaSU 有 `dev`）都不用手动改。
3. **源码兜底**：setup.sh 全失败时，普通管理器 `git clone` 到 `KernelSU/` 再软链到 `drivers/kernelsu`；**BaKaSU 必须走 `git submodule add`**（它的 Kbuild 强制要求 submodule，直接拷贝会 abort）。
4. **版本串品牌化**：找到管理器里的 `KSU_VERSION_FULL` 就写成 `v<tag>-<你的标识>@<内置分支>[<commit>]`；找不到就只给提示，不动上游文件。

### 管理器 APK

产物里的管理器安装包也是按 `SU_MANAGER` 自动取的：先找对应仓库的 CI artifact（`Manager` / `manager` / `app-release` / `apk` 几个名字都试），再退到 release 里的 APK。都取不到就跳过，只发内核，不影响刷入和开机。

### 怎么换

| 想要 | 怎么填 |
|---|---|
| 任意管理器（推荐） | `KSU_META` 保持默认 `auto/auto/HuiMiao/`：管理器分支、内置分支都自动取各仓库**当前默认分支**，永远是拉到最新的 |
| SukiSU Nova | `SU_MANAGER=SukiSU Nova` |
| FinaSU | `SU_MANAGER=FinaSU` |
| BaKaSU | `SU_MANAGER=BaKaSU`，内置分支想要最新 tag 就填 `builtin-new` |
| KernelSU（官方） | `SU_MANAGER=KernelSU` |
| KernelSU-Next | `SU_MANAGER=KernelSU-Next`，想跟默认分支就留 `auto` |

> 管理器的内核层和安装包都按「最新」取：分支名 `auto` → 仓库默认分支的最新提交；APK 扫该仓库最近成功的 Actions 运行。想锁旧版本，把 `KSU_META` 的分支或第 4 段 hash 填死即可。
| 不想管分支 | `KSU_META=auto/auto/HuiMiao/` —— 管理器和内置分支全自动识别 |

### SELinux 上下文这块说明

结论：**刷入阶段不碰 SELinux，运行时只有一个点需要看。**

- **AK3 刷入（recovery 里）**：recovery 本身基本是 permissive，写 boot / 解包 / 重打包都不涉及 SELinux 上下文，不需要 `restorecon`。
- **模块安装**：SUSFS 模块走 `ksud module install`，模块文件的上下文由管理器自己设置——这就是为什么我们不加任何 `chcon`。之前只认 `/data/adb/ksud` 一个路径，现在会依次回落 `/data/adb/ksud` → `/data/adb/ksu/bin/ksud` → `/data/adb/sukisu/ksud`，KernelSU / KernelSU-Next / SukiSU / FinaSU / BaKaSU 都能认到。
- **构建期自检**：改完刷入文案后会对 `anykernel.sh` 跑一次 `bash -n`，引号类/上下文类的改写错误会在构建阶段就报出来（`exit 30`），不会等到刷机才发现。

## 七、风驰内核（Ace 5 走原厂模块；其它机型默认内核内置）

> **2026-12-25 变更：Ace 5（`oneplus_ace5_b` / `oneplus_ace5`）不再打风驰补丁，风驰交回原厂 `oplus_bsp_sched_ext.ko`。**
> 原因：内置风驰在 Ace 5 上一进游戏就关机重启（热路径裸指针 / cpumask 越界，见下面「进游戏就关机重启」一节）。
> 想改回内置风驰不用改代码：把仓库变量 `HMBIRD_MODE` 设成 `patch` 即可（设回 `auto`/`stock` 就恢复原厂模块）。
> 现在 Ace 5 在前置检查里直接判 `STOCK_SCHED=1` → `SUP_HMBIRD=0`、`SCHED_MODE=stock`，
> 勾不勾 `SCHED_HMBIRD` 都会被跳过，`patches/fengchi/oneplus_ace5_b.patch` 也不再被读取（连"补丁在不在"都不校验，不会再 `exit 13`）。
> 原厂模块靠四样东西同时成立才挂得上：`VENDOR_EXT_ABI=1`（补符号壳）、`Patch Vendor Module CRC Slots`
> （按模块自己的 `__versions` **全量对齐 127 条** `__kcrctab`）、构建期强制 `MODVERSIONS/MODULE_UNLOAD`、
> AK3 安装时整串对齐 `uname -r`。兼容层是按取证门控的（`HMBIRD_APPLIED != 1` 就补壳），不再是只看 `HMBIRD_ENABLE`。

风驰（HMBIRD）在 Ace 5 出厂固件里其实是**模块** `oplus_bsp_sched_ext.ko`（调试信息里留着 `../vendor/oplus/kernel/cpu/sched_ext/hmbird/hmbird_misc.c`），
把它当模块用的难点全在「四道门」，任何一门不过都是**静默拒载**（手机照常开机，只是对应功能没有）：

| 门 | 要求 | 谁负责 |
|---|---|---|
| vermagic | 带 `__versions` 的模块**不比 release 串**（上游 `same_magic()` 会先跳过第一段），只比 flags | 只要内核 `CONFIG_MODVERSIONS=y`（构建期已强制）；串是否等长只影响 `uname -r` 显示，不挡加载。厂商若把 `has_crcs` 分支去掉，`tools/relax-vermagic.py` 会自动放宽成只比 X.Y.Z |
| 内核配置 | `MODULES=y`、`MODULE_UNLOAD=y`、`MODVERSIONS=y`；不能 `TRIM_UNUSED_KSYMS=y`、不能 `MODULE_SIG_FORCE=y`；`CFI_CLANG` 必须与模块一致（模块带 `__kcfi_typeid_*`，是 KCFI 编的） | 构建期 `scripts/config` 强制前三项、关后两项；CFI 只在预检里报结果 |
| 导入符号 | 4257 条导入符号里，内核得自己导出绝大部分 | 内核源码本身；`VENDOR_EXT_ABI` 符号壳只在源码真缺时补 |
| `__kcrctab` | 每条槽位等于模块 `__versions` 里的值 | `tools/patch_crc_all.py` 全量对齐 |

`vendor-modules/` 里现在有 `oplus_bsp_sched_ext.ko`（87840 B，vermagic `6.1.157-android14-11-o-gc2caebd65330`）、
`oplus_bsp_game_opt_oki.ko`，以及从整份 vendor_dlkm（442 个 .ko）算出来的 `vendor_dlkm.versions.txt`：
**27106 条导入去重成 4257 个符号，同一符号在所有模块里 CRC 完全一致（冲突 0）**。
只对齐风驰那 127 条没用 —— `CONFIG_MODVERSIONS` 是逐符号校验的，其它模块照样全挂（这才是历史上「5 秒黑屏」的真相）。
所以现在是按整份分区对齐：4257 条全写，再逐条核。

`sched_ext` 的 `.modinfo` 里 `depends=` 写着 `sched-walt,game_opt_oki,sched_assist,minidump`，
但 `modules.dep` 只写出真实依赖两个（`game_opt_oki` + `qcom_lpm`）：`sched-walt` / `sched_assist` / `minidump`
在 vendor_dlkm 里根本不存在，它们导出的 `walt_rq`、`register_hmbird_sched_ops`、`msm_minidump_add_region`
这些符号是**内核内置**的。也就是说：不用再找这几个 `.ko`，要保证的是我们的内核照样导出它们。

### 2026-12-26：整包移植下线，改走「接口补丁」

ci41 那份整包移植补丁（`oneplus_ace5_b.patch`，271742 B，把约 4300 行 `kernel/sched/hmbird/` 编进内核）已按计划移除。
它的硬伤正是下面这段早先记下的：**只导出 `__scx_ops_enabled` 和 `hmbird_dir`，缺 `register_hmbird_sched_ops`、`get_hmbird_cpu_exclusive`** ——
而原厂 `oplus_bsp_sched_ext.ko` 的 `__versions` 要的就是这两个。所以那份补丁能让自己跑风驰，但**留不下原厂模块**；
两条路只能二选一，而原厂模块是给 6.1 精确编的，比移植来的 6.6 代码更匹配 Ace 5。

现在换成接口补丁 `patches/fengchi/ace5-hmbird-interface.patch`：

| 项 | 整包移植（已下线） | 接口补丁（现行） |
|---|---|---|
| 体量 | 271742 B / 44 文件 | 12141 B / 7 文件 |
| 内核里跑什么 | 自己那份 hmbird 实现 | 什么都不跑，只提供符号 |
| 风驰策略在哪 | 内核 | 原厂 `oplus_bsp_sched_ext.ko` |
| 原厂模块 | 必须删（缺符号挂不上） | **保留**，正常加载 |
| 真正的接口函数 | 缺 `register_hmbird_sched_ops` / `get_hmbird_cpu_exclusive` | 10 个符号全给 |

导出的 10 个符号正好是原厂 ko 未定义表里内核缺的那一批：`register_hmbird_sched_ops`、`register_walt_ops`、
`scx_get_md_info`、`task_is_scx`、`get_hmbird_cpu_exclusive`、`hmbird_dir`、`iso_masks`、`non_ext_task`、
`ext_module_loaded`、`__scx_ops_enabled`。另有 3 个 hmbird tracepoint（`android_vh_hmbird_init_task` /
`_update_load` / `_update_load_enable`），原厂 ko 里注册的 handler 反汇编出来全是单条 `ret`，声明成最简形态即可。

**打在 `kernel_platform/common`，不是 msm-kernel**：`pineapple.bzl` 的 `define_msm_la(variant="gki")` 走 `define_abi_targets=True`，
`_define_image_build` 里 `build_boot = False if define_abi_targets else True` —— **boot.img 的内核直接取 `//common:kernel_aarch64`**，
msm-kernel 只编 vendor 模块（含 `sched-walt.ko`）。也只有 common 的 `gki_defconfig` 带 `CONFIG_SCHED_CLASS_EXT=y` / `CONFIG_SLIM_SCHED=y`。
打错树的话符号编不进 boot.img，原厂模块照样 `Unknown symbol`。

一键切：

| 仓库变量 | Ace 5 行为 | 产物 |
|---|---|---|
| `HMBIRD_MODE=auto`（默认） | 打接口补丁，风驰由原厂模块跑 | `SCHED_MODE=stock`，原厂 `.ko` 保留 |
| `HMBIRD_MODE=stock` | 与 auto 同（明确表达"不要整包补丁"） | 同 auto |
| `HMBIRD_IFACE=0` | 不打接口补丁，回落符号壳 | 兼容层兜底，符号是壳不是实现 |
| `HMBIRD_MODE=patch` | **已下线**，直接 exit 13 并说明原因 | —— |

接口补丁先 `patch -p1 -F0 --dry-run` 试、通过才实打；任何一步不成立只 warning 并回落符号壳，不会让构建失败。
打成功后设 `HMBIRD_IFACE_APPLIED=1`，`Vendor Ext ABI Compat` 随即跳过——符号已是真实现，再补一份壳会重复定义。

**注意没用 `HMBIRD_APPLIED`**：那个变量会触发 AK3 删掉原厂 `oplus_bsp_sched_ext.ko`，而这条路线恰恰要保留它。

风险要说清楚：这条路历史上就是「进游戏关机重启」（热路径 `scx_enable` / `yield_opt_params` / `partial` / `isolate`
只在游戏时被用户态打开）。`HMBIRD_GUARD=1` 的 10 条加固只是防裸指针/越界，**不是根因修复**。
真想走通，得在 `patch` 模式下打一次、进游戏崩一次，然后把 `dmesg | grep -iE "hmbird|scx|Oops|BUG"` 和
`/sys/fs/pstore/console-ramoops*` 拿出来定位；没有这两份数据，只能靠猜。

### 低系统版本能不能用高系统版本的模块（反之亦然）

实测（`tools/ko-diff.py` 逐段比两份 `oplus_bsp_sched_ext.ko`，各 87840 字节）：

```
✅ .text 逐字节相同 → 代码、字段访问偏移、内联展开全都一致
⚠ __versions 里 1 条 CRC 不同：walt_rq  a9fadbdf → f245cbc1
⚠ depends 变了：...,oplus_bsp_game_opt,... → ...,oplus_bsp_game_opt_oki,...
· vermagic 变了：6.1.141-...-g28503fa74f29 → 6.1.157-...-gc2caebd65330
其余差异全在元数据：.modinfo / .symtab / .strtab / .note.gnu.build-id / __bug_table
```

1902 个不同字节，**没有一个落在 `.text`**。所以跨系统版本这件事，实际障碍只有两条，而且都能解：

| 障碍 | 后果 | 解法 |
|---|---|---|
| `walt_rq` 一条 CRC 不同 | `insmod` 报 `walt_rq: disagrees about version of symbol` 拒载 | `tools/patch_crc_all.py` 全量对齐 `__kcrctab`（构建期自动做） |
| `depends` 里模块名 `game_opt` → `game_opt_oki` | 只影响 `modprobe` 依赖解析；`insmod` 不查 `depends` | 同一分区里存在新名字的 `.ko` 就行（新系统分区本来就有）；在旧系统上换新模块则需手工按序 `insmod` |

关键点：**`.text` 一致就意味着模块编译时用的字段偏移一分没变**，所以「跨版本会让模块按新布局读旧结构、热路径崩」这个担心在本例里不成立（这条我先前说重了，实测推翻）。CRC 变化只说明头文件里的声明文本变了（例如尾部追加字段、`__UNIQUE_ID`/tracepoint 变动），模块真正访问的那几个偏移没动。

但这是**逐案结论，不是通用规律**——所以给了 `tools/ko-diff.py`：任何两份 `.ko` 丢进去，10 秒出「`.text` 是否一致 / 哪些 CRC 不同 / depends 是否变」和一行判定。`.text` 不同就必须整版本配套，别赌。

### 能不能逆向上游内核源码来对齐 ABI（而不是改 Image 的 __kcrctab）

结论先说：**能对齐，但不能"反编译出 C 代码"，只能"用 CRC 当指纹去校源码/配置"**。

CRC 的来源是 genksyms：它把符号的**规范化类型声明文本**做 crc32，同一段声明 → 同一个 CRC，
确定性、可复算。所以对齐的本质是「让 genksyms 看到的声明文本和厂商编的时候一模一样」，
而不是从 32 位 CRC 反推出结构体字段（那是 2^32 对 1 的有损映射，反解不存在）。

三层可做，成本从低到高：

| 层 | 做什么 | 能解决多少 | 成本 |
|---|---|---|---|
| 1. 清单核对 | `tools/abi-diff.py` 把原厂 4257 条 CRC 和本内核 `Module.symvers` 逐条比，给出对齐率 + 差异分类 | 定位 100%，一个不落 | 秒级，已接进构建 |
| 2. 配置对齐 | 差异符号里绝大多数是 `#ifdef CONFIG_*` 包着的字段（`struct module`、tracepoint、`struct walt_rq`）；照着提示逐项比 defconfig、开关复算 | 通常能清掉大半 | 小时级 |
| 3. 源码对齐 | 差异指向 OTA 新增字段时，只能找**对应版本**的厂商源码；`OnePlusOSS/android_kernel_common_oneplus_sm8650` 目前只到 `oneplus/sm8650_b_16.0.0_ace_5`（Makefile SUBLEVEL=141），真机 16.0.7.x 的 6.1.157 源码未发布 | 剩下的硬骨头 | 可能无解 |

关键前提：**旧系统版本和新系统版本的模块 ABI 不是一回事**。`walt_rq` 在旧系统（6.1.141）那份模块里是
`f245cbc1`，在新系统（6.1.157）那份里是 `a9fadbdf` —— 同一个符号两种 CRC，因为两个系统版本各自编内核、
各自的 `struct` 定义。所以：

| 目标系统 | 厂商源码 | 源码对齐可行性 | 建议 |
|---|---|---|---|
| 旧系统 6.1.141 | OSS 有（`oneplus/sm8650_b_16.0.0_ace_5`，SUBLEVEL=141） | **高**：同源同配置时 CRC 天然一致 | 优先源码对齐，`abi-diff.py` 核对到 100% 后一个字节都不用改 |
| 新系统 6.1.157 | OSS **没发布**（16 个分支里没有 6.1.157） | 只到配置层，struct 差异修不掉 | `patch_crc_all.py` 按 6.1.157 清单写 `__kcrctab` |

也就是说「拿 6.1.141 的源码去对齐 6.1.157 的模块」这条路本身是错的——差异不是配置没对上，
而是**跨系统版本**。工具现在会自动处理这件事：按本内核的 `kernel.release` / Makefile 版本挑
`profiles/<kver>` 那一档，挑不到同版本才回落最大档，并打 `::warning title=模块分档::` 明确告诉你
「这是跨系统版本的 CRC 表，写进本版本内核会让本版本的模块加载失败」。

因此本仓库的取舍是：**源码侧只做客 1 + 客 2（可视、可收敛），最终一致性交给 `tools/patch_crc_all.py`
把模块要的 CRC 直接写到 Image 的 `__kcrctab` 槽位**——两者数学等价（模块只认槽里的 4 字节），
但改产物不动源码，不会引入编译期风险，也不会因为一次 OTA 又要重啃一遍结构体。

### release 串不一样到底会不会挡模块（2026-12-25 核对源码后的结论）

会被挡的说法不准确。Linux v6.1 `kernel/module/version.c`：

```c
int same_magic(const char *amagic, const char *bmagic, bool has_crcs)
{
        if (has_crcs) {                      /* 模块有 __versions 段 */
                amagic += strcspn(amagic, " ");   /* 跳过第一段 = release 串 */
                bmagic += strcspn(bmagic, " ");
        }
        return strcmp(amagic, bmagic) == 0;
}
```

原厂 vendor_dlkm 的 `.ko` 全部带 `__versions`，所以 `6.1.157-android14-11-o-gc2caebd65330` 与
`6.1.157-android14-11-HuiMiao` 只比后面那段 `SMP preempt mod_unload modversions aarch64`，**能过**。
真正让模块挂不上的是 `__kcrctab` 的 CRC（历史「5 秒黑屏」也是这个，不是串）。

只有两条路会被串挡住，都有兜底：

| 情况 | 后果 | 兜底 |
|---|---|---|
| 内核没开 `CONFIG_MODVERSIONS` | `has_crcs=0` → `strcmp` 全串比 | 构建期强制 `MODVERSIONS=y`（且没有 CRC 表本来也不该混用厂商模块） |
| 厂商删掉了 `has_crcs` 分支 | 退化成逐字比全串 | `Module Vermagic Policy` 步骤核对源码语义，发现就自动放宽成只比 `X.Y.Z`（`tools/relax-vermagic.py`，幂等） |

AK3 的 `kver-align` 仍然保留：它改的是 `uname -r` 的显示值（有些用户态 / 检测脚本会读），
但它**只有等长才能改**，所以别再把它当成"模块能不能加载"的开关。

所以默认走**内核内置**：勾上 `SCHED_HMBIRD`、`HMBIRD_ENABLE=1`（默认），把 `patches/fengchi/oneplus_ace5_b.patch` 打进内核。

| 开关 | 默认 | 作用 |
|---|---|---|
| `HMBIRD_ENABLE` | `1` | `1` = 打风驰移植补丁，内核自带风驰；`0` = 完全不打补丁（改由原厂模块提供，需要下面的兼容层） |
| `VENDOR_ABI_BYPASS` | `0` | 全局放行 `kernel/module/version.c` 的 `check_version()`。**默认关**：ci38 实测开启后 5 秒黑屏（因为连 ABI 真不匹配的厂商模块也放行了） |
| `VENDOR_EXT_ABI` | `1` | 给原厂模块补符号壳（`hmbird_dir`、`ext_module_loaded`、`scx_sched_rq_stats`、`__scx_ops_enabled`、`non_ext_task`、`task_is_scx`、`scx_get_md_info` + 12 条厂商钩子）。门控是「内核里真没内置风驰」（`HMBIRD_APPLIED != 1`），源码里已有 `kernel/sched/hmbird*` 时自动跳过避免重复定义 |
| `MSM_SCHED_PROP` | `0` | **默认已关**。`1` = 打补丁时保留 `msm_drv.c` 里给 DRM 事件线程打的 `SCHED_PROP_DEADLINE_LEVEL3`。这一行历史上导致过 5 秒黑屏，游戏高刷场景也会把显示提交线程压进风驰 deadline 队列 |
| `HMBIRD_GUARD` | `1` | 打完补丁后跑 `tools/hmbird-guard.py` 加固热路径：`get_hmbird_ts()` 裸指针 NULL 解引用、`find_idx_from_task()` 的 `cpumask_any()` 越界、cgroup 挂载钩子缺 `kn` 校验、`cpu.hmbird.deadline` 越界读。改不上就停在构建里，绝不产出半加固内核 |
| `HMBIRD_GAME_SAFE` | `1` | 关掉只在游戏里才会被打开的三条附加机制：心跳超时异步退调度、`watchdog_enable` 一开等于全任务判卡死、帧率感知 yield |
| `HMBIRD_CGROUP_DL` | `1` | 设 `0` 会连 `cpu.hmbird.deadline` 这个用户态可写通道一起摘掉（游戏框架写的就是这里），只保留风驰的调度本体 |
| `VENDOR_EXT_MODULE` | `remove` | 刷入后删掉原厂 `oplus_bsp_sched_ext.ko`，避免和内置风驰抢活。守卫条件：`Detect In-Kernel HMBIRD` 实检源码里有 hmbird 且 `CONFIG_HMBIRD_SCHED=y`（机型不支持、`HMBIRD_ENABLE=0`、配置没启用时一律不删，否则会把唯一的调度来源删掉） |

三条关键修复（都是实测踩出来的）：

1. **按模块清单全量改 CRC 槽（`Patch Vendor Module CRC Slots`）**：不再全局放行 `check_version()`（ci38 实测那样会 5 秒黑屏），
   也不只写死改 4 个槽。现在直接读原厂 `.ko` 自己的 `__versions`，把 Image 里对应 `__kcrctab` 槽位**全量**改写成它期望的值
   （Ace 5 那份是 127 条；历史上写死的 4 条 `__scx_ops_enabled=0x85F027AB` / `non_ext_task=0xFD0701E9` / `iso_masks=0xCB6A4C44` / `ext_module_loaded=0x2D91F265` 经核对就在这 127 条里，来源同一份模块）。
   `tools/patch_crc_all.py` 是 stdlib-only、幂等，槽位当前值既不是期望值也不是本次 symvers 值时会**拒绝改写**（不盲改）；
   找不到 `.ko` 才回落到老的 `tools/patch_crc_targeted.py` 4 槽版。这一步 `continue-on-error`，改不了只告警，不影响开机。
   改完紧接着 `Vendor Module ABI Preflight` 把四道门实测结果摊在日志里（搜 `[门 1]`~`[门 4]`），缺哪条一眼能看到。
2. **KPM 改 kptools 直打**：旧写法跑 `patch_linux`，它内嵌的 `kpimg` 是空的（version 0 / 0x10 字节），会把内核入口分支指到文件外 → **卡第一屏**。现在改成
   `kptools-linux -p -s 123 -i ./Image -k ./kpimg -o ./oImage`，并给 Image 查找补了 `common/out/`、`out/` 候选路径。
3. **兼容层不再和内置风驰叠加**：`VENDOR_EXT_ABI` 步骤加了 `HMBIRD_ENABLE != '1'` 条件，否则补丁里的同名定义会和符号壳重复定义、编译直接挂。

### 进游戏就关机重启（Ace 5）怎么修

症状：开机正常、待机正常，**一进游戏就关机重启**。原因是风驰在待机时基本不活跃
（`scx_enable`、`yield_opt`、`partial`/`isolate` 默认都是 0，全靠用户态在游戏启动时写 `/proc/hmbird_sched/*` 打开），
所以崩的都是「只有游戏里才走」的路径。已定位并修掉的四处：

| 位置 | 问题 | 后果 |
|---|---|---|
| `get_top_task_prop()` / `task_is_top_task()` / `reset_top_task_prop()` / `is_critical_system_task()` | `get_hmbird_ts(p)` 取的是 `p->android_oem_data1[1]` 裸指针，初始化前/释放后是 `NULL`，四处都在 rq 锁内直接解引用 | page fault → oops → 重启 |
| `find_idx_from_task()` 绑核分支 | `cpumask_any(p->cpus_ptr)` 掩码为空时返回 `nr_cpu_ids`，函数直接 `return`，绕过末尾 `idx` 兜底 | 调用方拿它索引 `per_cpu(pcp_ldsq, cpu)`，越界写 per-cpu 区 |
| `hmbird_change_rt_sched_prop()`（`cpu_cgroup_attach` 里） | 游戏切 cgroup 时给 RT 线程改调度属性，只判了 `css`，没判 `css->cgroup->kn` | `strcmp(NULL, ...)` 崩在挂载路径上 |
| `cgroup_read_hmbird_deadline()` | 用 `u8` 存索引（`i < 0` 恒不成立），且不校验 `kn->id` 就当 `cgroup_ids_table` 下标 | 游戏框架读 `cpu.hmbird.deadline` 时越界读 |

加固由 `tools/hmbird-guard.py` 在打补丁之后就地改源码完成（幂等，改过的函数带 `/* HMBIRD_GUARD:xxx */` 标记），
`HMBIRD_GUARD=1` 默认开；`HMBIRD_APPLIED=0`（这台机型没打补丁）时自动跳过。

还重启时的三步定位（不用重刷）：

1. 进游戏前 `adb shell su -c 'cat /proc/hmbird_sched/scx_enable'`，进游戏后再看一次，从 0 变 1 说明风驰确实被拉起。
2. `adb shell su -c 'echo 0 > /proc/hmbird_sched/scx_enable'` 之后进游戏：不再重启 = 风驰调度本体的问题；照旧重启 = 问题在游戏侧与内核其它改动（GPU/显示/厂商模块）。
3. 崩溃后取 log：`adb pull /sys/fs/pstore/console-ramoops-0`（没有 adb 就 root 后 `cp /sys/fs/pstore/console-ramoops* /sdcard/`），
   里面 `Unable to handle kernel` / `BUG:` / `hmbird` 附近那几十行就是根因。没有这份日志，任何「修好了」都只是猜。

### 可选：内核内置风驰（移植补丁）

| 你选的机型 | 风驰来源 | 产物标记 |
|---|---|---|
| `oneplus_ace5_b`（骁龙 8 Gen 3 / sm8650） | 仓库内 `patches/fengchi/oneplus_ace5_b.patch`（按 6.1.141 手工移植，基线 `fengchi_oneplus_13_global`）；没有该文件时用上游 `ace5_pro_b` 做 fuzz 移植 | `_FENGCHI_PORT` |
| `oneplus_ace5_pro_b` 等上游有补丁的机型 | 上游 `SCHED_PATCH` 对应分支原版补丁 | `_FENGCHI` |
| 其他机型 | 上游没有补丁，**不显示风驰、也不执行** | — |

移植补丁必须「零 reject」：`patch -p1 -F 3` 打完后若有 `.rej` 直接 `exit 14`，不会产出半残内核。
当前 `oneplus_ace5_b.patch` 在干净 6.1.141 源码上是 `-F 0`、0 reject（详见 `tools/fengchi-port-report.md`）。

刷完在设备上验证风驰是否真的生效（`uag`/`schedulit` 那些是 cpufreq 调速器，跟风驰无关，别拿它判断）：

```bash
cat /sys/kernel/debug/sched_ext/root/ops 2>/dev/null   # 有 hmbird 一类字样说明 scx/hmbird 在跑
dmesg | grep -iE "hmbird|sched_ext|duplicate symbol" | tail -20
cat /proc/kallsyms | grep -c hmbird                    # 内核里有没有 hmbird 符号
```

### 怎么用

| 场景 | 参数 |
|---|---|
| Ace 5（默认：原厂模块） | 什么都不用改：`STOCK_SCHED=1` 自动生效，`HMBIRD_ENABLE=1` 也没用（补丁步骤被 `SUP_HMBIRD=0` 挡掉）。产物是原厂 `oplus_bsp_sched_ext.ko` + 内核符号壳 + 127 条全量 CRC |
| Ace 5 Pro 等上游有补丁的机型（内核内置，ci41 实测可开机有 scx） | 勾 `SCHED_HMBIRD`：`HMBIRD_ENABLE=1`、`VENDOR_ABI_BYPASS=0`、`ABI_ALIGN=1`、`VENDOR_EXT_MODULE=remove`（默认值，会自动删原厂模块） |
| 改走原厂模块（不打补丁） | `HMBIRD_ENABLE=0`（此时 `VENDOR_EXT_ABI=1` 自动补符号壳）；全局放行别开，靠全量 CRC 就够 |
| 完全不想要风驰 | `SCHED_HMBIRD` 不勾（内核不带风驰，原厂模块保留、风驰照旧由它提供）；要连它也没了只能刷完手动删 `/vendor_dlkm/lib/modules/oplus_bsp_sched_ext.ko` |

行为说明：

- 机型不支持风驰时，即使勾了也不会执行，功能清单里也不会出现这一项。
- Ace 5 的移植查找顺序：
  1. **优先用仓库里的 `patches/fengchi/oneplus_ace5_b.patch`** —— 针对 Ace 5 源码手工调好的补丁，放进去就会被直接用。
  2. 没有的话，拉 `sm8750` 分支的 `fengchi_oneplus_ace5_pro_b.patch`，用 `patch -p1 -F 3 --forward` 做 fuzz 移植。
  3. 移植后**留有任何 `.rej` 就立即停止**，并列出 `.rej` 文件路径，绝不产出半残内核。

看到「移植未收敛」时的处理：

- 下载那次运行的日志，找到列出的 `.rej`。
- 按 `.rej` 里的上下文，对着 Ace 5 的源码把冲突段落手工改好，导出成 `patches/fengchi/oneplus_ace5_b.patch` 提交进仓库。
- 下次构建就会直接用它，不再 fuzz。

## 八、向下兼容低版本内核（5.10 / 5.15）

低版本内核刷入后不开机，绝大多数不是编译器问题，而是这几类改动把老内核弄坏了。工作流现在会自动识别并规避，不需要新参数（表单已用到 23 个，接近硬上限）。

### 自动兼容（`LEGACY_COMPAT`，内核主版本 < 6.1 时自动开启）

| 动作 | 原因 |
|---|---|
| **不改内核版本串**：不再注入随机伪官方后缀（`setlocalversion` 保持原样） | 5.10/5.15 设备的 `vendor_dlkm`（及 `vendor` 里）厂商模块带固定 vermagic，版本串一变模块全部拒绝加载，表现为卡开机第一屏或开机定在 logo。这是旧内核不开机最常见的一条 |
| **关闭 `LZ4_UPDATE`** | 上游最新 LZ4 用了较新内核 API，5.x 打进去编得过也未必跑得起来 |
| **内核以 `Image.gz` 交给 AnyKernel3** | 旧机型 boot 分区偏小，未压缩 Image 体积大，压缩后与原厂 boot 结构一致；压缩后仍 >32MB 会打 warning |
| 日志打印内核主版本与兼容状态 | 一眼确认这版走的是哪条路径 |

你自己填了 `SUFFIX` 时不会被覆盖，但会在运行记录里收到 warning：旧内核上改版本串有卡开机风险，刷不进就把它留空或填 `-1`。

6.1 / 6.6 及以上内核不受影响，仍按原逻辑注入后缀。

### 刷入不开机时的排查顺序

按这个顺序跑，通常两三轮就能定位是哪项在旧内核上不兼容：

1. **最简内核**：`FILE` 选机型，`KPM=N/A`、`SUSFS_CI=N/A`、`LSM_BBG/NETFILTER/CCM/NOMOUNT/UNICODE_BYPASS/SCHED_HMBIRD/DROID_SPACES/RE_KERNEL` 全关、`ZRAM` 写 `0/lz4kd/8589934592`、`SUFFIX` 留空。能开机 → 说明兼容层生效，问题出在功能项。
2. 加 `KPM=KPM` 再跑一次；能开机再加 `SUSFS_CI=CI`；再依次开 `LSM_BBG` / `NETFILTER` / `CCM`。
3. 哪一步开始不开机，就是那一项在你这版内核上不兼容，单独报出来即可，不用整体回退。
4. 抓日志定位：卡开机时 `adb shell cat /proc/last_kmsg`（老内核）或 `adb shell cat /sys/fs/pstore/console-ramoops`；能进 fastboot 就直接回刷原厂 `boot` 恢复。

### 说清楚的部分

兼容层是把已知会踩的坑绕开、把体积压下来、把版本串还原，**降低**旧内核不开机的概率，不代表任何机型一定开机。真机上仍有编译工具链、源码分支、厂商模块签名等因素，出问题按上面的顺序二分排查最快。

---

## 九、按机型的功能支持（只显示支持的）

GitHub 的 `Run workflow` 表单是静态的，没法按机型动态隐藏输入框。所以「只显示支持的功能」发生在构建时：

- 不支持的功能**不会执行**，也不会出现在构建日志和 Job Summary 里；
- 运行页底部的摘要只列出**这台机器支持的功能**，末尾一句说明隐藏了几项，不点名；
- 你在表单里误开了某个不支持的功能，也不会把内核搞坏，只会被静默跳过。

### 5.10 机型

BBRv3 拥塞控制（`CCM`）、ZRAM 附加模块（`ZRAM`）、Unicode 绕过（`UNICODE_BYPASS`）、DroidSpaces（`DROID_SPACES`）、Re-Kernel（`RE_KERNEL`）、基带保护（`LSM_BBG`）、NoMount（`NOMOUNT`）、KPM / KPN（`KPM`）

### 5.15 机型

同 5.10：BBRv3、ZRAM、Unicode 绕过、DroidSpaces、Re-Kernel、基带保护、NoMount、KPM / KPN

### 6.1 机型

上面 5.15 的全部，**外加 LZ4 升级（`LZ4_UPDATE`）**

### 6.6 机型

6.1 的全部，**外加风驰驱动（`SCHED_HMBIRD`，勾上即可；Ace 5 自动走移植）**

### 6.12 机型

Unicode 绕过、DroidSpaces、Re-Kernel、LZ4 升级、基带保护、NoMount、KPM / KPN、风驰驱动（限骁龙 8 Elite / 天玑 9400 平台）

### 风驰驱动的平台范围

风驰驱动按**机型**判定（上游是按机型给补丁文件的，不是按平台）：`sm8750` 的 Ace 5 Pro / 13 / 13T / 13S / Pad 2 Pro / Pad 3 / Ace 6、`mt6991` 的 Ace 5 至尊版 / Pad2 天玑版、`sm8735` 的 Turbo 6 / Nord 6 有原版补丁；**Ace 5（`sm8650`）自动走移植**。其余机型不显示风驰、也不会执行。

### 说明

上游没提供补丁的版本 / 平台组合，不会出现在上面的清单里，也不会执行；需要时得自己移植内核补丁，改开关没用。

---

---

## 十、本地自检（不编译内核也能验）

仓库自带一套离线验证脚本，改完工作流先跑它，能在不花几小时编译的前提下把流程逻辑查一遍：

```
bash tools/verify.sh
```

它会检查：工作流结构（输入数量 / 默认值 / 选项）、`build.yml` 里每段脚本的 shell 语法、59 个机型 × 5 种内核版本的兼容守卫决策、13 个功能开关是否真的接到步骤上、Ace 5 Pro / Ace 5 两种风驰模式的机型互斥、cleanup 的名字匹配。结果写到 `tools/verify-report.md`，附带 59 机型 × 风驰的支持矩阵。

注意：这只验证「流程和脚本」，不等于内核能编出来、更不等于能开机。真机结果只能靠实际跑一次构建 + 刷入确认。

## 十一、多选机型 + 编译加速

### 机型矩阵（勾选 issue 投递 / 表单单台）

工作流拆成两个 job：

| job | 作用 |
|---|---|
| `plan`（Plan device matrix） | 读取 `DEVICES`（issue 勾选自动填入）或 `FILE` 单台；校验机型名（对照 `devices.json` 的 59 台，支持简写、`@分组`、去重）→ 输出矩阵与缓存策略；多选（≥2 台）自动停用缓存 |
| `build`（build） | `strategy.matrix` 每台一个独立 runner，`max-parallel: 8`，互不影响；一台失败不拖累其他（`fail-fast: false`） |

- 不再有「一键编译全部机型」开关：要全量就在 issue 模板里把 5 组机型全勾上；`@all` / `@ace5` 这类分组简写仍被 `plan` 支持（走 payload 时可用），只是表单里已无处可填。
- 缓存策略：**多选（≥2 台）一律停用缓存**（`ccache` 不读也不写），避免多机型共用一个缓存互相污染；单台才按表单「停用此次缓存」的勾选走。

> **为什么表单里没有勾选框**：GitHub 的 `workflow_dispatch` 只提供 `string` / `number` / `boolean` / `choice` / `environment` 五种输入，没有多选（checkbox）控件，把 59 台拆成 59 个开关也不现实。所以「点着勾」走 Issue 模板（真多选），表单里只留 `FILE` 单台下拉——手打机型名的那个输入框已经删掉了。
- 机型名写错会**在 plan 阶段直接失败**，并打印全部可选机型，不会等到 runner 起来才报错。
- 每台 job 名字只显示自己那台机型，产物名各带机型，不会互相覆盖。
- 不支持的功能在 `Feature Compatibility Guard` 阶段就被判定跳过：Summary 里列出「⏭️ 已跳过」和具体原因，构建过程**不执行、不报错、不中断**。

### 勾选式多选（不用手打机型名）

GitHub 的 `workflow_dispatch` 本身**不支持多选控件**（`type: choice` 只能单选），所以「勾选多台」做成了 issue 表单 + 触发工作流：

| 文件 | 作用 |
|---|---|
| `.github/ISSUE_TEMPLATE/build.yml` | issue 模板「一键编译（多选机型）」：59 台按系列分成 5 组复选框（每项形如 `Ace 5（oneplus_ace5_b）· Android 17 · 6.1.157`，带 Android 大版本 / 内核版本）+ 4 组编译选项复选框（全部是勾选，**没有任何需要手打的输入框**） |
| `.github/workflows/build-from-issue.yml` | 认标题前缀 `[build]` 的 issue → 解析正文里勾上的 `- [x]` → `gh workflow run build.yml`（`workflow_dispatch`，机型进 `DEVICES`，选项逐项 `-f` 传参）→ 抓到这次运行后回评论和链接 |
| `scripts/issues-devices.py` | 抠 `- [x]` 行里的 `oneplus_*`，对照 `devices.json` 校验、去重、保持表单顺序；一个都没勾就输出空 |
| `scripts/issues-options.py` | 抠选项行末尾的 `（KEY）` / `（KEY=值）`，转成 `build.yml` 的输入键值（没勾＝`false` / `N/A`，管理器默认 `SukiSU Nova`） |

用法：**Issues → New issue → 一键编译（多选机型） → 勾机型 → 勾功能 → Submit new issue**，几秒后 issue 里就有「✅ 已触发 … 共 N 台」、本次选项清单和运行链接。手机上同样能点。

**编译选项全在勾选里**（不勾＝不加，不用记参数名）：

| 分组 | 选项 |
|---|---|
| Root 管理器（五选一） | `SukiSU Nova` / `FinaSU` / `BaKaSU` / `KernelSU` / `KernelSU-Next` |
| 内核修补方式（三选一） | `KPM` / `KPN` / 不打 |
| SUSFS 来源（三选一） | `CI` / `Release` / 不用 |
| 附加功能（可多选） | 风驰 `SCHED_HMBIRD`、ZRAM `lz4kd 8G`、LZ4 升级、BBG、NETFILTER、BBRv3、NoMount、Unicode 修复、DroidSpaces、Re-Kernel、SUSFS-DEV、极速编译 |
| 缓存 | 「启用缓存」勾了才复用 ccache；**多选（≥2 台）无论如何都停用缓存**，单台默认也不启用（避免读到旧对象编出脏包） |

选项写进 label 的括号里（`（FAST_BUILD）`、`（KPM=KPN）`、`（SU_MANAGER=SukiSU Nova）`），解析脚本按括号取键，值里可以带空格；以后加选项只要在模板里加一行 + 在 `issues-options.py` 里登记键名，不用改工作流。

**机型能力门控**：勾了但机型不支持的功能，构建里自动跳过并记进 Summary，不报错、不中断。极速编译现在只看「有没有勾 + 内核主版本」——天玑（`mt*`）不再按平台自动跳过，和骁龙走同一条 make 快路径；6.12 及以上仍然只有 Kleaf/bazel，`FAST_BUILD` 会置 0 并直接走官方脚本。判定不看机型清单，新增机型自动跟着走。

> Actions 页面里这个工作流显示 **0 workflow runs** 是正常的：它只由事件触发，不会自己跑。**先真建一个 issue**（标题带 `[build]`），那一页才会出现第一条记录。
> 模板文件名必须是 `.github/ISSUE_TEMPLATE/build.yml`（不能叫 `ISSUE_TEMPLATE-build.yml`、也不能平铺在 `.github/` 下），否则 New issue 里不会出现「一键编译（多选机型）」这个入口。

兜底两招：

- **手动补跑**：Actions → Build from issue (多选机型) → Run workflow → 填 issue 编号，会把那个 issue 的勾选重新解析后触发 `build.yml`。
- **没模板也能用**：自己建 issue，标题以 `[build]` 开头，正文写勾选行即可，简写也认：
  ```
  - [x] ace5_b
  - [x] 13t
  - [x] 6t
  ```
  一条简写命中多台（如 `ace5`）会被忽略并提示，不会瞎猜。

- 想重编：把 issue 关掉再重新打开（`reopened` 会再解析一次），或新建一个。
- 一台都没勾：工作流会回你一句「没有读到勾选的机型」并失败退出，不会触发空编译。
- 想改其它编译参数（`SUFFIX` / `KSU_META` / 内核版本串等自由填写的项目）仍走 Actions 页面的 Run workflow；issue 模板只放勾选项，不放需要手打的文本框。
- 触发工作流的权限必须是 `actions: write`（`gh workflow run` 用），再配 `contents: read`（checkout）和 `issues: write`（回评论）。少了 `actions: write` 会在「触发 build.yml」那步被 403 拒掉。
- 需要仓库里有一个 `build` 标签才会自动打标（模板里写了 `labels: ["build"]`）；标签不存在也不影响触发，触发只看标题前缀。
- 想少并发、省额度：把 `build.strategy.max-parallel` 从 `8` 改小（1–20，免费账户并发上限 20）。

### KPM / KPN 全机型适配

`Apply KPX and Replace Image` 现在不挑机型，按下面的顺序自适应：

1. **找 Image**：`out/Final-Image-Find/Image` → `common/out/arch/arm64/boot/Image` → `out/arch/arm64/boot/Image` → `common/arch/...` → `arch/...` → `AnyKernel3/Image`，6.6 / 6.12 的 GKI 与新分支都能命中。
2. **找工具**：KPM 走 `SukiSU_patch/kpm`（回落 `Action-Build/patches/kpm`、`SukiSU_patch/other/kpm`），KPN 走 `Action-Build/patches/kpn`（回落 `SukiSU_patch/kpn`）；`kpimg` 名称兼容 `kpimg` / `kpimg-linux` / `kpimg-android`，并且**只认大于 4KB 的**（`patch_linux` 内嵌的那个空壳只有 16 字节，用了会卡第一屏）。
3. **打补丁**：KPM 用 `-p -s 123`，KPN 用 `-p`；失败自动换另一组参数重试一次。
4. **校验产物**：输出必须是 ARM64 Image（`0x38` 处 `ARM\x64`）且体积不小于原来的 90%，否则丢弃。
5. **回写**：`AnyKernel3/Image`、`out/Final-Image-Find/Image`、`common|out/arch/arm64/boot/Image` 一并覆盖；`LEGACY_COMPAT=1` 生成的 `Image.gz` 会按新 Image 重新压一遍。

任何一步不满足（没 Image、没工具、打不了、校验没过）都只打 `::warning` 并**保持未打补丁的 Image 继续构建**——KPM 失败不会产出坏包，也不会把整条构建炸掉。
