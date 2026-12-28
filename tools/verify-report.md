# 全机型 / 全功能验证报告

生成时间：2026-12-28 21:35:06

- 通过：148 项
- 失败：132 项

## 覆盖范围

| 项 | 内容 |
|---|---|
| 工作流结构 | 输入数量与默认值、步骤完整性、cleanup 名字档 |
| 脚本语法 | 每段 run 脚本 bash -n |
| 机型决策 | 59 机型 × 6 种 KMI 兼容守卫（含 Android 17 / 6.17） |
| 功能开关 | 10 个功能的 SUP_* 输出 |
| 风驰模式 | Ace 5：有 sched_ext 走 scx 直通（不打补丁），否则回落移植 / Ace 5 Pro 原版 / 无补丁机型不显示 |
| Root 管理器 | SukiSU Nova / FinaSU / BaKaSU 集成参数 + 兜底路径 |
| 管理器取包 | 完全上游写法：workflow 文件 + 精确产物名 + 上游原文提示（无自定义兜底） |
| 包内内容 | 上传前剔除 LICENSE / README，刷机包不带协议文件 |
| cleanup | 名字填错 / 填对两条路径 |

## 失败项

- 多选机型矩阵检查未通过
- SUSFS 分支解析有 KMI 命中错误
- 风驰不应支持却显示：oneplus_ace5_b @ android12-5.10
- 风驰不应支持却显示：oneplus_ace5_pro_b @ android12-5.10
- 风驰不应支持却显示：oneplus_13_b @ android12-5.10
- 风驰不应支持却显示：oneplus_13t_b @ android12-5.10
- 风驰不应支持却显示：oneplus_13s_b @ android12-5.10
- 风驰不应支持却显示：oneplus_pad_2_pro_b @ android12-5.10
- 风驰不应支持却显示：oneplus_pad_3_b @ android12-5.10
- 风驰不应支持却显示：oneplus_ace5_ultra_b @ android12-5.10
- 风驰不应支持却显示：oneplus_pad2_mt6991_b @ android12-5.10
- 风驰不应支持却显示：oneplus_ace_6 @ android12-5.10
- 风驰不应支持却显示：oneplus_turbo_6 @ android12-5.10
- 风驰不应支持却显示：oneplus_nord_6 @ android12-5.10
- 风驰不应支持却显示：oneplus_ace5_b @ android13-5.15
- 风驰不应支持却显示：oneplus_ace5_pro_b @ android13-5.15
- 风驰不应支持却显示：oneplus_13_b @ android13-5.15
- 风驰不应支持却显示：oneplus_13t_b @ android13-5.15
- 风驰不应支持却显示：oneplus_13s_b @ android13-5.15
- 风驰不应支持却显示：oneplus_pad_2_pro_b @ android13-5.15
- 风驰不应支持却显示：oneplus_pad_3_b @ android13-5.15
- 风驰不应支持却显示：oneplus_ace5_ultra_b @ android13-5.15
- 风驰不应支持却显示：oneplus_pad2_mt6991_b @ android13-5.15
- 风驰不应支持却显示：oneplus_ace_6 @ android13-5.15
- 风驰不应支持却显示：oneplus_turbo_6 @ android13-5.15
- 风驰不应支持却显示：oneplus_nord_6 @ android13-5.15
- 风驰不应支持却显示：oneplus_ace5_b @ android14-6.1
- 风驰不应支持却显示：oneplus_ace5_pro_b @ android14-6.1
- 风驰不应支持却显示：oneplus_13_b @ android14-6.1
- 风驰不应支持却显示：oneplus_13t_b @ android14-6.1
- 风驰不应支持却显示：oneplus_13s_b @ android14-6.1
- 风驰不应支持却显示：oneplus_pad_2_pro_b @ android14-6.1
- 风驰不应支持却显示：oneplus_pad_3_b @ android14-6.1
- 风驰不应支持却显示：oneplus_ace5_ultra_b @ android14-6.1
- 风驰不应支持却显示：oneplus_pad2_mt6991_b @ android14-6.1
- 风驰不应支持却显示：oneplus_ace_6 @ android14-6.1
- 风驰不应支持却显示：oneplus_turbo_6 @ android14-6.1
- 风驰不应支持却显示：oneplus_nord_6 @ android14-6.1
- 风驰不应支持却显示：oneplus_ace5_b @ android15-6.6
- 风驰不应支持却显示：oneplus_ace5_pro_b @ android15-6.6
- 风驰不应支持却显示：oneplus_13_b @ android15-6.6
- 风驰不应支持却显示：oneplus_13t_b @ android15-6.6
- 风驰不应支持却显示：oneplus_13s_b @ android15-6.6
- 风驰不应支持却显示：oneplus_pad_2_pro_b @ android15-6.6
- 风驰不应支持却显示：oneplus_pad_3_b @ android15-6.6
- 风驰不应支持却显示：oneplus_ace5_ultra_b @ android15-6.6
- 风驰不应支持却显示：oneplus_pad2_mt6991_b @ android15-6.6
- 风驰不应支持却显示：oneplus_ace_6 @ android15-6.6
- 风驰不应支持却显示：oneplus_turbo_6 @ android15-6.6
- 风驰不应支持却显示：oneplus_nord_6 @ android15-6.6
- 风驰不应支持却显示：oneplus_ace5_b @ android16-6.12
- 风驰不应支持却显示：oneplus_ace5_pro_b @ android16-6.12
- 风驰不应支持却显示：oneplus_13_b @ android16-6.12
- 风驰不应支持却显示：oneplus_13t_b @ android16-6.12
- 风驰不应支持却显示：oneplus_13s_b @ android16-6.12
- 风驰不应支持却显示：oneplus_pad_2_pro_b @ android16-6.12
- 风驰不应支持却显示：oneplus_pad_3_b @ android16-6.12
- 风驰不应支持却显示：oneplus_ace5_ultra_b @ android16-6.12
- 风驰不应支持却显示：oneplus_pad2_mt6991_b @ android16-6.12
- 风驰不应支持却显示：oneplus_ace_6 @ android16-6.12
- 风驰不应支持却显示：oneplus_turbo_6 @ android16-6.12
- 风驰不应支持却显示：oneplus_nord_6 @ android16-6.12
- 风驰不应支持却显示：oneplus_ace5_b @ android17-6.17
- 风驰不应支持却显示：oneplus_ace5_pro_b @ android17-6.17
- 风驰不应支持却显示：oneplus_13_b @ android17-6.17
- 风驰不应支持却显示：oneplus_13t_b @ android17-6.17
- 风驰不应支持却显示：oneplus_13s_b @ android17-6.17
- 风驰不应支持却显示：oneplus_pad_2_pro_b @ android17-6.17
- 风驰不应支持却显示：oneplus_pad_3_b @ android17-6.17
- 风驰不应支持却显示：oneplus_ace5_ultra_b @ android17-6.17
- 风驰不应支持却显示：oneplus_pad2_mt6991_b @ android17-6.17
- 风驰不应支持却显示：oneplus_ace_6 @ android17-6.17
- 风驰不应支持却显示：oneplus_turbo_6 @ android17-6.17
- 风驰不应支持却显示：oneplus_nord_6 @ android17-6.17
- Ace 5 仍在走补丁路径（rc=0）
- Apply SCHED_HMBIRD 门控被削弱
- 兼容层仍只看 HMBIRD_ENABLE（Ace 5 会缺符号壳）
- 兼容层缺重复定义双保险
- Ace 5 没写 SCHED_MODE=stock
- 命名重复了
- build.yml 缺少风驰模式开关片段：HMBIRD_MODE: "${{ vars.HMBIRD_MODE
- build.yml 缺少风驰模式开关片段：HMODE="${HMBIRD_MODE:-auto}"
- build.yml 缺少风驰模式开关片段：patch) HF=1; PORT_FILE=1;;
- build.yml 缺少风驰模式开关片段：STOCK_SCHED=1;;
- build.yml 缺少风驰模式开关片段：HMBIRD_MODE=patch 要求内核内置风驰
- build.yml 缺少极速编译门控片段：sup FAST "$F"
- build.yml 缺少极速编译门控片段：FAST_BUILD_OK=$F
- build.yml 缺少极速编译门控片段：env.FAST_BUILD_OK != '0'
- build.yml 缺少极速编译门控片段：env.FAST_BUILD_OK == '0'
- build.yml 缺少极速编译门控片段：FAST_ON:
- build.yml 缺少极速编译门控片段：FB_REASON="6.12 起只有 Kleaf/bazel 构建，make 快编译不可用"
- issue 模板还写着「天玑机型自动跳过」
- 提示文案还写着天玑不用极速编译
- 轻编译被跳过时官方构建脚本没接上（条件没加 env.FAST_BUILD_OK == '0'）
- 这些文件仍带上游名且未署名： ./docs/fengchi-truth.md ./patches/fengchi/DEPRECATED.md
- 面向 Android 17 的通用化不完整（见上方 ERROR）
- 同长改写失败 (rc=0)
- 严格模式下没拦住 (rc=0)
- build.yml 没引用接口补丁
- 缺 HMBIRD_IFACE_APPLIED 接线
- 缺 HMBIRD_IFACE 开关
- VENDOR_EXT_MODULE 默认值不对（应为 remove）
- 缺风驰取证步骤（只能靠开关猜，危险）
- 模块移除守卫没改成取证结果
- 模块移除条件没挂到步骤上
- 缺少 VENDOR_EXT_ABI 开关
- 构建里仍留着已失效的对照分支
- CRC 定向步骤失败会中断构建
- CRC 步骤没有全量→定向的回落链
- 没强制 modversions 三项，原厂模块会拒载
- 没关 MODULE_SIG_FORCE / TRIM_UNUSED_KSYMS
- build.yml 没把本内核版本传给脚本
- Vendor Module ABI Preflight 里没跑 abi-diff.py
- 缺 Module Vermagic Policy 步骤
- vermagic 步骤内容不全
- 缺 Vendor Module ABI Preflight 步骤
- KPM 没走 kptools 直打
- KPM 缺参数互备重试
- KPM 没校验 kpimg 体积
- KPM 没校验产物魔数
- KPM 失败路径会中断构建
- Image.gz 没跟着重压（会刷到旧图）
- 兼容层门控不是按取证结果（重复定义或漏补壳）
- CI 缺符号对齐步骤
- 符号对齐步骤没有按机型取基准
- 构建流程没接风驰加固
- Harden HMBIRD 没调用加固脚本
- 加固开关没暴露成仓库变量
- 加固没有按取证结果门控
- MSM_SCHED_PROP 默认值没改成 0
- 构建流程没接 ABI 对齐
- ABI_ALIGN 没暴露为变量

