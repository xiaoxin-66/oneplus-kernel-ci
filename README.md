# Kernel Build Action

一加全机型内核自动化构建 · 制作人 **HuiMiao / 灰渺**

仓库：`xiaoxin-66/oneplus-kernel-ci`　工作流：`Kernel Build Action`　许可：MIT

无需本地环境，在 GitHub 网页上选一个机型、点一次运行，就能拿到可直接刷入的 AnyKernel3 刷机包（带 SukiSU Nova / SUSFS 内核支持）。全部逻辑都在 Actions 里跑完，你只需要下载产物。

---

## 一、快速开始

1. 打开仓库的 **Actions** 页面，左侧选择 **Kernel Build Action**。
2. 点右上角 **Run workflow**，分支保持 `main`。
3. 在 `配置文件` 下拉里选你的机型（共 57 个选项，覆盖一加手机主线与 _b/_v 常用变体），其余参数保持默认即可。
4. 点绿色 **Run workflow** 开始构建。全程约 40~90 分钟（开了极速构建会更快）。
5. 构建完成后进入该次运行页面底部 **Artifacts**，下载 `AK3` 刷机包；开了 ZRAM 会多一个 ZRAM 模块包；热切换模块内置在刷机包里，不再单独出 `SWITCH` 包。

> 只有你自己仓库的 Actions 才会跑你的构建，产物也只在你自己的 Artifacts 里，不会上传到别处。

---

## 二、参数说明

`Run workflow` 表单共 25 个输入（已到 GitHub 硬上限），全部有默认值，熟悉后按需改。

### 机型与版本标识

| 参数 | 类型 | 默认 | 说明 |
|---|---|---|---|
| `BUILD_ALL` | 复选框 | `false` | 一键编译全部机型。勾上后忽略下面的 `FILE`，直接把 57 台全部丢进矩阵并行构建（`max-parallel: 8`，全量跑一次很费时间，建议先单机验证），每台自动跳过自己不支持的功能 |
| `FILE` | 下拉 | `oneplus_15` | 机型配置，57 个选项覆盖一加手机与平板常用机型（含 `_b` / `_v` / `_u` / `_t` / `_s` 变体）（Nord / Ace / 数字旗舰 / Pad）。`BUILD_ALL=true` 时忽略 |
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
| `HOT_SWITCH` | 下拉 | `on` | 把「内核热切换」模块内置进刷机包，刷完点「执行」就能换内核，不用重刷 zip。详见第七节 |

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

`SUSFS 模块`（`ksu_module_susfs_*.zip`）仍走原来的独立询问逻辑，和随包模块互不影响。ZRAM 模块仍单独产出压缩包；热切换模块只在刷机包内置，不再单独上传。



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
  kpm/kptools-linux + kpm/kpimg  # KPM 修补工具（当前 patch_linux 内嵌 kpimg 为空，已改用 kptools 直打）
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
| `CPU` / `ANDROID_VERSION` | `tools/device-platforms.tsv`（57 台机型真实平台表，先精确匹配，再退回去掉 `_v/_b/_bak` 的名字） |
| `CPUD` | 由机型名推导（`oneplus_ace5_b` → `oneplus_ace5`） |
| `BUILD_METHOD` | 默认 `gki_defconfig` |

- 用了兜底会在日志打 `::warning::`，并在 Job Summary 里记一行，一眼能看出这台用了兜底值。
- 如果机型表里也查不到该机型，仍然**硬失败**（不会静默产出错包）。
- 逻辑集中在 `scripts/manifest_fallback.sh`，可以单独跑：`bash scripts/manifest_fallback.sh oneplus_ace5_b cpu`。
- **只上传 build.yml 也能跑**：`Ensure Helper Scripts` 步骤内嵌了 `scripts/manifest_fallback.sh` 与 `scripts/ak3-extra-modules.sh` 的完整内容，仓库里没有这两个文件时自动写入（日志打 `notice`）；仓库里有就用仓库版本。`tools/verify.sh` 会比对两边是否一致，改了脚本忘记改内嵌会直接报错。


