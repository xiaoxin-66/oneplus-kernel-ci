#!/bin/bash
set -e
source "$(dirname "$0")/../lib/common.sh"

DEVICE_RAW="${1:?device 必填}"
DEVICE="$(norm_device "$DEVICE_RAW")"
[ -n "$DEVICE" ] || fail "无法识别机型: $DEVICE_RAW (支持中文名，如 一加 Ace5 Pro)"
FAST="$(norm_bool "${2:-极速}")"
MANIFEST_URL="${3:-}"
MANIFEST_BRANCH="${4:-main}"
BRANCH_OVERRIDE="${5:-}"
TP_FILL="$(norm_bool "${6:-开启}")"
TP_REPOS="${7:-}"
MANIFEST_OWNER="${8:-OnePlusOSS}"
[ -n "$MANIFEST_OWNER" ] || MANIFEST_OWNER="OnePlusOSS"

WORK="$(pwd)"
KERNEL_DIR="$WORK/kernel"
TC_DIR="$WORK/toolchain"

# 机型 → 平台仓库 / 分支关键字，全部来自 configs/devices.tsv
repo_for() { device_repo "$(norm_device "$1")"; }
keyword_for() { device_branch_key "$(norm_device "$1")"; }

soc_of() { printf '%s' "$1" | sed -n 's/.*_\(sm[0-9]\{4\}\).*/\1/p' | head -n1; }

# 内核主树必备标记：缺任一即视为源码不完整
REQUIRED_MARKS="Makefile Kbuild init/Makefile kernel/Makefile kernel/sched/core.c mm/Makefile mm/page_alloc.c fs/Makefile drivers/Makefile net/Makefile arch/arm64/Makefile arch/arm64/configs scripts/Makefile.build include/linux/kernel.h include/linux/mm.h"

missing_marks() {
  local root="$1" m
  for m in $REQUIRED_MARKS; do
    [ -e "$root/$m" ] || printf '%s ' "$m"
  done
}

# ---------- 填坑 ----------
copied_total=0
filled_from=""

fill_from_repo() {
  local url="$1" kw="$2" tmp="$WORK/.tp_tmp"
  local list br src n
  list=$(git ls-remote --heads "$url" 2>/dev/null | awk '{print $2}' | sed 's|refs/heads/||')
  [ -n "$list" ] || { warn "不可访问: $url"; return 1; }

  br=""
  case "$url" in
    *@*) br="${url##*@}"; url="${url%@*}";;
  esac
  if [ -z "$br" ]; then
    br=$(pick_branch "$kw" "$list" 2>/dev/null || true)
  fi
  if [ -z "$br" ]; then
    br=$(printf '%s\n' "$list" | grep -i "$(soc_of "$url")" | sort -r | head -n1)
  fi
  [ -n "$br" ] || { warn "无可用分支: $url"; return 1; }

  info "补缺来源: $url @ $br"
  rm -rf "$tmp"
  if ! git clone --depth 1 --single-branch --branch "$br" "$url" "$tmp" >/dev/null 2>&1; then
    warn "克隆失败，跳过: $url"
    rm -rf "$tmp"; return 1
  fi

  src="$tmp"
  if [ ! -f "$src/Makefile" ] && [ -f "$src/kernel/Makefile" ]; then
    src="$src/kernel"
  fi

  if command -v rsync >/dev/null 2>&1; then
    n=$(rsync -a --ignore-existing --itemize-changes --exclude '.git' "$src"/ "$KROOT"/ 2>/dev/null | grep -c '^>f' || true)
  else
    before=$(find "$KROOT" -type f 2>/dev/null | wc -l)
    cp -rn "$src"/. "$KROOT"/ 2>/dev/null || true
    after=$(find "$KROOT" -type f 2>/dev/null | wc -l)
    n=$((after - before))
  fi
  rm -rf "$tmp"

  copied_total=$((copied_total + n))
  filled_from="${filled_from:+$filled_from, }$(basename "$url")"
  info "拼接补齐 $n 个文件"
  return 0
}

# ---------- 1. 官方源码 ----------
OFFICIAL_OK=0
SOC=""
rm -rf "$KERNEL_DIR"
mkdir -p "$KERNEL_DIR"

if [ "$DEVICE" = "Custom_Manifest" ]; then
  [ -n "$MANIFEST_URL" ] || fail "Custom_Manifest 需要填写 custom_manifest_url"
  SOC="$(soc_of "$MANIFEST_URL")"
  info "repo init: $MANIFEST_URL ($MANIFEST_BRANCH)"
  cd "$KERNEL_DIR"
  repo init -u "$MANIFEST_URL" -b "$MANIFEST_BRANCH" --depth=1
  repo sync -j"$(nproc)" -c --no-tags --force-sync
  OFFICIAL_OK=1
