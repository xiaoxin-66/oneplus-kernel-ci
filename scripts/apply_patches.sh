#!/bin/bash
# 内核层集成：Root 管理器 / SUSFS / 各类增强开关
# 设计原则：每个增强项"能做就做、做不了就明确跳过"，绝不写入半截补丁导致编译失败或无法开机
set -e
source "$(dirname "$0")/../lib/common.sh"

ARG_DEVICE="$(norm_device "${1:-}")"
SU="$(norm_su "${2:-SukiSU}")"
SU_BRANCH="${3:-main}"
ENABLE_SUSFS="$(norm_bool "${4:-自动}")"
ENABLE_ZRAM="$(norm_bool "${5:-关闭}")"
[ -n "$ARG_DEVICE" ] || warn "未传入机型参数，机型配置片段将被跳过"

ZRAM_ALGO="${ZRAM_ALGO:-lz4kd}"
ZRAM_SIZE="${ZRAM_SIZE:-8589934592}"
SUSFS_CI="${SUSFS_CI:-N/A}"
SUSFS_META="${SUSFS_META:--1}"
SUSFS_DEV="$(norm_bool "${SUSFS_DEV:-关闭}")"
KPM_MODE="$(printf '%s' "${KPM_MODE:-KPM}" | tr 'A-Z' 'a-z')"   # 统一小写，避免 KPN 永远匹配不上
KSU_VER_TAG="${KSU_VER_TAG:-HuiMiao}"
KSU_BUILTIN_BRANCH="${KSU_BUILTIN_BRANCH:-builtin-new}"
CI_BBG="$(norm_bool "${CI_BBG:-开启}")"
CI_NETFILTER="$(norm_bool "${CI_NETFILTER:-开启}")"
CI_CCM="$(norm_bool "${CI_CCM:-开启}")"
CI_LZ4="$(norm_bool "${CI_LZ4:-关闭}")"
CI_NOMOUNT="$(norm_bool "${CI_NOMOUNT:-关闭}")"
CI_UNICODE="$(norm_bool "${CI_UNICODE:-关闭}")"
CI_HMBIRD="$(norm_bool "${CI_HMBIRD:-关闭}")"
CI_DROIDSPACES="$(norm_bool "${CI_DROIDSPACES:-关闭}")"
CI_REKERNEL="$(norm_bool "${CI_REKERNEL:-关闭}")"

KROOT="${KROOT:?KROOT 未设置，请先运行 repo_sync.sh}"
cd "$KROOT"
VER="${KERNEL_VERSION:-$(kernel_version .)}"
MM="$(kernel_mm "$VER")"

CONFIG_FRAGMENT="$(mktemp)"
: > "$CONFIG_FRAGMENT"
add_cfg() { grep -qxF "$1" "$CONFIG_FRAGMENT" 2>/dev/null || echo "$1" >> "$CONFIG_FRAGMENT"; }

TMPW="$(mktemp -d)"
cleanup() { rm -rf "$TMPW"; }
trap cleanup EXIT

# 通用补丁应用：先 git apply --check，再 patch dry-run，都不行就跳过（不写半截补丁）
apply_patch_file() {
  local f="$1" name="$2"
  [ -f "$f" ] || { warn "$name: 补丁文件不存在，跳过"; return 1; }
  if git apply --check -p1 "$f" >/dev/null 2>&1; then
    git apply -p1 "$f" >/dev/null 2>&1 && { info "$name: 已应用"; return 0; }
  fi
  if patch -p1 --forward --dry-run <"$f" >/dev/null 2>&1; then
    patch -p1 --forward <"$f" >/dev/null 2>&1 && { info "$name: 已应用(patch)"; return 0; }
  fi
  warn "$name: 与当前源码不匹配，已跳过(不影响开机)"
  return 1
}