### 管理器安装包（保持上游原名，自动取最新）

刷机包根目录里的 apk 是**给你刷完自己装的管理器**，刷入脚本不会自动装它（recovery 里 `pm install` 不可靠）。文件名、版本号完全保持上游原样（如 `SukiSU_Nova_v3.0.1_35204-arm64-v8a-release.apk`），不改名、不改版本串。五个管理器（SukiSU Nova / FinaSU / BaKaSU / KernelSU / KernelSU-Next）走同一套取包逻辑。

- 取包方式：**完全照上游五个分支的写法，没有第二套逻辑**：
  ```bash
  # 仓库 / workflow 文件 / 产物名，按管理器一一对应（与上游分支原文相同）
  SukiSU Nova → SukiSU-Nova/SukiSU-Nova + build-manager.yml    + Manager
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
- 内核层同理：`curl -LSs "https://raw.githubusercontent.com/<repo>/${KSU_MANAGER_BRANCH}/kernel/setup.sh" | bash -s "$KSU_BUILTIN_BRANCH"`（KernelSU / KernelSU-Next 的 URL 带上游那个 `refs/heads/`），`KSUVER` = 该仓库 `git rev-list --count` + 固定偏移（Nova 30996 / BaKaSU 30700 / 其余 30000）。
- 关于版本：编进内核的 `KSUVER` 和包里 apk 的名字都由各自上游算出来，不再做额外比对（上游怎么做就怎么做）；如果两边不同步，日志里能看到实际取到的包名和 `KSUVER`，自行判断。

### 内核版本串（vermagic）对不上就不开机

内核的 release 串是**整串**参与 vermagic 比对的，不只是 `6.1.141` 这个数字：

```
6.1.141-android14-0-o-g9e10265f1fc42c     ← 原厂（设置 → 关于手机 → 内核版本）
6.1.141-android14-3-o-g0a1b2c3d4e5f6-HuiMiao  ← 自己编的，比上面的多/少了字符
```

后三位 hash、带不带 `-HuiMiao`、随机后缀是几位，**任何一位不同，`vendor_dlkm` 里的 .ko 就全部加载失败**，表现是卡第一屏、闪一下自动重启。实测：一加 Ace 5 `16.0.7.200` 的原厂串是 `6.1.141-android14-0-o-g9e10265f1fc42c`，sublevel 与 OSS 源码一致，问题全在后缀。

两条修法，建议**先用第一条**：

1. **构建时对齐（干净、零风险）**：表单里 `SUFFIX` 直接贴原厂整段，例如
   `android14-0-o-g9e10265f1fc42c`（就是"关于手机 → 内核版本"里 `6.1.141-` 之后的部分）。
   填以 `android` 开头的值时会走**整段模式**，不再拼 `KANDROID_VERSION`，编出来的串与原厂逐字相同。
   **不要**留空（留空会生成随机伪官方后缀，位数和 hash 都不可能跟原厂一样，必炸）。
2. **安装时对齐（兜底）**：`KVER_PATCH=1`（默认）时，AK3 会解出原机内核的整串，与包内 `Image` 的整串比对：
   - 完全一致 → 直接刷；
   - 长度相同、只有 hash 不同 → `magiskboot hexpatch` 把整串（`Linux version` 与 vermagic 两处）等长替换成本机的；
   - 长度不同（例如带 `-HuiMiao`、随机后缀位数不对）→ 无法等长改写，**默认告警后继续刷**（2026-12-22 实测：Ace 5 用与 Stock 不同串的包能正常开机，说明 vendor 模块并不逐字校验 vermagic）；要严格拦截则把 `KVER_STRICT` 设成 `1`，那时会中止不写 boot。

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
- SUSFS：依次尝试 `gki-<KMI>` → `gki-<KMI>-dev` → `gki-<内核版本>`，全都没有就**跳过 SUSFS 继续编译**（新系统常见），不再 `git clone` 一句失败把整条流水线带走。

低版本不受影响：`< 6.1` 仍走向下兼容（不改版本串、`Image.gz`、关 LZ4 升级），5.10/5.15 的 `fix_5.15.legacy`、`unicode_6.1-`、`vfs_statx` 适配全部保留。

### Android 17 与高低版本兼容

**现状（2026-12）**：上游还没有 Android 17 的清单。`OnePlusOSS/kernel_manifest` 目前 13 个分支、74 个机型 xml，最新 revision 是 `_b_16.0.0_*`（6.12）；清单附录仓库只有 10 条 mtk oneplus 分支。所以 17 的源码一放出来，本流水线**不用改代码**就能接。

已做的版本无关化：

| 机制 | 作用 |
|---|---|
| `KERNEL_MM` 数值比较（5.10=510 / 6.12=612 / 6.17=617 / 7.0=700） | 所有「6.12 及以上」的判断都走数值，17 的 6.17 / 7.x 自动命中，不需要再改条件 |
| KMI 推导兜底 | 清单里 `build.config` 没有 `BRANCH=` 时，用 `Makefile` 的 `VERSION/PATCHLEVEL` + 清单 Android 版本拼出 `android17-6.17`，不会因为少一行 BRANCH 就空跑 |
| 功能门控按版本收缩 | BBRv3 / ZRAM 只在 5.10 / 5.15 / 6.1 / 6.6 出现；风驰只在有上游补丁的机型出现；LZ4 只到 6.12（更高版本未验证，自动跳过而不是打补丁硬失败） |
| 低版本兼容 `LEGACY_COMPAT` | 内核 < 6.1 自动开：不改内核版本串、镜像按 `Image.gz` 交包、关 LZ4 升级，避免 `vendor_dlkm` vermagic 不匹配卡开机 |
| 机型表兜底 | 57 台机型的平台 / Android 大版本都在 `tools/device-platforms.tsv`，清单解析失败也能继续；查不到才硬失败 |

给 Android 17 机型刷的时候按这个顺序来：先 `KPM=N/A` + 全部补丁关，确认能开机，再逐项加。

## 六、Root 管理器（五选一：SukiSU Nova / FinaSU / BaKaSU / KernelSU / KernelSU-Next）

`SU_MANAGER` 决定把哪个 Root 管理器的内核层编进内核，一次只能选一个。

| 管理器 | 仓库 | setup.sh 调用方式 | 版本文件 |
|---|---|---|---|
| `SukiSU Nova`（默认） | `SukiSU-Nova/SukiSU-Nova` | `setup.sh <内置分支>` | `kernel/kbuild-config/version.mk` |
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

内核热切换模块和五个管理器都兼容，装在哪个管理器里都能点「执行」。

## 七、内核热切换（HOT_SWITCH）

热切换模块**内置在刷机包里**（`modules/hotswitch.zip`），刷内核时强制安装、不询问、不可跳过，所以**不再单独产出 `_SWITCH_` 模块压缩包**。装好后在管理器模块页面点一下「执行」，就把这次构建的内核写进当前槽位的 `boot` 分区，重启即生效。不用重刷 zip、不用进 recovery、不用连电脑。

**它从哪来**：`HOT_SWITCH=on` 时构建会把内核镜像 + `action.sh` 打成 `modules/hotswitch.zip` 塞进 AK3；刷入阶段用 `ksud module install`（找不到就 `magisk --install-module`）装进去，失败则把 zip 复制到 `/sdcard/Download/` 供你手动装。

**使用步骤**

1. **先刷一次 AK3**（`.zip` 刷机包），boot 分区的 AVB 校验和热切换模块在这一步一起处理好。
2. 刷完进管理器「模块」页面，确认 `hotswitch` 已在列表里（刷入时自动装的）。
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

- 刷另一个版本的刷机包（热切换模块随包自动更新），同样点「执行」；或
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

## 八、Ace 5 风驰内核（移植路径，HMBIRD + sched_ext 并存）

风驰（HMBIRD）只有一个开关：**`SCHED_HMBIRD` 勾上即可**，机型选什么、用哪份补丁由工作流自己判断。

**不再走旧的 scx 直通。** 现在 Ace 5 的移植补丁里同时保留两套调度器：

- **HMBIRD（风驰）** 是真实打进内核的调度类，不再出现「内核里根本没有风驰代码」的情况；
- **sched_ext** 也随补丁重新打开（`CONFIG_SCHED_CLASS_EXT=y`），供设备自带的 `oplus_bsp_sched_ext.ko` / scx 调度器加载使用。

真机实测 `oplus_bsp_sched_ext.ko` 还依赖 9 个内核导出符号（`__scx_ops_enabled`、`task_is_scx`、
`scx_get_md_info`、`non_ext_task`、`hmbird_dir` 和 4 个 `android_vh_*` tracepoint）。
v8 补丁已补齐这些符号，并把 `/proc/hmbird_sched` 的创建从 OGKI 版本门控里放出来。
v9 又补了 `iso_masks`、`ext_module_loaded` 和 5 个 `android_vh_*` hook（4 个 scx hook + `tick_nohz_idle_stop_tick`）；`android_vh_scx_sched_lpm_disallowed_time` 由原厂 `qcom_lpm.ko` 自行导出，内核不重复定义；并在打包阶段用 `tools/patch_crc_targeted.py` 只覆写 4 个与设备模块不一致的 modversions CRC 槽（`__scx_ops_enabled`、`non_ext_task`、`iso_masks`、`ext_module_loaded`），其余模块校验保持原样。
v10 修正 `task_struct` / `struct sched_ext_entity` 的 ABI：`CONFIG_SCHED_CLASS_EXT` 下 task_struct KABI slot 2 必须是 `struct sched_ext_entity *scx`（stock 镜像 BTF 的 `task_struct` 偏移 `0xe18` 就是 `scx`；之前 `sched_prop` 占了这个位置，`oplus_bsp_sched_ext.ko` 的 `sched_ext_init` 会把 `current->scx` 读成 0 并静默跳过 `scx_cpufreq_init`，所以 scx governor 一直不出现）；同时在 `struct sched_ext_entity` 的原有 `sts` 前后补回 stock 的 `sched_prop`、`top_task_prop` 和 `running_at`、`gdsq_idx`、`dsq_sync_ux` 字段（size 264）并改在 `p->scx` 上初始化。`VENDOR_ABI_BYPASS` 仍默认 0，CRC 仍只由 `tools/patch_crc_targeted.py` 定向覆写 4 个槽。
v11 修掉一个只在“v8 放开 proc 门控 + 厂商模块正常加载”后才会暴露的高风险点：`hmbird_shadow_tick_init()` 之前仍被 `get_hmbird_version_type() != HMBIRD_OGKI_VERSION` 拦住，per-CPU hrtimer 没有初始化，但 `/proc/hmbird_sched/scx_shadow_tick_enable` 已经能写。用户态一旦写入 1，`sched_switch_handler()` 会直接对未初始化的 hrtimer 调 `highres_timer_ctrl()`（`hrtimer_start_range_ns` 会解引用空 timer->base），可能直接死机/重启。现在 `hmbird_shadow_tick_init()` 无条件执行 `shadow_tick_timer_init()`，`sched_switch_handler()` 也先检查 `shadow_tick_timer_init_flag`，写 0/1 均安全。这是 ci40 打开王者黑屏重启的首要嫌疑：game_opt 在王者启动时激活的若干路径中，任一处写 `scx_shadow_tick_enable` 都会触发。
v12 补上 HMBIRD 启用切类循环的 RT 任务过滤（对齐风驰 stock 的 `reject_change_to_hmbird` 语义）：此前 `hmbird_ops_enable()` / `__setscheduler_prio()` 会把所有 RT 任务都切进 `hmbird_sched_class`，包括高优先级关键系统 RT 任务；切类时 `hmbird_check_class_changed → switched_from_rt → rt_queue_pull_task → queue_balance_callback` 会把回调挂到 `rq->balance_callback`，而切类循环既不在安全点 drain，也不能在 `hmbird_tasks_lock` 里 drain；下一次 `rq_pin_lock()` 触发 `SCHED_WARN_ON`（arm64 `brk #0x800`），表现为没有 panic 的硬挂/重启。热循环只在 `__setscheduler_prio` 和 enable 循环用 `reject_change_to_hmbird()` 跳过 `prio < MAX_RT_PRIO/2 且 sched_prop 死线级别 < 3` 的任务（与 `is_critical_system_task()` 同一判据）。这和 ci40/ci42 进王者后立刻黑屏重启的时机吻合：若游戏启动时用户态写 `/proc/hmbird_sched/scx_enable=1`，就会在切类循环里立刻触发。
v13 修 ci43 的遗漏：ci43 的 `reject_change_to_hmbird()` 只跳过 `prio < MAX_RT_PRIO/2 且 sched_prop 死线级别 < 3` 的高优先级关键 RT 任务，低优先级 RT 任务（prio >= 50，以及 DL）仍会被切进 `hmbird_sched_class`；而且 `sched_fork()` 在 `task_on_hmbird()` 分支里先于 `rt_prio` 判断，HMBIRD 开启期间新 fork 的 RT 子任务也会直接进 HMBIRD。QEMU 复现（3 个 FIFO 60 忙循环任务 + 写 scx_enable=1）显示 ci43 在 3s 看门狗关 HMBIRD 时触发 `kernel/sched/sched.h:1678 task_rq_lock` 的 `SCHED_WARN_ON(rq->balance_callback …)`（`brk #0x800`）以及 `sched_rt_period_timer` / `update_blocked_averages` 的 WARN，说明仍有 RT 任务发生切类并遗留 `balance_callback`。v13 改动：

