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
OUTDIR="$KROOT/../out"     # make O= 的编译目录
OUTLOG="${GITHUB_WORKSPACE:-$(cd "$KROOT/.." && pwd)}/out"   # 日志与产物统一落点(工作流固定读 out/)
mkdir -p "$OUTDIR" "$OUTLOG"

report_make_error() {
  local log="${1:-$LOG}"
  [ -f "$log" ] || return 0
  echo "==================== 编译失败诊断 ===================="
  echo "--- 关键报错行 ---"
  grep -nE "error:|fatal error:|No rule to make target|undefined reference|not found|Error [0-9]+$" "$log" \
    | grep -v "warning:" | head -n 25 || echo "(未匹配到 error 行，见下方日志尾部)"
  echo "--- 触发点的前 30 行上下文 ---"
  local hit
  hit=$(grep -nE "error:|fatal error:|No rule to make target|undefined reference" "$log" | head -n1 | cut -d: -f1)
  if [ -n "$hit" ]; then
    local st=$((hit-30)); [ "$st" -lt 1 ] && st=1
    sed -n "${st},${hit}p" "$log"
  fi
  echo "--- 日志尾部 60 行 ---"
  tail -n 60 "$log"
  echo "====================================================="
}

# ---------- 版本覆写（放最前面，极速/官方/通用三条通道共用） ----------
if [ -n "$CUSTOM_SUBLEVEL" ]; then
  case "$CUSTOM_SUBLEVEL" in
    ''|*[!0-9]*) warn "SUBLEVEL 必须为数字，忽略";;
    *) info "覆写 SUBLEVEL -> $CUSTOM_SUBLEVEL"
       sed -i "s/^SUBLEVEL *=.*/SUBLEVEL = $CUSTOM_SUBLEVEL/" Makefile
       VER="$(kernel_version .)"
       [ "$VER" = "unknown" ] || { KERNEL_VERSION="$VER"; put_env KERNEL_VERSION "$VER"; put_env KERNEL_MM "$(kernel_mm "$VER")"; info "版本同步为 $VER"; };;
  esac
fi
# 构建时间串：F=当前 UTC；-1 或留空=不改
case "$CUSTOM_BUILD_TIME" in
  -1|"") : ;;
  [Ff])  CUSTOM_BUILD_TIME="$(date -u '+%a %b %e %H:%M:%S UTC %Y')";;
esac
if [ -n "$CUSTOM_BUILD_TIME" ] && [ "$CUSTOM_BUILD_TIME" != "-1" ] && [ -f init/version.c ]; then
  info "覆写构建时间字符串: $CUSTOM_BUILD_TIME"
  sed -i "s/UTS_VERSION \".*\"/UTS_VERSION \"$CUSTOM_BUILD_TIME\"/" init/version.c || warn "构建时间覆写失败"
fi