# ---------- 1. Root 管理器内核层 ----------
SU_OK=0
if [ "$SU" != "None" ]; then
  case "$SU" in
    SukiSU-Nova)   SREPO="SukiSU-Nova/SukiSU-Nova";;
    FinaSU)        SREPO="LyraVoid/FinaSU";;
    BaKaSU)        SREPO="Baka-SU/BakaSU";;
    KernelSU)      SREPO="tiann/KernelSU";;
    KernelSU-Next) SREPO="KernelSU-Next/KernelSU-Next";;
    *)             SREPO="";;
  esac
  if [ -n "$SREPO" ]; then
    SURL="https://raw.githubusercontent.com/${SREPO}/${SU_BRANCH}/kernel/setup.sh"
    FB_LIST="https://github.com/${SREPO}"
  else
    SURL=""; FB_LIST=""
  fi

  do_setup() {
    [ -n "$SURL" ] || return 1
    if ! curl -fsSL "$SURL" -o "$TMPW/ksu_setup.sh" 2>/dev/null; then
      # 分支名写错/上游默认分支不同(main vs master)时自动换分支重试
      local alt
      for alt in main master; do
        [ "$alt" = "$SU_BRANCH" ] && continue
        if curl -fsSL "https://raw.githubusercontent.com/${SREPO}/${alt}/kernel/setup.sh" -o "$TMPW/ksu_setup.sh" 2>/dev/null; then
          warn "管理器 $SU_BRANCH 分支无 setup.sh，改用 $alt"
          SU_BRANCH="$alt"; break
        fi
      done
    fi
    [ -s "$TMPW/ksu_setup.sh" ] || return 1
    if [ "$SU" = "BaKaSU" ] && [ "$KSU_BUILTIN_BRANCH" = "builtin-new" ]; then
      bash "$TMPW/ksu_setup.sh" >/dev/null 2>&1
    else
      bash "$TMPW/ksu_setup.sh" "$KSU_BUILTIN_BRANCH" >/dev/null 2>&1
    fi
  }
  do_manual() {
    [ -n "$FB_LIST" ] || return 1
    if [ "$SU" = "BaKaSU" ]; then
      # BakaSU 的 Kbuild 要求以 git submodule 形式存在，直接复制会 abort
      rm -rf "$KROOT/KernelSU"
      ( cd "$KROOT" && git submodule add -f "$FB_LIST" KernelSU >/dev/null 2>&1 \
        && cd KernelSU && git checkout -q "$KSU_BUILTIN_BRANCH" 2>/dev/null || true )
      if [ -d "$KROOT/KernelSU/kernel" ] && ksu_manual_integrate "$FB_LIST" "$KSU_BUILTIN_BRANCH" "$KROOT"; then
        return 0
      fi
      return 1
    fi
    ksu_manual_integrate "$FB_LIST" "$KSU_BUILTIN_BRANCH" "$KROOT"
  }

  info "集成 $SU 内核层（实现方式: $KPM_MODE）"
  if [ "$KPM_MODE" = "kpn" ]; then
    if do_manual; then SU_OK=1; else warn "手动集成失败，改用官方 setup.sh"; fi
    if [ "$SU_OK" != "1" ]; then do_setup && SU_OK=1 || true; fi
  else
    if do_setup; then SU_OK=1; else warn "$SU setup.sh 执行失败，改用源码兜底集成"; fi
    if [ "$SU_OK" != "1" ]; then do_manual && SU_OK=1 || true; fi
  fi

  if [ "$SU_OK" = "1" ]; then
    add_cfg "CONFIG_KSU=y"
    # 版本品牌化：刷入后「内核完整版本」显示 vX.Y.Z-HuiMiao@builtin-new[提交]
    ksu_brand_version "$KROOT" "$KSU_VER_TAG" "$KSU_BUILTIN_BRANCH" || true
    put_env KSU_VERSION_FULL_BRAND "$KSU_VER_TAG@$KSU_BUILTIN_BRANCH"
    info "$SU 内核层集成成功"
  else
    warn "Root 管理器未集成，产物为纯净内核(刷入界面会如实显示)"
  fi
fi

