# 上游项目与署名

本仓库是 **HuiMiao / 灰渺** 对下列开源项目的改造版（改品牌、改文案、加功能门控与自动化），
**核心构建逻辑、刷机模板、内核补丁均来自下列项目，版权归原作者所有**。

仓库里所有上游账号名只出现在两个地方：本文件、以及 `.github/workflows/build.yml` 的
`jobs.build.env` 里集中声明的依赖地址（`UP_SRC_*`）。除此之外，产物名、刷入界面、
表单、日志、文档中不再出现上游署名。

## 构建与刷机依赖

| 项目 | 版权 / 作者 | 本仓库用途 | 许可 |
|---|---|---|---|
| Action-Build | Numbersf-Action.Build | 构建脚本、defconfig 工具、补丁集合（复刻源） | 见 `LICENSE`（保留原版权声明） |
| AnyKernel3 | 原作者 osm0sis @ xda-developers（本分支另经上游维护，含 KernelSU + SUSFS 改造） | `anykernel.sh`、`magiskboot`、刷入流程、SUSFS 模块安装 | 随包，见其仓库 |
| SCHED_PATCH | Numbersf | 风驰（HMBIRD）驱动补丁，`mt6991` / `sm8735` / `sm8750` 三分支 | 随包 |
| lz4_oplus | Numbersf | LZ4 升级脚本 | 随包 |
| Kernel_Manifest_Appendix / kernel_manifest | Numbersf | OnePlusOSS 未收录机型的清单与分支 | 随包 |

## 内核侧项目

| 项目 | 说明 |
|---|---|
| SukiSU Nova / SukiSU_patch | Root 方案与 SUSFS / ZRAM / KPM 补丁集 |
| FinaSU、BaKaSU、KernelSU、KernelSU-Next | 其他 Root 管理器（可选） |
| SUSFS (sidex15/ksu_module_susfs) | 内核态隐藏模块 |
| BBRv3、ntsync、HMBIRD 风驰驱动、DroidSpaces、Re-Kernel、NoMount | 各自作者的内核补丁 |
| KPM / KPN（KernelPatch、kptools） | 内核模块修补工具链 |

## 关于 `LICENSE`

`LICENSE` 是上游 Action-Build 的原始许可文本，**版权行保留原样**（这是许可要求，不是遗漏）。
产物（AK3 刷机包）内已删除原作者署名行，仅在本文件保留署名。

本仓库的改造部分（工作流重构、品牌化、功能门控、矩阵构建、自检脚本等）由 HuiMiao / 灰渺 维护。

商业使用、二次分发请遵守上游各项许可；内核补丁与驱动请遵守其各自仓库的许可与声明。