# ---------- 极速编译（自编译，跳过官方脚本） ----------
# 复刻参考仓库 FAST_BUILD 的做法：用树内预置 clang 直接 make，ccache 包在编译器外层，
# 去掉路径规范化与栈保护、-O2 -pipe，5.x 强制 thin LTO，省掉官方脚本的一堆检查步骤。
CI_FAST_BUILD="$(norm_bool "${CI_FAST_BUILD:-关闭}")"
if [ "$CI_FAST_BUILD" = "true" ]; then
  info "极速编译模式：使用树内预置工具链直接 make"
  PLATFORM_DIR=""
  if [ "$(basename "$KROOT")" = "common" ]; then
    PLATFORM_DIR="$(cd "$KROOT/.." && pwd)"
  elif [ -d "$KROOT/kernel_platform/common" ]; then
    PLATFORM_DIR="$KROOT/kernel_platform"
  fi

  FAST_DIR="$KROOT"
  [ -n "$PLATFORM_DIR" ] && [ -d "$PLATFORM_DIR/common" ] && FAST_DIR="$PLATFORM_DIR/common"

  # 1) 找树内 clang
  FCLANG_BIN=""
  if [ -n "$PLATFORM_DIR" ]; then
    for d in "$PLATFORM_DIR"/prebuilts*/clang/host/linux-x86/clang-*/bin; do
      [ -x "$d/clang" ] && { FCLANG_BIN="$d"; break; }
    done
  fi
  if [ -z "$FCLANG_BIN" ] && [ -n "${CLANG_DIR:-}" ] && [ -x "$CLANG_DIR/bin/clang" ]; then
    FCLANG_BIN="$CLANG_DIR/bin"
  fi
  if [ -z "$FCLANG_BIN" ] && command -v clang >/dev/null 2>&1; then
    warn "树内无预置 clang，回退系统 clang"
    FCLANG_BIN="$(dirname "$(command -v clang)")"
  fi
  [ -n "$FCLANG_BIN" ] || { warn "找不到可用 clang，极速模式不可用，回落通用流程"; }

  if [ -n "$FCLANG_BIN" ]; then
    FCLANG="$(readlink -f "$FCLANG_BIN/clang" 2>/dev/null || echo "$FCLANG_BIN/clang")"
    export PATH="$FCLANG_BIN:$PATH"
    # libclang / libLLVM：ld.lld、clang 运行库都在同一个 prebuilt 里
    CLANG_ROOT="$(dirname "$FCLANG_BIN")"
    [ -d "$CLANG_ROOT/lib" ] && export LIBCLANG_PATH="$CLANG_ROOT/lib"

    # 2) pahole（BFT 生成必需）
    PAHOLE_BIN=""
    if [ -n "$PLATFORM_DIR" ]; then
      for p in "$PLATFORM_DIR"/prebuilts*/kernel-build-tools/linux-x86/bin/pahole; do
        [ -x "$p" ] && { PAHOLE_BIN="$p"; break; }
      done
    fi
    [ -n "$PAHOLE_BIN" ] || PAHOLE_BIN="$(command -v pahole 2>/dev/null || true)"
    if [ -z "$PAHOLE_BIN" ]; then
      warn "未找到 pahole，自动关闭 CONFIG_DEBUG_INFO_BTF(BTF 生成依赖它)"
      FAST_NO_BTF=1
    fi

    # 3) ccache 包一层 clang，等同参考仓库的 cc-wrapper
    CC_WRAPPER=""
    if command -v ccache >/dev/null 2>&1; then
      CC_WRAPPER="$OUTDIR/cc-wrapper"
      printf '#!/bin/bash\nexec ccache "%s" "$@"\n' "$FCLANG" > "$CC_WRAPPER"
      chmod +x "$CC_WRAPPER"
      info "ccache 已挂到编译器外层: $CC_WRAPPER"
    fi

    # 4) ld wrapper：thin LTO 缓存（3G），减少重复链接耗时
    LD_OPT="ld.lld"
    if command -v ld.lld >/dev/null 2>&1; then
      LDCACHE_DIR="$OUTDIR/.thinlto-cache"
      mkdir -p "$LDCACHE_DIR"
      LD_WRAPPER="$OUTDIR/ld-wrapper"
      printf '#!/bin/bash\nexec "%s" "$@" --thinlto-cache-dir="%s" --thinlto-cache-policy=cache_size_bytes=3g --thinlto-jobs=%s\n' \
        "$(command -v ld.lld)" "$LDCACHE_DIR" "$(nproc)" > "$LD_WRAPPER"
      chmod +x "$LD_WRAPPER"
      LD_OPT="$LD_WRAPPER"
    fi

    # 5) 编译参数：去路径前缀、去栈保护、-O2 -pipe，关掉 -Werror
    COMMON_REAL="$(cd "$FAST_DIR" && pwd -P)"
    ROOT_REAL="$(dirname "$(dirname "$COMMON_REAL")")"
    KCFLAGS="-fdebug-prefix-map=$ROOT_REAL=. -ffile-prefix-map=$ROOT_REAL=. -no-canonical-prefixes -O2 -pipe -Wno-error -fno-stack-protector -D__ANDROID_COMMON_KERNEL__"
    KCPPFLAGS="-fmacro-prefix-map=$ROOT_REAL=."

    MK=(LLVM=1 ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu-
        CC="$FCLANG" HOSTCC="${CC_WRAPPER:-$FCLANG}" HOSTLD=ld.lld
        KCFLAGS="$KCFLAGS" KCPPFLAGS="$KCPPFLAGS" LD="$LD_OPT")
    [ -n "$PAHOLE_BIN" ] && MK+=(PAHOLE="$PAHOLE_BIN")
    [ -n "$CC_WRAPPER" ] && MK+=(CC="$CC_WRAPPER")
    [ -f "$FAST_DIR/build.config.arm" ] && grep -q '^LLVM_IAS=1' "$FAST_DIR/build.config.arm" && MK+=(LLVM_IAS=1)

    cd "$FAST_DIR"
    FDEFCONFIG="${DEFCONFIG_OVERRIDE:-gki_defconfig}"
    [ -f "arch/arm64/configs/$FDEFCONFIG" ] || FDEFCONFIG="defconfig"
    [ -f "arch/arm64/configs/$FDEFCONFIG" ] || FDEFCONFIG="$(basename "$(ls arch/arm64/configs/*defconfig 2>/dev/null | head -n1)" 2>/dev/null)"
    [ -n "$FDEFCONFIG" ] || { warn "极速模式找不到 defconfig，回落通用流程"; CI_FAST_BUILD="false"; }
  fi

  if [ "$CI_FAST_BUILD" = "true" ] && [ -n "$FCLANG_BIN" ] && [ -n "$FDEFCONFIG" ]; then
    FOUT="$FAST_DIR/out"
    mkdir -p "$FOUT"
    info "极速 defconfig: $FDEFCONFIG"
    if ! make O="$FOUT" "${MK[@]}" "$FDEFCONFIG" --no-print-directory >"$OUTLOG/fast_defconfig.log" 2>&1; then
      tail -n 30 "$OUTLOG/fast_defconfig.log"
      warn "极速模式 defconfig 失败，回落通用流程"
      CI_FAST_BUILD="false"
    fi
  fi

  if [ "$CI_FAST_BUILD" = "true" ] && [ -f "$FOUT/.config" ]; then
    # 合并碎片配置 + 后缀，走和通用流程一致的策略
    [ -n "${CONFIG_FRAGMENT:-}" ] && [ -f "$CONFIG_FRAGMENT" ] && [ -f scripts/kconfig/merge_config.sh ] && \
      ARCH=arm64 scripts/kconfig/merge_config.sh -O "$FOUT" -m "$FOUT/.config" "$CONFIG_FRAGMENT" >/dev/null 2>&1 || true
    FSUF="$(printf '%s' "${CUSTOM_SUFFIX:-}" | tr -cd 'A-Za-z0-9._-' | sed 's/^-*//' | cut -c1-48)"
    if [ -z "$FSUF" ] && [ "$SUFFIX_MODE" = "fake" ]; then
      FSUF="${RANDOM_SUFFIX_FAKE:-$(gen_fake_suffix "${ANDROID_VER:-16}")}"
    fi
    [ -z "$FSUF" ] && [ "$SUFFIX_MODE" = "random" ] && FSUF="${RANDOM_SUFFIX:-$(gen_suffix)}"
    if [ -n "$FSUF" ]; then
      sed -i "s|^CONFIG_LOCALVERSION=.*|CONFIG_LOCALVERSION=\"-$FSUF\"|" "$FOUT/.config"
      DISPLAY_VER="$VER-$FSUF"; KERNEL_VERSION="$DISPLAY_VER"; put_env KERNEL_VERSION "$DISPLAY_VER"
      info "成品内核版本串: $DISPLAY_VER"
    fi
    if [ "${FAST_NO_BTF:-0}" = "1" ]; then
      [ -x scripts/config ] && ./scripts/config --file "$FOUT/.config" -d DEBUG_INFO_BTF >/dev/null 2>&1 || \
        sed -i 's|^CONFIG_DEBUG_INFO_BTF=y|# CONFIG_DEBUG_INFO_BTF is not set|' "$FOUT/.config"
    fi
    make O="$FOUT" "${MK[@]}" olddefconfig --no-print-directory >>"$OUTLOG/fast_defconfig.log" 2>&1 || true

    info "极速编译开始，-j$(nproc)"
    set -o pipefail
    if make -j"$(nproc)" O="$FOUT" "${MK[@]}" --output-sync=target 2>&1 | tee "$OUTLOG/build.log"; then
      FIMG="$(find "$FOUT/arch/arm64/boot" -maxdepth 1 \( -name 'Image.gz' -o -name 'Image.lz4' -o -name 'Image' \) -type f 2>/dev/null | head -n1)"
      if [ -n "$FIMG" ]; then
        ART="$OUTLOG/artifact"; mkdir -p "$ART"
        case "$FIMG" in
          *.gz) cp "$FIMG" "$ART/Image.gz";;
          *)    gzip -c "$FIMG" > "$ART/Image.gz";;
        esac
        [ -f "$FOUT/arch/arm64/boot/dtbo.img" ] && cp "$FOUT/arch/arm64/boot/dtbo.img" "$ART/"
        if [ -f "$FOUT/include/config/kernel.release" ]; then
          KR="$(tr -d '\n' < "$FOUT/include/config/kernel.release")"
          put_env KERNEL_VERSION "$KR"; info "成品内核版本串(实际): $KR"
        fi
        if [ -d "$FOUT/arch/arm64/boot/dts" ]; then
          mkdir -p "$ART/dtb"
          find "$FOUT/arch/arm64/boot/dts" -name '*.dtb' -exec cp {} "$ART/dtb/" \; 2>/dev/null || true
        fi
        command -v ccache >/dev/null 2>&1 && ccache -s 2>/dev/null | head -n 6 || true
        put_env KERNEL_MM "${KERNEL_MM:-$(kernel_mm "$VER")}"
        put_env ARTIFACT_DIR "$ART"
        info "极速编译完成: $(ls -lh "$ART/Image.gz" | awk '{print $5}')"
        exit 0
      fi
      warn "极速编译未产出镜像，回落通用流程"
    else
      report_make_error "$OUTLOG/build.log"
      warn "极速编译失败，回落到官方脚本/通用流程重试一次"
      cp "$OUTLOG/build.log" "$OUTLOG/build.fast.log" 2>/dev/null || true
    fi
    set +o pipefail
    cd "$KROOT" 2>/dev/null || true
  fi