# ---------- 2. SUSFS（版本必须匹配，匹配不上就跳过） ----------
# 上游 susfs4ksu 每个内核分支一个补丁：kernel_patches/50_add_susfs_in_<分支>.patch，
# 外加 fs/susfs.c、include/linux/*.h 需要复制进内核树，KernelSU 侧还有 10_enable_susfs_for_ksu.patch。
SUSFS_OK=0
if [ "$ENABLE_SUSFS" = "true" ] && [ "$SU_OK" = "1" ]; then
  info "尝试集成 SUSFS(内核 $MM)"
  SUSFS_BRANCH=""
  case "$SUSFS_CI" in
    CI|Release) SUSFS_BRANCH="gki-android${ANDROID_VER:-16}-${MM}";;
  esac
  if git clone --depth 1 https://gitlab.com/simonpunk/susfs4ksu.git "$TMPW/susfs4ksu" >/dev/null 2>&1; then
    cd "$TMPW/susfs4ksu"
    CUR_BR="$(git rev-parse --abbrev-ref HEAD 2>/dev/null || echo master)"
    try_branch() {
      [ -n "$1" ] || return 1
      git fetch -q --depth 1 origin "$1" 2>/dev/null || return 1
      git checkout -q FETCH_HEAD 2>/dev/null || return 1
      CUR_BR="$1"; return 0
    }
    if [ "$SUSFS_DEV" = "true" ] && [ -n "$SUSFS_BRANCH" ]; then
      if try_branch "${SUSFS_BRANCH}-dev"; then
        info "SUSFS: 使用 DEV 分支 $CUR_BR"
      else
        warn "SUSFS: 无 ${SUSFS_BRANCH}-dev，回落稳定分支"
        try_branch "$SUSFS_BRANCH" && info "SUSFS: 使用分支 $CUR_BR" || warn "SUSFS: 分支 $SUSFS_BRANCH 不存在"
      fi
    elif [ -n "$SUSFS_BRANCH" ] && try_branch "$SUSFS_BRANCH"; then
      info "SUSFS: 使用分支 $CUR_BR"
    fi
    # 当前分支与内核版本不符（例如 android16-6.6 无对应分支）就按版本号找，排除 -dev
    case "$CUR_BR" in
      *"$MM"*) ;;
      *)
        ALT="$(git ls-remote --heads origin 2>/dev/null | sed 's|.*refs/heads/||' \
              | grep -E "gki-android[0-9]+-${MM}$" | sort -r | head -n1)"
        if [ -n "$ALT" ] && try_branch "$ALT"; then
          info "SUSFS: 按内核版本改用它 $CUR_BR"
        else
          warn "SUSFS: 无 $MM 对应分支，跳过"
        fi;;
    esac
    case "$SUSFS_META" in
      ''|-1) ;;
      *[!0-9]*) git checkout -q "$SUSFS_META" 2>/dev/null || warn "SUSFS 回退哈希无效: $SUSFS_META";;
      *) git checkout -q "HEAD~${SUSFS_META}" 2>/dev/null || warn "SUSFS 无法回退 $SUSFS_META 个提交";;
    esac

    KP="$TMPW/susfs4ksu/kernel_patches"
    SP=""
    [ -d "$KP" ] && SP="$(find "$KP" -maxdepth 1 -name "*add_susfs_in_${CUR_BR}.patch" | head -n1)"
    [ -n "$SP" ] || SP="$(find "$KP" -maxdepth 1 -name "*add_susfs_in_*${MM}*.patch" | head -n1)"
    cd "$KROOT"
    if [ -n "$SP" ]; then
      info "SUSFS 主补丁: $(basename "$SP")"
      APPLIED=0
      apply_patch_file "$SP" "SUSFS/$(basename "$SP")" && APPLIED=1
      # 源码文件直接复制（补丁里不含这些新文件）
      [ -d "$KP/fs" ] && cp -rf "$KP/fs/." "$KROOT/fs/" 2>/dev/null && info "SUSFS: 已复制 fs/susfs.c"
      [ -d "$KP/include/linux" ] && cp -rf "$KP/include/linux/." "$KROOT/include/linux/" 2>/dev/null && info "SUSFS: 已复制 include/linux 头文件"
      # KernelSU 侧开关
      KSUSP="$KP/KernelSU/10_enable_susfs_for_ksu.patch"
      if [ -f "$KSUSP" ] && [ -d "$KROOT/KernelSU" ]; then
        if ( cd "$KROOT/KernelSU" && git apply --check -p1 "$KSUSP" >/dev/null 2>&1 && git apply -p1 "$KSUSP" >/dev/null 2>&1 ); then
          info "SUSFS: 已打 KernelSU 侧补丁"
        elif ( cd "$KROOT/KernelSU" && patch -p1 --forward --dry-run <"$KSUSP" >/dev/null 2>&1 && patch -p1 --forward <"$KSUSP" >/dev/null 2>&1 ); then
          info "SUSFS: 已打 KernelSU 侧补丁(patch)"
        else
          warn "SUSFS: KernelSU 侧补丁不匹配，跳过(内核侧仍可用)"
        fi
      fi
      if [ "$APPLIED" = "1" ]; then
        SUSFS_OK=1
        add_cfg "CONFIG_KSU_SUSFS=y"
        [ -f "$KROOT/fs/susfs.c" ] && add_cfg "CONFIG_KSU_SUSFS_SUS_PATH=y"
        info "SUSFS 集成完成"
      else
        warn "SUSFS 主补丁与当前源码不匹配，未应用"
      fi
    else
      warn "susfs4ksu 该分支无 $MM 对应补丁，跳过 SUSFS"
    fi
  else
    warn "无法获取 susfs4ksu，跳过 SUSFS"
  fi
