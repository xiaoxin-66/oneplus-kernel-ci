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
5. 构建完成后进入该次运行页面底部 **Artifacts**，下载 `AK3` 刷机包（开了 ZRAM 会多一个 ZRAM 模块包）。

> 只有你自己仓库的 Actions 才会跑你的构建，产物也只在你自己的 Artifacts 里，不会上传到别处。

---

## 二、参数说明

`Run workflow` 表单共 23 个输入，全部有默认值，熟悉后按需改。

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
pic/                   # 说明图片
```

---

## 五、注意事项

**表单最多 25 个输入。** GitHub 对 `workflow_dispatch` 的输入数量有硬上限 25，超过整个工作流会判为无效、连 job 都不会启动。当前用 23 个，后续加功能时不要再加新输入，合并进现有参数里。

**Actions 权限要开写。** 仓库 `Settings → Actions → General → Workflow permissions` 选 **Read and write**，否则产物上传和发版会失败。

**`ZRAM.zip` 必须提交进仓库。** 如果 `.gitignore` 里有 `*.zip`，这个包会被忽略，开了 ZRAM 会报找不到源码包。

**清理缓存的工作流要填显示名。** `cleanup.yml` 的 `workflow_name` 输入按工作流显示名匹配，这里要填 `Kernel Build Action`。

**极速构建失败是正常的兜底路径。** 极速构建（树内 clang + ccache）在部分老内核上会失败，流程会自动回落到官方脚本重编，日志里看到 `Fallback to Build Kernel` 成功即可。

**卡开机怎么办。** 刷入前务必备份原厂 `boot`（或 `init_boot`），异常时回刷原厂镜像即可恢复。首次开机时间会明显变长，这是正常的。

---

## 六、免责声明与致谢

本项目基于 MIT 许可的上游实现（`Numbersf/Action-Build`）完整复刻并改造：工作流改名 `build.yml`、显示名 `Kernel Build Action`、刷入文案与管理器标识换成 HuiMiao 品牌，核心构建逻辑未改。

涉及的上游项目与作者（按项目名记录，不附外链）：SukiSU Nova、SUSFS、KernelSU / KernelSU-Next、AnyKernel3、BBRv3、ntsync、HMBIRD 风驰驱动、DroidSpaces、Re-Kernel、NoMount、ZRAM 附加模块、KPM / KPN 工具。

内核构建与刷机存在风险，请自行备份、自行承担后果。构建产物仅供个人学习与自用，请遵守你所在地区法律法规与设备保修条款。

---

制作人：HuiMiao / 灰渺　QQ 频道：HX00000OvO　TG 频道：@OnePlusXingQiu（需代理）
