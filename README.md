# Kernel Build Action

一加全机型内核自动化构建 · 制作人 **HuiMiao / 灰渺**

仓库：`xiaoxin-66/oneplus-kernel-ci`　工作流：`Kernel Build Action`　许可：MIT

无需本地环境，在 GitHub 网页上选一个机型、点一次运行，就能拿到可直接刷入的 AnyKernel3 刷机包（带 SukiSU Nova / SUSFS 内核支持）。全部逻辑都在 Actions 里跑完，你只需要下载产物。

---

## 一、快速开始

1. 打开仓库的 **Actions** 页面，左侧选择 **Kernel Build Action**。
2. 点右上角 **Run workflow**，分支保持 `main`。
3. 在 `配置文件` 下拉里选你的机型（共 57 个选项），其余参数保持默认即可。
4. 点绿色 **Run workflow** 开始构建。全程约 40~90 分钟（开了极速构建会更快）。
5. 构建完成后进入该次运行页面底部 **Artifacts**，下载 `AK3` 刷机包；开了 ZRAM 会多一个 ZRAM 模块包；`HOT_SWITCH` 开着会再多一个 `SWITCH` 内核热切换模块包。

> 只有你自己仓库的 Actions 才会跑你的构建，产物也只在你自己的 Artifacts 里，不会上传到别处。

---

## 二、参数说明

`Run workflow` 表单共 25 个输入（已到 GitHub 硬上限），全部有默认值，熟悉后按需改。

### 机型与版本标识

| 参数 | 类型 | 默认 | 说明 |
|---|---|---|---|
| `BUILD_ALL` | 复选框 | `false` | 一键编译全部机型。勾上后忽略下面的 `FILE`，直接把 57 台全部丢进矩阵并行构建，每台自动跳过自己不支持的功能 |
| `FILE` | 下拉 | `oneplus_15` | 机型配置，57 个选项覆盖一加手机与平板全系（Nord / Ace / 数字旗舰 / Pad）。`BUILD_ALL=true` 时忽略 |
| `SUFFIX` | 文本 | 空 | 自定义内核后缀。留空自动生成随机伪官方后缀，填 `-1` 关闭后缀 |
| `RESUBLEVEL` | 文本 | 空 | 自定义内核 SUBLEVEL 等级欺骗 |
| `BUILD_TIME` | 文本 | `Wed Jul 15 11:18:49 UTC 2026` | 自定义构建时间。填 `F` 使用当前 UTC 时间，填 `-1` 关闭 |
| `SU_MANAGER` | 下拉 | `SukiSU Nova` | Root 管理器内核层五选一：`SukiSU Nova` / `FinaSU` / `BaKaSU` / `KernelSU` / `KernelSU-Next`。详见第六节 |
| `KSU_META` | 文本 | `main/builtin/HuiMiao/` | 管理器内核标识，四段格式：`分支名/内置分支名/版本标识/回退提交`。**前两段可以填 `auto`**（或 `-`、留空），由工作流自动识别真实分支并写回环境变量与版本串 |

### Root 与内核模块

| 参数 | 类型 | 默认 | 说明 |
|---|---|---|---|
| `KPM` | 下拉 | `KPM` | 内核模块实现方式，可选 `KPM`（patch_linux 直接修补）、`KPN`（kptools + kpimg 打包）、`N/A` 关闭 |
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
| `HOT_SWITCH` | 下拉 | `on` | 额外产出一个「内核热切换」模块，装进管理器后点「执行」就能换内核，不用重刷 zip。详见第六节 |

---

## 三、产物说明

### AnyKernel3 刷机包

命名格式：`<仓库名>_AK3_<机型显示名>_HuiMiao_<内核版本><后缀>`

例如：`oneplus-kernel-ci_AK3_OnePlus15_HuiMiao_6.6.118-...`

刷入时在管理器里显示的文案（已换成我们自己的标识）：

- `kernel.string`：`OnePlus Kernel by HuiMiao`
- 开始安装：`开始安装一加定制内核 (HuiMiao)...`
- 署名：`Powered by GitHub@xiaoxin-66 (HuiMiao / 灰渺)`，并附 `QQ 频道: HX00000OvO`、`TG 频道: @OnePlusXingQiu`
- 结束横幅：`刷 入 完 成` + `制作人: HuiMiao / 灰渺` + `请重启设备，首次开机会耗时较长。` + `如卡开机，请回刷原厂 boot 恢复。`

