# 文件说明

| 路径 | 作用 | 失败行为 |
| :--- | :--- | :--- |
| `.github/workflows/build.yml` | 构建入口，输入项都在这里 | 任何步骤失败即中止，不产出 zip |
| `.github/workflows/cleanup.yml` | 清理运行记录 / ccache | 不影响构建 |
| `lib/common.sh` | 日志、版本解析、随机后缀 | 被 source，缺失即脚本报错 |
| `scripts/disk_clean.sh` | 释放 Runner 磁盘 | 失败继续 |
| `scripts/repo_sync.sh` | 克隆源码 + 复用树内 clang（没有才下载 AOSP clang） | 源码失败即中止；clang 失败回退系统 gcc |
| `scripts/apply_patches.sh` | Root 层、SUSFS、配置片段 | 单项失败只警告并跳过 |
| `scripts/build.sh` | 编译、合并片段、归一化 `Image.gz` | 无镜像产物即中止 |
| `scripts/pack_ak3.sh` | AK3 打包，含刷入界面文本 | 模板下载失败即中止 |
| `configs/` | 可选机型配置片段 | 不存在即跳过 |

## 环境变量传递

`repo_sync.sh` → `build.sh` / `apply_patches.sh` → `pack_ak3.sh` 之间通过 `GITHUB_ENV` 传递：

`KROOT`、`KERNEL_VERSION`、`KERNEL_MM`、`ANDROID_VER`、`CLANG_DIR`、`DEVICE`、`CONFIG_FRAGMENT`、`SU_OK`、`SUSFS_OK`、`ARTIFACT_DIR`

日志与产物统一落在 `$GITHUB_WORKSPACE/out/`（`build.log` / `build.fast.log` / `build.oplus.log` / `artifact/`），工作流的诊断与留档步骤都读这里。

本地串行调试时可直接 `export` 这些变量后单独运行某个脚本。