- `reject_change_to_hmbird()` 改为拒绝所有 `rt_prio(prio)` 任务（不再看 `sched_prop`）；`is_critical_system_task()` 恢复原判断，不改 HMBIRD DSQ 分流；
- `hmbird_setscheduler_prio()` 的 RT 分支也使用 `reject_change_to_hmbird()`；
- `sched_fork()` 把 `rt_prio()` 判断移到 `task_on_hmbird()` 之前，HMBIRD 开启期间 fork 的 RT 子任务留在 RT 类；`__setscheduler_prio()` 继续使用 `reject_change_to_hmbird()`；
- disable 循环保持不过滤，保证任何已经在 HMBIRD 上的 RT 任务都能切回 RT 类。

QEMU 验证：ci44 在低优先级 RT（FIFO priority 1 / 内核 prio 98）、高优先级 RT（60 / 39）、HMBIRD 使能后再 fork RT 子任务、以及用 sched_setscheduler 把已有任务改为 RT 的组合下，HMBIRD 使能成功（`hmbird enabled finished`）、3s 看门狗 disable 成功（`hmbird disabled finished`）且没有出现任何 WARNING / balance_callback；ci42/ci43 在相同 RT 场景会出现上述 WARN。本地日志：`D:\dsh\tmp\qemu_hmbird_rt_ci44.log`、`D:\dsh\tmp\qemu_hmbird_rt2_ci44.log`，未进仓库。尚未在真机上验证。v14（ci45）只修工作流，内核补丁与 ci44 相同：`Extract Manifest Info` 在 revision 解析不到版本时，`set -e` 会让 `ANDROID_VERSION=$(... | grep -oP ...)` 直接退出，根本走不到后面的本地机型表兜底；现在给该 grep 补 `|| true`，并把 manifest XML/README 的下载改为 `curl -fsSL --retry 3`，下载失败会换下一个候选分支/仓库而不是拿空文件继续解析。