Magisk 检测、SUSFS 模块安装、音量键选择等交互逻辑保持原样，没有改动。

### 随包模块（一次刷入全搞定）

刷机包里现在自带 `modules/` 目录，**单独模块不用再去单独下载安装**：

| 包内文件 | 什么时候会有 | 刷入行为 |
|---|---|---|
| `modules/hotswitch.zip` | `HOT_SWITCH=on`（默认） | **强制安装，不询问、不可跳过**（装了才有热切换功能） |
| `modules/zram-<算法>.zip` | `ZRAM` 第一段填 `1` | 询问一次，音量上跳过 / 音量下安装 |

刷入流程：

1. 刷完内核 → **自动装热切换模块**（不弹任何选项）。装不上时会提示，并自动把这个 zip 复制到 `/sdcard/Download/`（找不到可写目录就复制到 `/tmp/`），开机后在管理器里点一下即可。
2. 如果包内还有 ZRAM 等可选模块，再问一次：

```
音量上键：跳过安装（内核照常刷入）
音量下键：安装这些模块
```

安装器识别顺序：`ksud`（`/data/adb/ksud` → `/data/adb/ksu/bin/ksud` → `/data/adb/sukisu/ksud`），都没有则回落 `magisk --install-module`。

`SUSFS 模块`（`ksu_module_susfs_*.zip`）仍走原来的独立询问逻辑，和随包模块互不影响。单独的 `SWITCH` / `ZRAM` 产物依旧会单独上传，想事后补装也行。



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
hotswitch/             # 内核热切换模块模板（action.sh / customize.sh / module.prop.tpl）
lib/ccache             # 自带 ccache 二进制，编译缓存用
ZRAM.zip               # ZRAM 模块源码包，流程会解压后编译
```

---

## 五、注意事项

**表单最多 25 个输入。** GitHub 对 `workflow_dispatch` 的输入数量有硬上限 25，超过整个工作流会判为无效、连 job 都不会启动。现在已经用满 25 个（含 `HOT_SWITCH`、`SU_MANAGER`），再加任何输入都会让整个工作流失效，新功能只能合并进现有参数。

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
| `UP_SRC_ACTIONBUILD` | 复刻源仓库：`scripts/`（defconfig 工具、SUSFS 兼容脚本）、`patches/` |
| `UP_SRC_AK3` | 刷机模板：`anykernel.sh`、`tools/magiskboot`、SUSFS 模块安装 |
| `UP_SRC_SCHED` | 风驰补丁（`mt6991` / `sm8735` / `sm8750` 三分支） |
| `UP_SRC_LZ4` | LZ4 升级脚本 |
| `UP_SRC_APPENDIX` | 清单附录仓库（`owner|repo`），`DYNAMIC_REPO=auto` 时也按它的 owner 走 |

想全部换成自己的镜像，把这 6 行改成你的地址即可，其它代码不用动。`DYNAMIC_REPO` 默认 `auto`，表单上不再出现任何上游账号名。

## 六、Root 管理器（五选一：SukiSU Nova / FinaSU / BaKaSU / KernelSU / KernelSU-Next）

`SU_MANAGER` 决定把哪个 Root 管理器的内核层编进内核，一次只能选一个。

| 管理器 | 仓库 | setup.sh 调用方式 | 版本文件 |
|---|---|---|---|
| `SukiSU Nova`（默认） | `SukiSU-Nova/SukiSU-Nova` | `setup.sh <内置分支>` | `kernel/kbuild-config/version.mk` |
| `FinaSU` | `LyraVoid/FinaSU` | `setup.sh <内置分支>` | 同 Nova |
| `BaKaSU` | `Baka-SU/BaKaSU` | 内置分支是 `builtin-new` 时**不带参数**（取最新 tag），否则传分支 | 布局不同，找不到就保留上游原串并提示 |
| `KernelSU` | `tiann/KernelSU` | `setup.sh <内置分支>`（主分支 `main`） | 同 Nova |
| `KernelSU-Next` | `KernelSU-Next/KernelSU-Next` | `setup.sh <内置分支>`（默认分支是 `dev`，`master` 也有） | 同 Nova |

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
| SukiSU Nova（推荐） | `SU_MANAGER=SukiSU Nova`、`KSU_META=main/builtin/HuiMiao/` |
| FinaSU | `SU_MANAGER=FinaSU`、`KSU_META` 的分支名改成 FinaSU 仓库里真实存在的分支 |
| BaKaSU | `SU_MANAGER=BaKaSU`、内置分支填 `builtin-new` 即取最新 tag |
| KernelSU（官方） | `SU_MANAGER=KernelSU`、分支一般填 `main` |
| KernelSU-Next | `SU_MANAGER=KernelSU-Next`、分支填 `master`（稳定）或 `dev`（跟随默认分支） |
| 不想管分支 | `KSU_META=auto/auto/HuiMiao/` —— 管理器和内置分支全自动识别 |

内核热切换模块和五个管理器都兼容，装在哪个管理器里都能点「执行」。

## 七、内核热切换（HOT_SWITCH）

构建时会多产出一个**内核热切换模块**：装进管理器后，在模块页面点一下「执行」，就把这次构建的内核写进当前槽位的 `boot` 分区，重启即生效。不用重刷 zip、不用进 recovery、不用连电脑。

**产物名**：`<仓库名>_SWITCH_<机型显示名>_HuiMiao_<内核版本><后缀>`

**使用步骤**

1. **第一次必须先刷一次 AK3**（`.zip` 刷机包），把 boot 分区的 AVB 校验处理好；只装热切换模块、从没刷过 AK3 的机器不要直接用。
2. 下载 `SWITCH` 包，在管理器「模块」页面安装。
3. 安装完不要重启，直接在该模块上点「执行」（SukiSU Nova / FinaSU / BaKaSU / KernelSU / KernelSU-Next / Magisk 的模块「执行」按钮）。
4. 脚本会打印 `目标分区`、`已备份当前 boot`、`✅ 内核已切换：<版本>`。
5. 手动重启生效。首次开机会比平时久。

**它做了什么**

```
读 boot 分区 → dd 出 boot.img → magiskboot unpack
→ 用模块内置的 kernel 替换 → magiskboot repack
→ 校验新镜像不大于分区容量 → dd 写回 → sync
```

- 自动识别 A/B 槽位（`ro.boot.slot_suffix`），只写当前槽。
- 第一次运行会把当时的 boot 备份到 `/data/local/tmp/hui_hot_switch/boot-orig.img`，之后不再覆盖。
- 任何一步失败都**不会写分区**，会直接退出并说明原因（缺 `magiskboot`、解包没有 `kernel`、镜像超容量、repack 失败）。
- 只替换内核镜像，不动 ramdisk、不碰设备树、不动 Magisk / SUSFS 模块，所以刷过的模块和 root 状态都保留。

**切回旧内核**

- 装另一个版本构建出的 `SWITCH` 包，同样点「执行」；或
- 进 fastboot：`fastboot flash boot <设备上的 boot-orig.img>`（先把备份拷出来）。

**限制**（说清楚，免得白折腾）

- 只对「内核在 `boot` 分区」的机型有效。解包后拿不到 `kernel`（内核在 `init_boot` / `vendor_boot` 的结构）会直接退出，不会硬写。
- 不处理 AVB 签名，依赖第一次 AK3 刷入时已经把 boot 校验绕过。
- 不做 A/B 双槽互切，只写当前槽。

---

### SELinux 上下文这块说明

结论：**刷入阶段不碰 SELinux，运行时只有一个点需要看。**

- **AK3 刷入（recovery 里）**：recovery 本身基本是 permissive，写 boot / 解包 / 重打包都不涉及 SELinux 上下文，不需要 `restorecon`。
- **模块安装**：SUSFS 模块走 `ksud module install`，模块文件的上下文由管理器自己设置——这就是为什么我们不加任何 `chcon`。之前只认 `/data/adb/ksud` 一个路径，现在会依次回落 `/data/adb/ksud` → `/data/adb/ksu/bin/ksud` → `/data/adb/sukisu/ksud`，KernelSU / KernelSU-Next / SukiSU / FinaSU / BaKaSU 都能认到。
- **热切换模块写 boot**：这一步在系统运行时做，是唯一可能被 SELinux 拦的地方（`avc: denied { write }`）。`action.sh` 现在会先打印 `getenforce` 结果和分区上下文，写失败时明确提示：换 Magisk 管理器执行，或临时 `setenforce 0` → 执行 → 立刻 `setenforce 1`。
- **构建期自检**：改完刷入文案后会对 `anykernel.sh` 跑一次 `bash -n`，引号类/上下文类的改写错误会在构建阶段就报出来（`exit 30`），不会等到刷机才发现。

## 八、Ace 5 风驰内核（自动识别，无需额外选项）

风驰（HMBIRD）驱动只有一个开关：**`SCHED_HMBIRD` 勾上即可**。选什么机型、走原版还是移植，工作流自己判断，不再需要单独的选项。

| 你选的机型 | 风驰来源 | 产物标记 |
|---|---|---|
| `oneplus_ace5_pro_b`（骁龙 8 Elite / sm8750） | 上游 `SCHED_PATCH` 的 `sm8750` 分支，原版补丁 `fengchi_oneplus_ace5_pro_b.patch` | `_FENGCHI` |
| `oneplus_ace5_b`（骁龙 8 Gen 3 / sm8650） | **两路自动选**：源码有 `sched_ext` → **scx 直通**（不打补丁，调度器用设备自带的 `oplus_bsp_sched_ext.ko`）；源码没有 → 回落用 Ace 5 Pro 原版补丁移植 | `_FENGCHI_SCX` / `_AEC5FengchiPort` |
| 13 / 13T / 13S / Pad 2 Pro / Pad 3 / Ace 6 / Ace 5 至尊 / Pad2 天玑 / Turbo 6 / Nord 6 | 各自的原版补丁 | `_FENGCHI` |
| 其他机型 | 上游没有补丁，**不显示风驰、也不执行** | — |


### Ace 5 的 scx 直通（推荐路径）

一加官方在 `vendor_dlkm` 里就带了 `oplus_bsp_sched_ext.ko`（Ace 5 与真我 GT6 / GT Neo6 的该模块核心代码一致，属于同一套 scx 调度器），
所以 **Ace 5 根本不需要改调度器源码**：内核只要有 `sched_ext`，开机后厂商模块加载上来就是官方风驰。

构建时的行为：

1. 守卫阶段检查源码里有没有 `config SCHED_CLASS_EXT`；
2. 有 → `SCHED_MODE=scx`，**完全跳过风驰补丁**（不 fuzz、不改 sched 目录），只注入 `CONFIG_SCHED_CLASS_EXT` / `CONFIG_BPF_SYSCALL` / `CONFIG_BPF_JIT`；
3. 没有 → `SCHED_MODE=port`，回到原来的「Ace 5 Pro 补丁移植」路径，任何 `.rej` 直接 `exit 14`。

刷完在设备上验证（不重启也能先看前两条）：

```bash
ls -l /vendor_dlkm/lib/modules/oplus_bsp_sched_ext.ko   # 官方模块在不在
lsmod | grep oplus_bsp_sched_ext                        # 有没有加载
ls /sys/kernel/sched_ext/ 2>/dev/null                   # 有 scx 的话这里能看到调度器
dmesg | grep -iE "sched_ext|scx" | tail -20             # 加载/报错信息
```

`lsmod` 有、`/sys/kernel/sched_ext/` 有内容，就算风驰生效；`dmesg` 里出现符号缺失（`Unknown symbol`）说明 ABI 不匹配，把 `SUFFIX` 清空（不改内核版本串）重编。

### 关于「移植到其他 8G3 机型」

理论上可行（同一套 scx 代码），但那是**逆向 + 真机验证**的活：需要目标机 `/vendor_dlkm/lib/modules/oplus_bsp_sched_ext.ko` 和 `/proc/kallsyms` 才能对齐符号。
本流水线只负责「构建出带 sched_ext 的内核 + 把模块打进包里」，不做逆向；真要扩到别的机型，把这两个文件给我，我再按机型加白名单。

### 怎么用

| 场景 | 参数 |
|---|---|
| Ace 5 Pro 要风驰 | `FILE=oneplus_ace5_pro_b`、`SCHED_HMBIRD` 勾上 |
| Ace 5（非 Pro）要风驰 | `FILE=oneplus_ace5_b`、`SCHED_HMBIRD` 勾上，工作流自动转移植 |
| 不要风驰 | `SCHED_HMBIRD` 不勾 |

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

## 九、向下兼容低版本内核（5.10 / 5.15）

低版本内核刷入后不开机，绝大多数不是编译器问题，而是这几类改动把老内核弄坏了。工作流现在会自动识别并规避，不需要新参数（表单已用到 24 个，接近硬上限）。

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

1. **最简内核**：`FILE` 选机型，`KPM=N/A`、`SUSFS_CI=N/A`、`LSM_BBG/NETFILTER/CCM/NOMOUNT/UNICODE_BYPASS/SCHED_HMBIRD/DROID_SPACES/RE_KERNEL` 全关、`ZRAM` 写 `0/lz4kd/8589934592`、`SUFFIX` 留空、`HOT_SWITCH=off`。能开机 → 说明兼容层生效，问题出在功能项。
2. 加 `KPM=KPM` 再跑一次；能开机再加 `SUSFS_CI=CI`；再依次开 `LSM_BBG` / `NETFILTER` / `CCM`。
3. 哪一步开始不开机，就是那一项在你这版内核上不兼容，单独报出来即可，不用整体回退。
4. 抓日志定位：卡开机时 `adb shell cat /proc/last_kmsg`（老内核）或 `adb shell cat /sys/fs/pstore/console-ramoops`；能进 fastboot 就直接回刷原厂 `boot` 恢复。

### 说清楚的部分

兼容层是把已知会踩的坑绕开、把体积压下来、把版本串还原，**降低**旧内核不开机的概率，不代表任何机型一定开机。真机上仍有编译工具链、源码分支、厂商模块签名等因素，出问题按上面的顺序二分排查最快。

---

## 十、按机型的功能支持（只显示支持的）

GitHub 的 `Run workflow` 表单是静态的，没法按机型动态隐藏输入框。所以「只显示支持的功能」发生在构建时：

- 不支持的功能**不会执行**，也不会出现在构建日志和 Job Summary 里；
- 运行页底部的摘要只列出**这台机器支持的功能**，末尾一句说明隐藏了几项，不点名；
- 你在表单里误开了某个不支持的功能，也不会把内核搞坏，只会被静默跳过。

### 5.10 机型

BBRv3 拥塞控制（`CCM`）、ZRAM 附加模块（`ZRAM`）、Unicode 绕过（`UNICODE_BYPASS`）、DroidSpaces（`DROID_SPACES`）、Re-Kernel（`RE_KERNEL`）、基带保护（`LSM_BBG`）、NoMount（`NOMOUNT`）、KPM / KPN（`KPM`）、内核热切换（`HOT_SWITCH`）

### 5.15 机型

同 5.10：BBRv3、ZRAM、Unicode 绕过、DroidSpaces、Re-Kernel、基带保护、NoMount、KPM / KPN、内核热切换

### 6.1 机型

上面 5.15 的全部，**外加 LZ4 升级（`LZ4_UPDATE`）**

### 6.6 机型

6.1 的全部，**外加风驰驱动（`SCHED_HMBIRD`，勾上即可；Ace 5 自动走移植）**

### 6.12 机型

Unicode 绕过、DroidSpaces、Re-Kernel、LZ4 升级、基带保护、NoMount、KPM / KPN、内核热切换、风驰驱动（限骁龙 8 Elite / 天玑 9400 平台）

### 风驰驱动的平台范围

风驰驱动按**机型**判定（上游是按机型给补丁文件的，不是按平台）：`sm8750` 的 Ace 5 Pro / 13 / 13T / 13S / Pad 2 Pro / Pad 3 / Ace 6、`mt6991` 的 Ace 5 至尊版 / Pad2 天玑版、`sm8735` 的 Turbo 6 / Nord 6 有原版补丁；**Ace 5（`sm8650`）自动走移植**。其余机型不显示风驰、也不会执行。

### 说明

上游没提供补丁的版本 / 平台组合，不会出现在上面的清单里，也不会执行；需要时得自己移植内核补丁，改开关没用。

---

---

## 十一、本地自检（不编译内核也能验）

仓库自带一套离线验证脚本，改完工作流先跑它，能在不花几小时编译的前提下把流程逻辑查一遍：

```
bash tools/verify.sh
```

它会检查：工作流结构（输入数量 / 默认值 / 选项）、`build.yml` 里每段脚本的 shell 语法、57 个机型 × 5 种内核版本的兼容守卫决策、13 个功能开关是否真的接到步骤上、Ace 5 Pro / Ace 5 两种风驰模式的机型互斥、热切换模块打包与 `action.sh` 的三种失败场景、cleanup 的名字匹配。结果写到 `tools/verify-report.md`，附带 57 机型 × 风驰的支持矩阵。

注意：这只验证「流程和脚本」，不等于内核能编出来、更不等于能开机。真机结果只能靠实际跑一次构建 + 刷入确认。

## 十二、一键全机型 + 编译加速

### 一键全机型（BUILD_ALL）

工作流拆成两个 job：

| job | 作用 |
|---|---|
| `plan`（Plan device matrix） | 算矩阵：`BUILD_ALL=false` → 只编 `FILE` 那一台；`BUILD_ALL=true` → 读 `devices.json` 的 57 台全部上 |
| `build`（build） | `strategy.matrix` 每台一个独立 runner，`max-parallel: 8`，互不影响；一台失败不拖累其他（`fail-fast: false`） |

- 全机型模式下每个 job 的名字只显示自己那台机型，产物名各带机型，不会互相覆盖。
- 不支持的功能在 `Feature Compatibility Guard` 阶段就被判定跳过：Summary 里列出「⏭️ 已跳过」和具体原因，构建过程**不执行、不报错、不中断**。
- 想少并发、省额度：把 `build.strategy.max-parallel` 从 `8` 改小（1–20，免费账户并发上限 20）。
- 全机型一次跑完 = 57 个 runner 各拉一遍源码，耗时和额度都很大；想分批就把 `devices.json` 里不用的机型删掉（它就是下拉列表的完整清单）。

### 编译加速（这次加的）

| 位置 | 改动 | 效果 |
|---|---|---|
| `repo sync` | `-j$(nproc)` → `-j$((nproc*2))` | 下载阶段并行翻倍，4 核机器用 8 线程拉源码 |
| `make` | `-j$(nproc --all)` → `-j$((nproc+2))` | 4 核跑 6 个 job，IO 等待有活可干，整体通常快 10–25% |
| ccache | 加 `CCACHE_COMPRESS/COMPRESSLEVEL=1`、`CCACHE_SLOPPINESS`、`CCACHE_BASEDIR`、上限 6G | 命中率更高、缓存体积更小，第二次构建明显更快 |
| ThinLTO 缓存 | `cache_size_bytes=3g` → `5g` | LTO 复用更多中间产物 |
| 已有 | `FAST_BUILD`（默认开）、ccache 分机型缓存、ThinLTO 缓存、APT 缓存 | 保持 |

> 提示：全机型并发跑时 repo 缓存总上限 10G 会被多台机型轮换驱逐，这时可以把 `BUILD_NOCACHE` 勾上（每台都全新编译，但不会互相抢缓存）。

## 十三、免责声明与致谢

本项目是对上游开源实现的完整复刻与改造，**上游版权与作者署名集中在 `CREDITS.md`**（`LICENSE` 保留上游原始版权声明，属许可要求）：工作流改名 `build.yml`、显示名 `Kernel Build Action`、刷入文案与管理器标识换成 HuiMiao 品牌，核心构建逻辑未改。

涉及的上游项目与作者明细见 `CREDITS.md`：构建脚本与补丁集（Action-Build）、刷机模板（AnyKernel3，原作者 osm0sis）、风驰补丁、LZ4 脚本、清单附录，以及 SukiSU Nova、SUSFS、KernelSU / KernelSU-Next、BBRv3、ntsync、DroidSpaces、Re-Kernel、NoMount、ZRAM 附加模块、KPM / KPN 工具。刷入脚本里的原作者署名行已在构建时删除，署名只保留在 `CREDITS.md`。

内核构建与刷机存在风险，请自行备份、自行承担后果。构建产物仅供个人学习与自用，请遵守你所在地区法律法规与设备保修条款。

---

制作人：HuiMiao / 灰渺　QQ 频道：HX00000OvO　TG 频道：@OnePlusXingQiu（需代理）