## 机型 × 风驰 支持矩阵（数据来自 OnePlusOSS 与上游清单仓库的真实分支）

| 机型 | 芯片 | Android | 风驰 |
|---|---|---|---|
| oneplus_nord_n30_se_5g_v | mt6833 | 15 | — |
| oneplus_10r_v | mt6895 | 15 | — |
| oneplus_nord_3_b | mt6983 | 16 | — |
| oneplus_ace_v | mt6895 | 15 | — |
| oneplus_ace_race_v | mt6895 | 15 | — |
| oneplus_10_pro_b | sm8450 | 16 | — |
| oneplus_10t_v | sm8475 | 15 | — |
| oneplus_11r_b | sm8475 | 16 | — |
| oneplus_ace2_b | sm8475 | 16 | — |
| oneplus_pad_lite_b | mt6789 | 16 | — |
| oneplus_pad_mt6983_b | mt6983 | 16 | — |
| oneplus_ace_2v_b | mt6983 | 16 | — |
| oneplus_ace_pro_v | sm8475 | 15 | — |
| oneplus_11_b | sm8550 | 16 | — |
| oneplus_12r_b | sm8550 | 16 | — |
| oneplus_ace2_pro_b | sm8550 | 16 | — |
| oneplus_ace3_b | sm8550 | 16 | — |
| oneplus_open_b | sm8550 | 16 | — |
| oneplus_nord_ce4_b | sm7550 | 16 | — |
| oneplus_n6_b | mt6835 | 16 | — |
| oneplus_n6x_b | mt6835 | 16 | — |
| oneplus_12_b | sm8650 | 16 | — |
| oneplus_pad_go_2_b | mt6878 | 16 | — |
| oneplus_turbo_6x_b | mt6878 | 16 | — |
| oneplus_nord_ce4_lite_5g_b | sm6375 | 16 | — |
| oneplus_nord_ce6 | sm7635 | 16 | — |
| oneplus_nord_ce6_lite_b | mt6878 | 16 | — |
| oneplus_turbo_6v | sm7635 | 16 | — |
| oneplus_nord_4_b | sm7675 | 16 | — |
| oneplus_ace_3v_b | sm7675 | 16 | — |
| oneplus_pad_mt6897_b | mt6897 | 16 | — |
| oneplus_13r_b | sm8650 | 16 | — |
| oneplus_ace3_pro_b | sm8650 | 16 | — |
| oneplus_ace5_b | sm8650 | 16 | ✅ |
| oneplus_pad_pro_b | sm8650 | 16 | — |
| oneplus_pad2_b | sm8650 | 16 | — |
| oneplus_nord_ce5_b | mt6897 | 16 | — |
| oneplus_nord_5_b | sm8635 | 16 | — |
| oneplus_ace5_pro_b | sm8750 | 16 | ✅ |
| oneplus_13_b | sm8750 | 16 | ✅ |
| oneplus_13t_b | sm8750 | 16 | ✅ |
| oneplus_13s_b | sm8750 | 16 | ✅ |
| oneplus_pad_2_pro_b | sm8750 | 16 | ✅ |
| oneplus_pad_3_b | sm8750 | 16 | ✅ |
| oneplus_ace5_race_b | mt6989 | 16 | — |
| oneplus_ace5_ultra_b | mt6991 | 16 | ✅ |
| oneplus_pad2_mt6991_b | mt6991 | 16 | ✅ |
| oneplus_ace_6 | sm8750 | 16 | ✅ |
| oneplus_turbo_6 | sm8735 | 16 | ✅ |
| oneplus_nord_6 | sm8735 | 16 | ✅ |
| oneplus_ace_6t | sm8845 | 16 | — |
| oneplus_15r | sm8845 | 16 | — |
| oneplus_15 | sm8850 | 16 | — |
| oneplus_15t | sm8850 | 16 | — |
| oneplus_pad_3_pro | sm8850 | 16 | — |
| oneplus_pad_4 | sm8850 | 16 | — |
| oneplus_ace6_ultra | mt6993 | 16 | — |
| oneplus_16 | sm8975 | 17 | — |
| oneplus_16_aosp | sm8975 | 17 | — |

> 说明：本报告是流程逻辑层与脚本层的验证，不包含内核真实编译（每台机型需 40–90 分钟、数十 GB 源码与上游仓库访问）。