v15（ci46）继续修 `Extract Manifest Info`：ci45 那轮在拉分支后做 raw 探测时被断连/限流，所有分支都失败，最后 `check_repo` 返回 1 又被 `set -e` 直接终止，日志停在“尝试拉取 … 分支列表”三行。v15 改为直接 `git clone --mirror` 清单仓库后本地 `git show` 取 XML/README（不再依赖 raw.githubusercontent.com），`git ls-remote` 加三次重试和 GitHub API 分支列表兜底，最后一个 `check_repo` 加 `|| true`，失败时会明确打印 `❌ 无法在任何仓库中找到 …`。内核补丁与 ci44 相同。
刷入内核后先确认模块能加载：

```bash
su -c 'insmod /vendor_dlkm/lib/modules/oplus_bsp_sched_ext.ko'
dmesg | grep -iE 'sched_ext|hmbird|oplus_bsp_sched_ext|Unknown symbol' | tail -30
ls /proc/hmbird_sched
```

两套调度类共用策略号 7，但运行时**互斥**：同一时间只能启用一套，其中一套处于启用/切换状态时，另一套启用会返回 `-EBUSY`。切换前先关掉当前那套。

### 构建开关（新 main 合入）

| 变量 | 默认 | 说明 |
|---|---|---|
| `vars.HMBIRD_ENABLE` | `1` | 设 `0` 时风驰补丁保留，但把 `CONFIG_HMBIRD_SCHED` 关掉做对照构建 |
| `vars.VENDOR_ABI_BYPASS` | `0` | 默认 `0`（ci38 实测可开机基线）：保持严格校验，改由 `Patch Vendor Module CRC Slots` 只修已知的 4 个 CRC 槽；设 `1` 时 `check_version()` 放行厂商模块 `__versions` CRC |
| `vars.VENDOR_EXT_MODULE` | `keep` | 设 `remove` 时刷入包会移除 `oplus_bsp_sched_ext.ko`；要用 scx 调度器请保持 `keep` |