fi

# ---------- 3. 关键分区写入保护 (BBG) ----------
if [ "$CI_BBG" = "true" ]; then
  if git clone --depth 1 https://github.com/SukiSU-Nova/SukiSU_patch.git "$TMPW/SukiSU_patch" >/dev/null 2>&1; then
    P="$(find "$TMPW/SukiSU_patch" -iname '*bbg*' -name '*.patch' | head -n1)"
    if [ -n "$P" ]; then apply_patch_file "$P" "BBG 关键分区写入保护" || true
    else warn "BBG: 上游补丁库无对应补丁，跳过"; fi
  else
    warn "BBG: 补丁库不可访问，跳过"
  fi
fi

# ---------- 4. 网络功能拓展 (NETFILTER) ----------
if [ "$CI_NETFILTER" = "true" ]; then
  for c in CONFIG_NETFILTER=y CONFIG_NF_CONNTRACK=y CONFIG_NETFILTER_XTABLES=y \
           CONFIG_NETFILTER_XT_TARGET_TCPMSS=y CONFIG_NETFILTER_XT_MATCH_STATE=y \
           CONFIG_NETFILTER_XT_MATCH_CONNTRACK=y CONFIG_IP_NF_IPTABLES=y \
           CONFIG_IP6_NF_IPTABLES=y CONFIG_NF_TABLES=y; do
    add_cfg "$c"
  done
  info "NETFILTER: 已追加网络功能拓展配置"
fi

# ---------- 5. 网络拥塞控制 (BBRv1+BBRv3+ECN) ----------
if [ "$CI_CCM" = "true" ]; then
  for c in CONFIG_TCP_CONG_ADVANCED=y CONFIG_TCP_CONG_BBR=y CONFIG_TCP_CONG_CUBIC=y \
           CONFIG_NET_SCH_FQ=y CONFIG_NET_SCH_FQ_CODEL=y CONFIG_INET_ECN=y CONFIG_NET_ECN=y; do
    add_cfg "$c"
  done
  info "CCM: 已追加 BBR/ECN 拥塞控制配置"
fi

# ---------- 6. 升级 LZ4 到上游最新 ----------
if [ "$CI_LZ4" = "true" ]; then
  if git clone --depth 1 https://github.com/Numbersf/lz4_oplus.git "$TMPW/lz4_oplus" >/dev/null 2>&1; then
    if [ -f "$TMPW/lz4_oplus/apply_lz4_oplus.sh" ]; then
      ( cd "$KROOT" && bash "$TMPW/lz4_oplus/apply_lz4_oplus.sh" >/dev/null 2>&1 ) \
        && info "LZ4: 已升级到上游最新" || warn "LZ4: 升级脚本执行失败，保持原样"
    else
      warn "LZ4: 上游无升级脚本，跳过"
    fi
  else
    warn "LZ4: 仓库不可访问，跳过"
  fi
fi

# ---------- 7. NoMount 挂载元模块 ----------
if [ "$CI_NOMOUNT" = "true" ]; then
  if git clone --depth 1 -b dev https://github.com/maxsteeel/nomount.git "$TMPW/nomount" >/dev/null 2>&1; then
    if [ -f "$TMPW/nomount/kernel/setup.sh" ]; then
      ( cd "$KROOT" && bash "$TMPW/nomount/kernel/setup.sh" >/dev/null 2>&1 ) \
        && info "NoMount: 内核层已集成" || warn "NoMount: 集成脚本失败，跳过"
    else
      warn "NoMount: 无内核侧脚本，跳过"
    fi
  else
    warn "NoMount: 仓库不可访问，跳过"
  fi
fi

# ---------- 8. Unicode 不可见字码点绕过修复 ----------
if [ "$CI_UNICODE" = "true" ]; then
  KNUM="$(printf '%s' "$MM" | awk -F. '{print ($1*100)+$2}')"
  if [ "${KNUM:-0}" -ge 601 ] 2>/dev/null; then
    UFILE="unicode_bypass_fix_6.1+.patch"
  else
    UFILE="unicode_bypass_fix_6.1-.patch"
  fi
  if git clone --depth 1 https://github.com/Numbersf/Action-Build.git "$TMPW/ab" >/dev/null 2>&1 \
     && [ -f "$TMPW/ab/patches/$UFILE" ]; then
    apply_patch_file "$TMPW/ab/patches/$UFILE" "Unicode 绕过修复($UFILE)" || true
  else
    warn "Unicode 绕过修复: 补丁取不到，跳过"
  fi
