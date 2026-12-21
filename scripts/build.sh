#!/bin/bash
set -e
source "$(dirname "$0")/../lib/common.sh"

CUSTOM_SUFFIX="${1:-}"
# 仓库内默认后缀（不在 Actions 里填也能生效），被输入值覆盖
DEFAULT_ENV="$(cd "$(dirname "$0")/.." && pwd)/configs/kernel.env"
if [ -z "$CUSTOM_SUFFIX" ] && [ -f "$DEFAULT_ENV" ]; then
  # shellcheck disable=SC1090
  . "$DEFAULT_ENV"
  CUSTOM_SUFFIX="${DEFAULT_SUFFIX:-}"
  [ -n "$CUSTOM_SUFFIX" ] && info "读取仓库默认后缀: -$CUSTOM_SUFFIX"
fi
CUSTOM_SUBLEVEL="${2:-}"
CUSTOM_BUILD_TIME="${3:-}"
SUFFIX_MODE="$(norm_suffix_mode "${4:-伪官方}")"
DEFCONFIG_OVERRIDE="${5:-}"

KROOT="${KROOT:?KROOT 未设置}"
cd "$KROOT"

VER="$(kernel_version .)"
[ -n "${KERNEL_VERSION:-}" ] || KERNEL_VERSION="$VER"
OUTDIR="$KROOT/../out"
mkdir -p "$OUTDIR"

# ---------- 工具链 ----------
export ARCH=arm64
export SUBARCH=arm64
[ -n "${CLANG_DIR:-}" ] || CLANG_DIR=""
if [ -n "$CLANG_DIR" ] && [ -d "$CLANG_DIR/bin" ]; then
  export PATH="$CLANG_DIR/bin:$PATH"
fi

if [ -n "$CLANG_DIR" ] && [ -x "$CLANG_DIR/bin/clang" ]; then
  export CC=clang
  export LLVM=1
  export LLVM_IAS=1
  export CROSS_COMPILE=aarch64-linux-gnu-
  export CLANG_TRIPLE=aarch64-linux-gnu-
  info "使用 AOSP clang: $(cat "$CLANG_DIR/VERSION" 2>/dev/null) ($(clang --version | head -n1))"
else
  warn "未找到 AOSP clang，回退系统 gcc 工具链"
  export CROSS_COMPILE=aarch64-linux-gnu-
  export CC=aarch64-linux-gnu-gcc
fi

# ---------- 版本覆写 ----------
if [ -n "$CUSTOM_SUBLEVEL" ]; then
  case "$CUSTOM_SUBLEVEL" in
    ''|*[!0-9]*) warn "SUBLEVEL 必须为数字，忽略";;
    *) info "覆写 SUBLEVEL -> $CUSTOM_SUBLEVEL"
       sed -i "s/^SUBLEVEL *=.*/SUBLEVEL = $CUSTOM_SUBLEVEL/" Makefile
       VER="$(kernel_version .)"
       [ "$VER" = "unknown" ] || { KERNEL_VERSION="$VER"; put_env KERNEL_VERSION "$VER"; put_env KERNEL_MM "$(kernel_mm "$VER")"; info "版本同步为 $VER"; };;
  esac
fi
if [ -n "$CUSTOM_BUILD_TIME" ] && [ -f init/version.c ]; then
  info "覆写构建时间字符串"
  sed -i "s/UTS_VERSION \".*\"/UTS_VERSION \"$CUSTOM_BUILD_TIME\"/" init/version.c || warn "构建时间覆写失败"
fi

# ---------- defconfig ----------
DEFCONFIG=""
if [ -n "$DEFCONFIG_OVERRIDE" ]; then
  if [ -f "arch/arm64/configs/$DEFCONFIG_OVERRIDE" ]; then
    DEFCONFIG="$DEFCONFIG_OVERRIDE"
    info "使用指定 defconfig: $DEFCONFIG"
  else
    warn "指定的 defconfig 不存在: $DEFCONFIG_OVERRIDE，回退自动选择"
  fi
fi
for c in gki_defconfig defconfig; do
  [ -n "$DEFCONFIG" ] && break
  if [ -f "arch/arm64/configs/$c" ]; then DEFCONFIG="$c"; break; fi
