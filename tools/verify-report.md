# 全机型 / 全功能验证报告

生成时间：2026-12-24 22:04:40

- 通过：101 项
- 失败：0 项

## 覆盖范围

| 项 | 内容 |
|---|---|
| 工作流结构 | 输入数量与默认值、步骤完整性、cleanup 名字档 |
| 脚本语法 | 每段 run 脚本 bash -n |
| 机型决策 | 57 机型 × 6 种 KMI 兼容守卫（含 Android 17 / 6.17） |
| 功能开关 | 10 个功能的 SUP_* 输出 |
| 风驰模式 | Ace 5：固定使用仓内移植补丁（HMBIRD + sched_ext 并存）/ Ace 5 Pro 原版 / 无补丁机型不显示 |
| 风驰兼容 | 设备模块 oplus_bsp_sched_ext.ko 的 v8/v9/v10 导出符号、tracepoint/hook、modversions CRC 定向修正、task_struct/scx_entity ABI 对齐 |
| 兼容层 | HMBIRD_ENABLE 对照构建、VENDOR_ABI_BYPASS CRC 放行、VENDOR_EXT_MODULE 原厂模块移除开关 |
| SUSFS 内核支持 | KSU 内置分支检出兜底（SukiSU Nova builtin-new；镜像缺分支时从官方仓库补拉） |
| Root 管理器 | SukiSU Nova / FinaSU / BaKaSU 集成参数 + 兜底路径 |
| 热切换 | 模块打包 e2e + action.sh 三种场景 |
| 管理器取包 | 完全上游写法：workflow 文件 + 精确产物名 + 上游原文提示（无自定义兜底） |
| 包内内容 | 上传前剔除 LICENSE / README，刷机包不带协议文件 |
| cleanup | 名字填错 / 填对两条路径 |

## 失败项

无。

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

> 说明：本报告是流程逻辑层与脚本层的验证，不包含内核真实编译（每台机型需 40–90 分钟、数十 GB 源码与上游仓库访问）。
