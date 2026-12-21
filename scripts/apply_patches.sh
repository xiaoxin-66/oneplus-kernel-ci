#!/bin/bash
set -e
source "$(dirname "$0")/../lib/common.sh"

ARG_DEVICE="$(norm_device "${1:-}")"
SU="$(norm_su "${2:-SukiSU}")"
SU_BRANCH="${3:-main}"
ENABLE_SUSFS="$(norm_bool "${4:-自动}")"
ENABLE_ZRAM="$(norm_bool "${5:-关闭}")"
[ -n "$ARG_DEVICE" ] || warn "未传入机型参数，机型配置片段将被跳过"

KROOT="${KROOT:?KROOT 未设置，请先运行 repo_sync.sh}"
cd "$KROOT"
VER="${KERNEL_VERSION:-$(kernel_version .)}"
MM="$(kernel_mm "$VER")"

CONFIG_FRAGMENT="$(mktemp)"
: > "$CONFIG_FRAGMENT"
add_cfg() { grep -qxF "$1" "$CONFIG_FRAGMENT" 2>/dev/null || echo "$1" >> "$CONFIG_FRAGMENT"; }

# ---------- 1. Root 管理器内核层 ----------
SU_OK=0
if [ "$SU" != "None" ]; then
  case "$SU" in
    SukiSU)        SURL="https://raw.githubusercontent.com/SukiSU-Ultra/SukiSU-Ultra/${SU_BRANCH}/kernel/setup.sh";;
    KernelSU)      SURL="https://raw.githubusercontent.com/tiann/KernelSU/${SU_BRANCH}/kernel/setup.sh";;
    KernelSU-Next) SURL="https://raw.githubusercontent.com/KernelSU-Next/KernelSU-Next/${SU_BRANCH}/kernel/setup.sh";;
    *)             SURL="";;
  esac
  if [ -n "$SURL" ]; then
    info "集成 $SU 内核层"
    if curl -fsSL "$SURL" -o /tmp/ksu_setup.sh; then
      if bash /tmp/ksu_setup.sh "$SU_BRANCH"; then
        SU_OK=1
        add_cfg "CONFIG_KSU=y"
        info "$SU 内核层集成成功"
      else
        warn "$SU setup.sh 执行失败，已跳过(内核仍可正常构建与开机)"
      fi
    else
      warn "无法下载 $SU setup.sh，已跳过"
    fi
  fi
  if [ "$SU_OK" != "1" ]; then
    warn "setup.sh 方案失败，尝试 GitHub 官方源兜底集成"
    case "$SU" in
      SukiSU)        FB_LIST="https://github.com/SukiSU-Ultra/SukiSU-Ultra";;
      KernelSU)      FB_LIST="https://github.com/tiann/KernelSU";;
      KernelSU-Next) FB_LIST="https://github.com/KernelSU-Next/KernelSU-Next";;
      *)             FB_LIST="";;
    esac
    if [ -n "$FB_LIST" ]; then
      if ksu_manual_integrate "$FB_LIST" "$SU_BRANCH" "$KROOT"; then
        SU_OK=1
        add_cfg "CONFIG_KSU=y"
        info "$SU 内核层兜底集成成功"
      fi
    fi
  fi
  if [ "$SU_OK" != "1" ]; then
    warn "Root 管理器未集成，产物为纯净内核(刷入界面会如实显示)"
  fi
fi

# ---------- 2. SUSFS(版本必须匹配,否则跳过) ----------
SUSFS_OK=0
if [ "$ENABLE_SUSFS" = "true" ] && [ "$SU_OK" = "1" ]; then
  info "尝试集成 SUSFS(内核 $VER)"
  SUSFS_TMP="$(mktemp -d)"
  if git clone --depth 1 https://gitlab.com/simonpunk/susfs4ksu.git "$SUSFS_TMP/susfs4ksu" 2>/dev/null; then
    PATCH_DIR=""
    # 目录形如 kernel-patches/GKI-android13-5.15 / GKI-android14-6.1 ...
    for cand in "$SUSFS_TMP/susfs4ksu/kernel-patches"/*"$MM"*; do
      [ -d "$cand" ] && PATCH_DIR="$cand"
    done
    if [ -n "$PATCH_DIR" ]; then
      info "匹配到 SUSFS 补丁目录: $(basename "$PATCH_DIR")"
      APPLIED=0
      while IFS= read -r p; do
        if patch -p1 --forward --dry-run < "$p" >/dev/null 2>&1; then
          patch -p1 --forward < "$p" >/dev/null || warn "补丁应用失败: $(basename "$p")"
          APPLIED=$((APPLIED+1))
        fi
      done < <(find "$PATCH_DIR" -name '*.patch' | sort)
      if [ "$APPLIED" -gt 0 ]; then
        SUSFS_OK=1
        add_cfg "CONFIG_KSU_SUSFS=y"
        info "SUSFS 已应用 $APPLIED 个补丁"
      else
        warn "SUSFS 补丁与当前源码不匹配，未应用任何补丁"
      fi
    else
      warn "susfs4ksu 无 $MM 对应补丁目录，跳过 SUSFS"
    fi
  else
    warn "无法获取 susfs4ksu，跳过 SUSFS"
  fi
  rm -rf "$SUSFS_TMP"
fi

# ---------- 3. config 片段 ----------
if [ "$ENABLE_ZRAM" = "true" ]; then
  minor=$(echo "$MM" | cut -d. -f2)
  if [ "$minor" = "10" ]; then
    warn "5.10 不支持该 ZRAM 压缩算法，跳过"
  else
    add_cfg "CONFIG_ZRAM=y"
    add_cfg "CONFIG_ZRAM_LZ4_COMPRESS=y"
    info "已追加 ZRAM 配置"
  fi
fi

# 机型附加片段(仅追加该源树已定义的符号,不引入未知符号)
DEVCFG="configs/$(echo "$ARG_DEVICE" | tr '[:upper:]' '[:lower:]')_fragment.config"
if [ -f "$DEVCFG" ]; then
  info "合并机型片段: $DEVCFG"
  cat "$DEVCFG" >> "$CONFIG_FRAGMENT"
fi

FRAG_OUT="$KROOT/arch/arm64/configs/ci_fragment.config"
cat "$CONFIG_FRAGMENT" > "$FRAG_OUT"
put_env CONFIG_FRAGMENT "$FRAG_OUT"
put_env DEVICE "$ARG_DEVICE"
put_env SU_OK "$SU_OK"
put_env SUSFS_OK "$SUSFS_OK"
info "碎片配置写出: $FRAG_OUT"
cat "$FRAG_OUT"