fi

# ---------- 官方构建脚本优先（manifest 完整树） ----------
# 一加官方 kernel_platform 树自带构建入口，KMI/GKI 的 defconfig 组合、dtbo、签名都写在里面，
# 直接用 make Image 往往会失败；只要发现官方脚本就走它，失败再回落通用流程。
WORK="$(cd "$KROOT/.." && pwd)"
# 先备好后缀，官方脚本与通用流程共用
case "$SUFFIX_MODE" in
  fake)   RANDOM_SUFFIX_FAKE="${RANDOM_SUFFIX_FAKE:-$(gen_fake_suffix "${ANDROID_VER:-16}")}";;
  random) RANDOM_SUFFIX="${RANDOM_SUFFIX:-$(gen_suffix)}";;
esac
OPLUS_SH=""
for c in \
  "$WORK/kernel/kernel_platform/oplus/build/oplus_build_kernel.sh" \
  "$KROOT/oplus/build/oplus_build_kernel.sh" \
  "$KROOT/../oplus/build/oplus_build_kernel.sh"; do
  [ -x "$c" ] || [ -f "$c" ] && { OPLUS_SH="$c"; break; }
done

if [ -n "$OPLUS_SH" ] && [ "${FORCE_GENERIC_MAKE:-0}" != "1" ]; then
  info "检测到官方构建脚本: $OPLUS_SH"
  PLATFORM_DIR="$(cd "$(dirname "$OPLUS_SH")/../.." && pwd)"   # oplus/build → kernel_platform
  export ARCH=arm64 SUBARCH=arm64
  [ -n "${CLANG_DIR:-}" ] && [ -d "$CLANG_DIR/bin" ] && export PATH="$CLANG_DIR/bin:$PATH"
  export LLVM=1 LLVM_IAS=1 CC=clang \
         CROSS_COMPILE=aarch64-linux-gnu- CLANG_TRIPLE=aarch64-linux-gnu-
  # 后缀交给 Kbuild 的 LOCALVERSION 环境变量，脚本生成的 .config 也会吃到
  if [ -n "$CUSTOM_SUFFIX" ]; then
    export LOCALVERSION="-$CUSTOM_SUFFIX"
  elif [ "$SUFFIX_MODE" = "fake" ] && [ -n "$RANDOM_SUFFIX_FAKE" ]; then
    export LOCALVERSION="-$RANDOM_SUFFIX_FAKE"
  elif [ "$SUFFIX_MODE" = "random" ] && [ -n "$RANDOM_SUFFIX" ]; then
    export LOCALVERSION="-$RANDOM_SUFFIX"
  fi
  # 官方脚本自己生成 .config，不会读我们的碎片；把 CI 配置写进它要用的 defconfig，
  # 否则 CONFIG_KSU=y 等根本不生效(刷出来是无 Root 内核，界面却显示已集成)
  if [ -n "${CONFIG_FRAGMENT:-}" ] && [ -f "$CONFIG_FRAGMENT" ]; then
    injected=0
    for dc in "$PLATFORM_DIR"/common/arch/arm64/configs/*defconfig \
              "$PLATFORM_DIR"/arch/arm64/configs/*defconfig; do
      [ -f "$dc" ] || continue
      grep -q '^# CI-FRAGMENT-START' "$dc" 2>/dev/null && continue
      { printf '\n# CI-FRAGMENT-START\n'; cat "$CONFIG_FRAGMENT"; } >> "$dc"
      injected=$((injected+1))
    done
    info "CI 碎片已写入 $injected 个官方 defconfig"
  fi
  info "调用官方入口: bash $OPLUS_SH sun perf"
  set -o pipefail
  if ( cd "$PLATFORM_DIR" && bash "$OPLUS_SH" sun perf 2>&1 | tee "$OUTLOG/build.log" ); then
    ART="$OUTLOG/artifact"; mkdir -p "$ART"
    IMG="$(find "$PLATFORM_DIR/out" -maxdepth 12 \( -name 'Image.gz' -o -name 'Image.lz4' -o -name 'Image' \) -type f 2>/dev/null | head -n1)"
    if [ -n "$IMG" ]; then
      case "$IMG" in
        *.gz) cp "$IMG" "$ART/Image.gz";;
        *)    gzip -c "$IMG" > "$ART/Image.gz";;
      esac
      DBO="$(find "$PLATFORM_DIR/out" -maxdepth 12 -name 'dtbo.img' -type f 2>/dev/null | head -n1)"
      [ -n "$DBO" ] && cp "$DBO" "$ART/"
      # 版本串优先读构建产物里的 kernel.release，读不到再从镜像里捞
      REL="$(find "$PLATFORM_DIR/out" -maxdepth 12 -name 'kernel.release' -type f 2>/dev/null | head -n1)"
      DVER=""
      [ -n "$REL" ] && DVER="$(tr -d '\n' < "$REL")"
      [ -n "$DVER" ] || DVER="$(strings "$IMG" 2>/dev/null | grep -m1 -E '^[0-9]+\.[0-9]+\.[0-9]+' || true)"
      if [ -n "$DVER" ]; then
        put_env KERNEL_VERSION "$DVER"
        info "成品内核版本串: $DVER"
      fi
      put_env ARTIFACT_DIR "$ART"
      info "官方脚本构建完成: $(ls -lh "$ART/Image.gz" | awk '{print $5}')"
      exit 0
    fi
    warn "官方脚本已执行但未找到内核镜像，回落到通用 make 流程"
  else
    warn "官方脚本执行失败，回落到通用 make 流程"
    cp "$OUTLOG/build.log" "$OUTLOG/build.oplus.log" 2>/dev/null || true
  fi
  set +o pipefail
fi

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

make O="$OUTDIR" ARCH=arm64 "$DEFCONFIG" >"$OUTLOG/defconfig.log" 2>&1 || { tail -n 40 "$OUTLOG/defconfig.log"; fail "defconfig 执行失败: $DEFCONFIG"; }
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
  R="${RANDOM_SUFFIX_FAKE:-$(gen_fake_suffix "${ANDROID_VER:-16}")}"
  info "伪官方 LOCALVERSION: -$R"
  sed -i "s|^CONFIG_LOCALVERSION=.*|CONFIG_LOCALVERSION=\"-$R\"|" "$OUTDIR/.config"
elif [ "$SUFFIX_MODE" = "random" ]; then
  R="${RANDOM_SUFFIX:-$(gen_suffix)}"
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
LOG="$OUTLOG/build.log"
: > "$LOG"

# make 失败时，把日志里真正的报错挑出来，避免只看到 __sub-make Error 2 这种上游包装错误
info "开始编译，-j$JOBS"
set -o pipefail
if ! make -j"$JOBS" O="$OUTDIR" ARCH=arm64 --output-sync=target Image 2>&1 | tee "$LOG"; then
  report_make_error "$LOG"
  fail "内核编译失败，完整日志已作为 artifact 上传(build-log)"
fi
# dtb 与 dtbo 尽力而为，失败不影响主产物
make -j"$JOBS" O="$OUTDIR" ARCH=arm64 dtbs >>"$LOG" 2>&1 || warn "dtbs 目标未生成(部分源码树不支持，忽略)"
make -j"$JOBS" O="$OUTDIR" ARCH=arm64 dtbo.img >>"$LOG" 2>&1 || warn "dtbo.img 未生成(部分源码树不支持，忽略)"

# ---------- 产物归一化 ----------
ART="$OUTLOG/artifact"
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