fi

# ---------- 9. 风驰驱动 (HMBIRD) ----------
if [ "$CI_HMBIRD" = "true" ]; then
  SOC="${SOC:-$(device_soc "$ARG_DEVICE")}"
  if git clone --depth 1 -b "$SOC" https://github.com/Numbersf/SCHED_PATCH.git "$TMPW/sched" >/dev/null 2>&1; then
    F="$(find "$TMPW/sched" -maxdepth 1 -name "fengchi_*$(device_branch_key "$ARG_DEVICE")*.patch" | head -n1)"
    [ -z "$F" ] && F="$(find "$TMPW/sched" -maxdepth 1 -name 'fengchi_*.patch' | head -n1)"
    if [ -n "$F" ]; then
      sed -i 's/\r$//' "$F"
      apply_patch_file "$F" "风驰驱动 $(basename "$F")" || true
    else
      warn "风驰驱动: 该平台无风驰补丁，跳过"
    fi
  else
    warn "风驰驱动: 平台分支 $SOC 不存在，跳过"
  fi
fi

# ---------- 10. 轻量级容器支持 (DroidSpaces) ----------
if [ "$CI_DROIDSPACES" = "true" ]; then
  for c in CONFIG_NAMESPACES=y CONFIG_UTS_NS=y CONFIG_IPC_NS=y CONFIG_USER_NS=y \
           CONFIG_PID_NS=y CONFIG_NET_NS=y CONFIG_CGROUPS=y CONFIG_CGROUP_PIDS=y \
           CONFIG_CGROUP_DEVICE=y CONFIG_MEMCG=y CONFIG_OVERLAY_FS=y CONFIG_SECCOMP=y; do
    add_cfg "$c"
  done
  info "DroidSpaces: 已追加容器所需命名空间与隔离配置"
fi

# ---------- 11. Re-Kernel ----------
# 上游对 5.10+ 内核走的是 LKM 模块方案（Magisk/KernelSU 模块挂载），不是内核补丁，
# 硬塞进内核反而影响开机，所以这里如实跳过并提示。
if [ "$CI_REKERNEL" = "true" ]; then
  case "$(printf '%s' "$MM" | awk -F. '{print $1}')" in
    4|5) case "$MM" in 5.4|4.*) info "Re-Kernel: 4.x/5.4 可走内核侧集成，交由上游脚本处理";;
               *) warn "Re-Kernel: 5.10+ 需用 LKM 模块方案，本次不参与内核编译(不影响开机)";; esac;;
    *) warn "Re-Kernel: 5.10+ 需用 LKM 模块方案，本次不参与内核编译(不影响开机)";;
  esac
fi

# ---------- 12. ZRAM ----------
if [ "$ENABLE_ZRAM" = "true" ]; then
  minor=$(echo "$MM" | cut -d. -f2)
  if [ "$minor" = "10" ]; then
    warn "5.10 不支持 $ZRAM_ALGO，跳过 ZRAM"
  else
    add_cfg "CONFIG_ZRAM=y"
    add_cfg "CONFIG_ZRAM_WRITEBACK=y"
    case "$ZRAM_ALGO" in
      lz4kd) if [ -d block/zram ] && grep -rqs 'LZ4KD' block/zram lib 2>/dev/null; then
               add_cfg "CONFIG_ZRAM_LZ4KD_COMPRESS=y"
             else
               warn "源码树无 LZ4KD 压缩器(需上游补丁)，ZRAM 算法降级为 lz4"
               add_cfg "CONFIG_ZRAM_LZ4_COMPRESS=y"
               ZRAM_ALGO="lz4"
             fi;;
      lz4)   add_cfg "CONFIG_ZRAM_LZ4_COMPRESS=y";;
      lzo)   add_cfg "CONFIG_ZRAM_LZO_COMPRESS=y";;
      zstd)  add_cfg "CONFIG_ZRAM_ZSTD_COMPRESS=y";;
      *)     add_cfg "CONFIG_ZRAM_LZ4_COMPRESS=y";;
    esac
    put_env ZRAM_ALGO "$ZRAM_ALGO"
    put_env ZRAM_SIZE "$ZRAM_SIZE"
    info "已追加 ZRAM 配置(算法 $ZRAM_ALGO, 大小 $ZRAM_SIZE)"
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