done
if [ -z "$DEFCONFIG" ]; then
  FOUND=$(ls arch/arm64/configs/*defconfig 2>/dev/null | head -n1)
  [ -n "$FOUND" ] || fail "未找到任何 arm64 defconfig"
  DEFCONFIG="$(basename "$FOUND")"
fi
info "使用 defconfig: $DEFCONFIG"

make -s O="$OUTDIR" ARCH=arm64 "$DEFCONFIG"
[ -f "$OUTDIR/.config" ] || fail "defconfig 执行后未生成 .config，源码树或配置名可能不匹配: $DEFCONFIG"

# ---------- 合并碎片配置 ----------
if [ -n "${CONFIG_FRAGMENT:-}" ] && [ -f "$CONFIG_FRAGMENT" ]; then
  if [ -f scripts/kconfig/merge_config.sh ]; then
    info "合并 CI 碎片配置"
    ARCH=arm64 scripts/kconfig/merge_config.sh -O "$OUTDIR" -m "$OUTDIR/.config" "$CONFIG_FRAGMENT" || \
      warn "碎片合并异常，继续构建(未知符号会被 kconfig 自动丢弃)"
  else
    warn "缺少 merge_config.sh，碎片配置不使用"
  fi
fi
make -s O="$OUTDIR" ARCH=arm64 olddefconfig

# ---------- 本地版本后缀 ----------
# 只保留内核版本串合法字符，去掉空格与特殊符号，超长截断
if [ -n "$CUSTOM_SUFFIX" ]; then
  RAW_SUFFIX="$CUSTOM_SUFFIX"
  CUSTOM_SUFFIX="$(printf '%s' "$CUSTOM_SUFFIX" | tr -cd 'A-Za-z0-9._-')"
  CUSTOM_SUFFIX="${CUSTOM_SUFFIX#-}"
  CUSTOM_SUFFIX="${CUSTOM_SUFFIX:0:48}"
  [ -n "$CUSTOM_SUFFIX" ] || { warn "后缀 \"$RAW_SUFFIX\" 无合法字符，改为伪官方后缀"; SUFFIX_MODE="fake"; }
  [ "$CUSTOM_SUFFIX" != "$RAW_SUFFIX" ] && warn "后缀已规范化: \"$RAW_SUFFIX\" -> \"$CUSTOM_SUFFIX\""
fi

if [ -n "$CUSTOM_SUFFIX" ]; then
  info "设置 LOCALVERSION: -$CUSTOM_SUFFIX"
  ./scripts/config --file "$OUTDIR/.config" --set-str LOCALVERSION "-$CUSTOM_SUFFIX" 2>/dev/null || \
    sed -i "s|^CONFIG_LOCALVERSION=.*|CONFIG_LOCALVERSION=\"-$CUSTOM_SUFFIX\"|" "$OUTDIR/.config"
elif [ "$SUFFIX_MODE" = "fake" ]; then
  R=$(gen_fake_suffix "${ANDROID_VER:-16}")
  info "伪官方 LOCALVERSION: -$R"
  sed -i "s|^CONFIG_LOCALVERSION=.*|CONFIG_LOCALVERSION=\"-$R\"|" "$OUTDIR/.config"
elif [ "$SUFFIX_MODE" = "random" ]; then
  R=$(gen_suffix)
  info "随机 LOCALVERSION: -$R"
  sed -i "s|^CONFIG_LOCALVERSION=.*|CONFIG_LOCALVERSION=\"-$R\"|" "$OUTDIR/.config"
else
  info "LOCALVERSION 保持内核默认(不追加随机后缀)"
fi
make -s O="$OUTDIR" ARCH=arm64 olddefconfig

# 展示用版本号带上后缀，文件名/刷入界面/Release 与真实内核串一致
if [ -n "$CUSTOM_SUFFIX" ]; then
  DISPLAY_VER="$VER-$CUSTOM_SUFFIX"
elif [ -n "${R:-}" ]; then
  DISPLAY_VER="$VER-$R"
else
  DISPLAY_VER="$VER"
fi
KERNEL_VERSION="$DISPLAY_VER"
put_env KERNEL_VERSION "$DISPLAY_VER"
info "成品内核版本串: $DISPLAY_VER"

# ---------- 编译 ----------
JOBS=$(nproc)
info "开始编译，-j$JOBS"
set -o pipefail
make -j"$JOBS" O="$OUTDIR" ARCH=arm64 Image 2>&1 | tee "$OUTDIR/build.log"
# dtb 与 dtbo 尽力而为，失败不影响主产物
make -j"$JOBS" O="$OUTDIR" ARCH=arm64 dtbs >>"$OUTDIR/build.log" 2>&1 || warn "dtbs 目标未生成(部分源码树不支持，忽略)"
make -j"$JOBS" O="$OUTDIR" ARCH=arm64 dtbo.img >>"$OUTDIR/build.log" 2>&1 || warn "dtbo.img 未生成(部分源码树不支持，忽略)"

# ---------- 产物归一化 ----------
ART="$KROOT/../out/artifact"
mkdir -p "$ART"
IMG=""
for f in "$OUTDIR/arch/arm64/boot/Image.gz" "$OUTDIR/arch/arm64/boot/Image.lz4" "$OUTDIR/arch/arm64/boot/Image"; do
  [ -f "$f" ] && IMG="$f" && break
done
[ -n "$IMG" ] || fail "未找到内核镜像产物，构建失败"

case "$IMG" in
  *.gz) cp "$IMG" "$ART/Image.gz";;
  *)    gzip -c "$IMG" > "$ART/Image.gz";;
esac
info "内核镜像: $(ls -lh "$ART/Image.gz" | awk '{print $5}')"

for f in "$OUTDIR/arch/arm64/boot/dtbo.img"; do
  [ -f "$f" ] && cp "$f" "$ART/" && info "dtbo.img 已收集"
done
if [ -d "$OUTDIR/arch/arm64/boot/dts" ]; then
  mkdir -p "$ART/dtb"
  find "$OUTDIR/arch/arm64/boot/dts" -name '*.dtb' -exec cp {} "$ART/dtb/" \; 2>/dev/null || true
fi

put_env ARTIFACT_DIR "$ART"
info "构建完成"