else
  REPO="$(repo_for "$DEVICE")"
  [ -n "$REPO" ] || fail "未知机型: $DEVICE (可改用 Custom_Manifest)"
  SOC="$(soc_of "$REPO")"
  info "源码仓库: $REPO"

  BRANCH_LIST=$(git ls-remote --heads "$REPO" 2>/dev/null | awk '{print $2}' | sed 's|refs/heads/||')
  if [ -z "$BRANCH_LIST" ]; then
    warn "官方仓库不可访问或为空: $REPO"
  else
    if [ -n "$BRANCH_OVERRIDE" ]; then
      KBRANCH="$BRANCH_OVERRIDE"
      info "使用指定分支: $KBRANCH"
    else
      KBRANCH=$(pick_branch "$(keyword_for "$DEVICE")" "$BRANCH_LIST")
      [ -n "$KBRANCH" ] || fail "未能在 $REPO 中匹配 $DEVICE 的分支，请用 branch_override 指定"
      info "自动匹配分支: $KBRANCH"
    fi

    # 优先走官方 manifest：机型表里直接写好 manifest 分支与 xml，无需猜测
    MB="$(device_manifest_branch "$DEVICE")"
    XML="$(device_manifest_xml "$DEVICE")"
    if command -v repo >/dev/null 2>&1; then
      if [ -z "$XML" ]; then
        KM="$WORK/.km"
        rm -rf "$KM"
        if git clone --depth 1 --single-branch --branch "oneplus/$SOC" \
             "https://github.com/$MANIFEST_OWNER/kernel_manifest" "$KM" >/dev/null 2>&1; then
          XML="$(choose_manifest_xml "$KM" "$(keyword_for "$DEVICE")" "$KBRANCH")"
        fi
      fi
      [ -n "$MB" ] || MB="oneplus/$SOC"
      if [ -n "$XML" ]; then
        info "官方 manifest: $MB / $XML"
        cd "$KERNEL_DIR"
        if timeout 900 repo init -u "https://github.com/$MANIFEST_OWNER/kernel_manifest" \
             -b "$MB" -m "$XML" --depth=1 >/dev/null 2>&1 \
           && timeout 3600 repo sync -j"$(nproc)" -c --no-tags --force-sync >/dev/null 2>&1 \
           && [ -f "$KERNEL_DIR/kernel_platform/common/Makefile" ]; then
          OFFICIAL_OK=1
          info "manifest 同步完成: kernel_platform/common"
        else
          warn "manifest 同步失败，回退单仓库克隆"
          rm -rf "$KERNEL_DIR"; mkdir -p "$KERNEL_DIR"
        fi
        cd "$WORK"
      fi
    fi

    if [ "$OFFICIAL_OK" != "1" ]; then
      cd "$KERNEL_DIR"
      if [ "$FAST" = "true" ]; then
        git clone --depth 1 --single-branch --branch "$KBRANCH" "$REPO" . && OFFICIAL_OK=1 || warn "官方源码克隆失败"
      else
        git clone --single-branch --branch "$KBRANCH" "$REPO" . && OFFICIAL_OK=1 || warn "官方源码克隆失败"
      fi
      cd "$WORK"
    fi
  fi
fi

# ---------- 2. 定位内核根目录 ----------
KROOT="$KERNEL_DIR"
if [ -f "$KERNEL_DIR/kernel_platform/common/Makefile" ]; then
  KROOT="$KERNEL_DIR/kernel_platform/common"
  info "使用 official kernel_platform/common 作为内核根目录"
elif [ ! -f "$KROOT/Makefile" ]; then
  found=""
  while IFS= read -r m; do
    if grep -q '^VERSION *=' "$m" 2>/dev/null; then
      found="$(dirname "$m")"
      break
    fi
  done < <(find "$KERNEL_DIR" -maxdepth 4 -name Makefile 2>/dev/null)
  if [ -n "$found" ]; then
    KROOT="$found"
  else
    warn "源码树无内核 Makefile，需要第三方源码补齐"
  fi
fi

# ---------- 3. 完整性检查 + 第三方补缺 ----------
miss="$(missing_marks "$KROOT")"
if [ -z "$miss" ]; then
  info "官方源码完整性检查: 通过"
else
  warn "官方源码不完整，缺失: $miss"
fi

if [ -n "$miss" ] && [ "$TP_FILL" = "true" ] && [ -n "$SOC" ]; then
  info "启用第三方源码补缺拼接 (SoC: $SOC)"
  IFS=',' read -ra ULIST <<< "$TP_REPOS"
  for u in "${ULIST[@]}"; do
    u="$(printf '%s' "$u" | tr -d ' ')"
    [ -n "$u" ] || continue
    fill_from_repo "$u" "$(keyword_for "$DEVICE")" || true
    [ -z "$(missing_marks "$KROOT")" ] && break
  done
  for u in \
    "https://github.com/OnePlusOSS/android_kernel_common_oneplus_$SOC" \
    "https://github.com/OnePlusOSS/android_kernel_modules_and_devicetree_oneplus_$SOC" \
    "https://github.com/LineageOS/android_kernel_oneplus_$SOC"; do
    [ -z "$(missing_marks "$KROOT")" ] && break
    fill_from_repo "$u" "$(keyword_for "$DEVICE")" || true
  done
  miss="$(missing_marks "$KROOT")"
  if [ -z "$miss" ]; then
    info "补缺完成，共补齐 $copied_total 个文件，来源: $filled_from"
  else
    warn "补缺后仍缺失: $miss"
  fi
