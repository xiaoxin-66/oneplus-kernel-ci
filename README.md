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

`Run workflow` 表单共 25 个输入（已到 GitHub 的硬上限），全部有默认值，熟悉后按需改。

### 机型与版本标识

| 参数 | 类型 | 默认 | 说明 |
|---|---|---|---|
| `FILE` | 下拉 | `oneplus_15` | 机型配置，57 个选项覆盖一加手机与平板全系（Nord / Ace / 数字旗舰 / Pad） |
| `SUFFIX` | 文本 | 空 | 自定义内核后缀。留空自动生成随机伪官方后缀，填 `-1` 关闭后缀 |
| `RESUBLEVEL` | 文本 | 空 | 自定义内核 SUBLEVEL 等级欺骗 |
| `BUILD_TIME` | 文本 | `Wed Jul 15 11:18:49 UTC 2026` | 自定义构建时间。填 `F` 使用当前 UTC 时间，填 `-1` 关闭 |
| `KSU_META` | 文本 | `main/builtin/HuiMiao/` | 管理器内核标识，四段格式：`分支名/内置分支名/版本标识/回退提交`，前两段必填 |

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
| `DYNAMIC_REPO` | 文本 | `Numbersf` | 动态清单仓库所有者（OnePlusOSS 里没有的机型走这里） |
| `SPACE_NOCLEAN` | 布尔 | 关 | 停用工作区空间清扫（排查问题时可开） |
| `BUILD_NOCACHE` | 布尔 | 关 | 本次不读也不写缓存（缓存疑似污染时用） |

### 扩展功能（本仓库新增）

| 参数 | 类型 | 默认 | 说明 |
|---|---|---|---|
| `HOT_SWITCH` | 下拉 | `on` | 额外产出一个「内核热切换」模块，装进管理器后点「执行」就能换内核，不用重刷 zip。详见下文第七节 |
| `AEC5_FENGCHI` | 下拉 | `off` | 风驰内核：`off` 关闭、`pro` = Ace 5 Pro 原版、`ace5` = Ace 5 移植版。详见第七节 |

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

**表单最多 25 个输入。** GitHub 对 `workflow_dispatch` 的输入数量有硬上限 25，超过整个工作流会判为无效、连 job 都不会启动。现在已经用满 25 个（含 `HOT_SWITCH`、`AEC5_FENGCHI`），再加任何输入都会让整个工作流失效，新功能只能合并进现有参数。

**Actions 权限要开写。** 仓库 `Settings → Actions → General → Workflow permissions` 选 **Read and write**，否则产物上传和发版会失败。

**`ZRAM.zip` 必须提交进仓库。** 如果 `.gitignore` 里有 `*.zip`，这个包会被忽略，开了 ZRAM 会报找不到源码包。

**清理缓存的工作流要填显示名。** `cleanup.yml` 的 `workflow_name` 输入按工作流显示名匹配，这里要填 `Kernel Build Action`。

**极速构建失败是正常的兜底路径。** 极速构建（树内 clang + ccache）在部分老内核上会失败，流程会自动回落到官方脚本重编，日志里看到 `Fallback to Build Kernel` 成功即可。

**旧内核先跑最简版。** 5.10 / 5.15 机型第一次构建，建议 `KPM=N/A`、`SUSFS_CI=N/A`、所有补丁开关关、`ZRAM` 第一段填 `0`、`SUFFIX` 留空，先确认这版能开机，再逐项往上加（见第八节）。

**卡开机怎么办。** 刷入前务必备份原厂 `boot`（或 `init_boot`），异常时回刷原厂镜像即可恢复。首次开机时间会明显变长，这是正常的。

---

## 六、内核热切换（HOT_SWITCH）

构建时会多产出一个**内核热切换模块**：装进管理器后，在模块页面点一下「执行」，就把这次构建的内核写进当前槽位的 `boot` 分区，重启即生效。不用重刷 zip、不用进 recovery、不用连电脑。

**产物名**：`<仓库名>_SWITCH_<机型显示名>_HuiMiao_<内核版本><后缀>`

**使用步骤**

1. **第一次必须先刷一次 AK3**（`.zip` 刷机包），把 boot 分区的 AVB 校验处理好；只装热切换模块、从没刷过 AK3 的机器不要直接用。
2. 下载 `SWITCH` 包，在管理器「模块」页面安装。
3. 安装完不要重启，直接在该模块上点「执行」（KernelSU / SukiSU Nova / F00KSU 的模块操作按钮）。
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

## 七、AEC5 风驰内核（AEC5_FENGCHI）

风驰（HMBIRD）驱动分两条路走：**Ace 5 Pro 用上游原版，Ace 5（非 Pro）用移植版**。