| 你选的机型 | 风驰来源 | 产物标记 |
|---|---|---|
| `oneplus_ace5_b`（骁龙 8 Gen 3 / sm8650） | 仓库内 `patches/fengchi/oneplus_ace5_b.patch`（按 6.1.141 手工移植，基线 `fengchi_oneplus_13_global`，同时包含 HMBIRD + sched_ext）；没有该文件时构建直接停止，不再 fuzz | `_FENGCHI_PORT` |
| `oneplus_ace5_pro_b` 等上游有补丁的机型 | 上游 `SCHED_PATCH` 对应分支原版补丁 | `_FENGCHI` |
| 其他机型 | 上游没有补丁，**不显示风驰、也不执行** | — |

移植补丁必须「零 reject」：`patch -p1 -F 0` 打完后若有 `.rej` 直接 `exit 14`，不会产出半残内核。
当前 `oneplus_ace5_b.patch` 在干净 6.1.141 源码上是 `-F 0`、0 reject（详见 `tools/fengchi-port-report.md`）。

刷完在设备上验证两套调度（`uag`/`schedulit` 那些是 cpufreq 调速器，跟 scx/风驰不是一回事，别拿它们判断）：

```bash
su -c 'mount -t debugfs none /sys/kernel/debug 2>/dev/null; ls /sys/kernel/debug/sched'  # 应同时有 ext 和 hmbird
su -c 'lsmod | grep -E "sched_ext|sched_walt"'
su -c 'insmod /vendor_dlkm/lib/modules/oplus_bsp_sched_ext.ko'
dmesg | grep -iE "hmbird|sched_ext|duplicate symbol|Unknown symbol" | tail -30
cat /proc/kallsyms | grep -c hmbird                    # 内核里有没有 hmbird 符号
```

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
  2. 没有的话，构建直接报错停止并提示补上该文件；不再自动拉上游补丁做 fuzz。
  3. 补丁应用后**留有任何 `.rej` 就立即停止**，并列出 `.rej` 文件路径，绝不产出半残内核。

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

---

制作人：HuiMiao / 灰渺　QQ 频道：HX00000OvO　TG 频道：@OnePlusXingQiu（需代理）