fi

if [ ! -f "$KROOT/Makefile" ]; then
  fail "源码树不完整且未能补齐(缺 Makefile)，请检查 branch_override / thirdparty_repo"
fi

# 关键构建目录缺失时直接中止，避免白跑 40 分钟再失败
CRIT="init/Makefile kernel/Makefile mm/Makefile fs/Makefile drivers/Makefile net/Makefile arch/arm64/Makefile scripts/Makefile.build"
crit_missing=""
for m in $CRIT; do [ -e "$KROOT/$m" ] || crit_missing="$crit_missing $m"; done
if [ -n "$crit_missing" ]; then
  if [ "$TP_FILL" != "true" ]; then
    fail "源码关键文件缺失($crit_missing)，且第三方补缺已关闭"
  fi
  fail "源码关键文件缺失($crit_missing)，第三方补缺未能覆盖，请用 thirdparty_repo 指定可用的完整源码(支持 url@分支)"
fi

VER="$(kernel_version "$KROOT")"
[ "$VER" = "unknown" ] && fail "读取内核版本失败"

info "内核根目录: $KROOT"
info "内核版本: $VER"
[ "$OFFICIAL_OK" = "1" ] || warn "当前源码并非纯官方树，已由第三方源码拼接，开机风险高于纯官方"

# ---------- 3.5 Android 版本号（SUSFS 分支 / 伪官方后缀都要用） ----------
ANDROID_VER=""
for src in "${KBRANCH:-}" "${XML:-}" "${MB:-}"; do
  [ -n "$src" ] || continue
  v="$(printf '%s' "$src" | sed -n 's/.*_[bvtus]_\(1[0-9]\)\.[0-9].*/\1/p' | head -n1)"
  [ -z "$v" ] && v="$(printf '%s' "$src" | sed -n 's/.*android\(1[0-9]\).*/\1/p' | head -n1)"
  [ -n "$v" ] && { ANDROID_VER="$v"; break; }
done
[ -n "$ANDROID_VER" ] || ANDROID_VER="16"
put_env ANDROID_VER "$ANDROID_VER"
info "Android 版本(用于 SUSFS 分支/后缀): $ANDROID_VER"

# ---------- 4. 工具链（优先树内预置 clang，没有才下载） ----------
mkdir -p "$TC_DIR"
CLANG_OK=0
CLANG_DIR=""
for d in "$KERNEL_DIR"/kernel_platform/prebuilts/clang/host/linux-x86/clang-*/bin \
         "$KROOT"/prebuilts/clang/host/linux-x86/clang-*/bin \
         "$KERNEL_DIR"/prebuilts/clang/host/linux-x86/clang-*/bin; do
  [ -x "$d/clang" ] || continue
  CLANG_DIR="$(cd "$(dirname "$d")" && pwd)"
  CLANG_OK=1
  info "复用源码树内预置 clang: $(basename "$CLANG_DIR")（跳过下载）"
  break
done

if [ "$CLANG_OK" != "1" ]; then
  for CV in clang-r510928 clang-r547379 clang-r487747c clang-r522817; do
    info "下载 AOSP clang: $CV"
    URL="https://android.googlesource.com/platform/prebuilts/clang/host/linux-x86/+archive/refs/heads/main/$CV.tar.gz"
    if wget -q --timeout=180 --tries=2 "$URL" -O "$TC_DIR/clang.tar.gz" 2>/dev/null \
       && tar -xzf "$TC_DIR/clang.tar.gz" -C "$TC_DIR" 2>/dev/null \
       && [ -x "$TC_DIR/bin/clang" ]; then
      echo "$CV" > "$TC_DIR/VERSION"
      CLANG_OK=1
      CLANG_DIR="$TC_DIR"
      info "工具链就绪: $CV"
      break
    fi
    rm -rf "${TC_DIR:?}"/* 2>/dev/null || true
  done
fi
[ "$CLANG_OK" = "1" ] || { warn "未找到可用 clang，回退系统 gcc(编译 GKI 失败风险高)"; CLANG_DIR="$TC_DIR"; }

put_env KROOT "$KROOT"
put_env KERNEL_VERSION "$VER"
put_env KERNEL_MM "$(kernel_mm "$VER")"
put_env CLANG_DIR "${CLANG_DIR:-$TC_DIR}"
put_env ANDROID_VER "$ANDROID_VER"
put_env DEVICE "$DEVICE"
put_env TP_FILLED "${copied_total:-0}"
put_env TP_FROM "${filled_from:-官方}"
info "源码同步完成 | $VER | 补缺文件: ${copied_total:-0}"