| 取值 | 适用机型 | 风驰来源 | 产物标记 |
|---|---|---|---|
| `off` | 全部 | 不打风驰 | — |
| `pro` | `oneplus_ace5_pro_b`（骁龙 8 Elite / sm8750） | 上游 `SCHED_PATCH` 的 `sm8750` 分支，原版补丁 `fengchi_oneplus_ace5_pro_b.patch` | `_FENGCHI` + `_AEC5Fengchi` |
| `ace5` | `oneplus_ace5_b`（骁龙 8 Gen 3 / sm8650） | 上游没有该平台分支，**用 Ace 5 Pro 的原版补丁移植** | `_FENGCHI_PORT` + `_AEC5FengchiPort` |

### pro 模式（Ace 5 Pro，原版）

| 参数 | 值 |
|---|---|
| `FILE` | `oneplus_ace5_pro_b` |
| `AEC5_FENGCHI` | `pro` |
| 其余 | `FAST_BUILD=on`、`KPM=KPM`、`HOT_SWITCH=on` 即可，`SCHED_HMBIRD` 留 `off` 也会强制开启 |

选错机型会直接 `exit 31`；CPU 不支持会 `exit 32`，不会硬打。

### ace5 模式（Ace 5，移植）

| 参数 | 值 |
|---|---|
| `FILE` | `oneplus_ace5_b` |
| `AEC5_FENGCHI` | `ace5` |
| 其余 | 同上 |

移植的查找顺序：

1. **优先用仓库里的 `patches/fengchi/oneplus_ace5_b.patch`** —— 针对 Ace 5 源码手工调好的补丁，放进去就会被直接用。
2. 没有的话，拉 `sm8750` 分支的 `fengchi_oneplus_ace5_pro_b.patch`，用 `patch -p1 -F 3 --forward` 做 fuzz 移植。
3. 移植后**留有任何 `.rej` 就立即停止**，并列出 `.rej` 文件路径，绝不产出半残内核。

看到「移植未收敛」时的处理：

- 下载那次运行的日志，找到列出的 `.rej`：
- 按 Ace 5 的源码结构把 reject 里的 hunk 改对（多数是行号漂移与相邻函数名不同，逻辑本身一致）；
- 导出成 `fengchi_oneplus_ace5_b.patch`，放进仓库 `patches/fengchi/`，重跑同一套参数即可，之后就一直走「仓库内补丁」这条稳定路径。

命名规则：`patches/fengchi/fengchi_<FILE>.patch`，`<FILE>` 就是表单里选的机型值（`_bak` 会自动去掉）。

### 注意

`pro` 和 `ace5` 互斥且机型必须对得上：`pro` 只认 `ace5_pro`，`ace5` 只认非 Pro 的 `ace5`，填错直接报错退出，不会把 Pro 的补丁套到普通版上跑。

---

## 八、向下兼容低版本内核（5.10 / 5.15）

低版本内核刷入后不开机，绝大多数不是编译器问题，而是这几类改动把老内核弄坏了。工作流现在会自动识别并规避，不需要新参数（表单已经顶到 25 个上限）。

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

## 九、按机型的功能支持（只显示支持的）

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

6.1 的全部，**外加风驰驱动（`SCHED_HMBIRD`，Ace 5 Pro 用 `AEC5_FENGCHI` 一键预设）**

### 6.12 机型

Unicode 绕过、DroidSpaces、Re-Kernel、LZ4 升级、基带保护、NoMount、KPM / KPN、内核热切换、风驰驱动（限骁龙 8 Elite / 天玑 9400 平台）

### 风驰驱动的平台范围

风驰驱动只看芯片平台，只有这三条会显示：**`sm8750`（骁龙 8 Elite，含 Ace 5 Pro）、`mt6991`（天玑 9400）、`sm8735`**。其他平台的风驰驱动不会出现在功能清单里，也不会执行。

例外：`AEC5_FENGCHI=ace5` 时，Ace 5（`sm8650`）会用移植版风驰，此时功能清单里显示的是「风驰驱动（Ace 5 移植版）」。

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

## 十、免责声明与致谢

本项目基于 MIT 许可的上游实现（`Numbersf/Action-Build`）完整复刻并改造：工作流改名 `build.yml`、显示名 `Kernel Build Action`、刷入文案与管理器标识换成 HuiMiao 品牌，核心构建逻辑未改。

涉及的上游项目与作者（按项目名记录，不附外链）：SukiSU Nova、SUSFS、KernelSU / KernelSU-Next、AnyKernel3、BBRv3、ntsync、HMBIRD 风驰驱动、DroidSpaces、Re-Kernel、NoMount、ZRAM 附加模块、KPM / KPN 工具。

内核构建与刷机存在风险，请自行备份、自行承担后果。构建产物仅供个人学习与自用，请遵守你所在地区法律法规与设备保修条款。

---

制作人：HuiMiao / 灰渺　QQ 频道：HX00000OvO　TG 频道：@OnePlusXingQiu（需代理）
