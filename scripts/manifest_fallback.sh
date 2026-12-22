#!/usr/bin/env bash
# 清单解析兜底：revision / README 解析失败时，用仓库内机型表与安全默认值补上
#
# 用法：
#   manifest_fallback.sh <FILE> cpu                  # 输出 CPU / ANDROID_VERSION / ANDROID_SHORT_VERSION
#   manifest_fallback.sh <FILE> build [cpud] [method] # 输出 CPUD / BUILD_METHOD / NOTE
#
# 约定：
#   - 只打印 KEY=VALUE，由调用方 eval 或逐行解析
#   - 查不到机型时 cpu 模式打印 ERROR=1 并以 1 退出
#   - build 模式对应字段为空才填默认值，实际用了默认值则 NOTE=1

set -u

FILE="${1:-}"
MODE="${2:-cpu}"
CPUD_IN="${3:-}"
METHOD_IN="${4:-}"

SELF_DIR=$(cd "$(dirname "$0")" && pwd)
TSV="${TSV:-$SELF_DIR/../tools/device-platforms.tsv}"

# 按机型名查表：先精确匹配，再退回去掉 _v/_b/_bak 后缀
lookup() {
  local key="$1" row
  [ -f "$TSV" ] || return 1
  row=$(awk -F'\t' -v d="$key" '!/^#/ && $1==d {print $2"\t"$3; exit}' "$TSV")
  if [ -z "$row" ]; then
    local base
    base=$(echo "$key" | sed -E 's/_[vb]$|_bak$//')
    row=$(awk -F'\t' -v d="$base" '!/^#/ && $1==d {print $2"\t"$3; exit}' "$TSV")
  fi
  [ -n "$row" ] || return 1
  echo "$row"
}

case "$MODE" in
  cpu)
    row=$(lookup "$FILE") || { echo "ERROR=1"; exit 1; }
    cpu=$(echo "$row" | cut -f1)
    andr=$(echo "$row" | cut -f2)
    # 机型表里 Android 大版本可能是 "?"（还没查到），不能拿它拼版本串，宁可明确报错
    case "$cpu" in
      ""|"?"|*[!a-zA-Z0-9_]*) echo "ERROR=1"; echo "BAD=cpu"; exit 1;;
    esac
    case "$andr" in
      ""|"?"|*[!0-9.]*) echo "ERROR=1"; echo "BAD=android"; exit 1;;
    esac
    # 机型表里只有大版本（15），revision 里通常是 15.0.0，这里补成 15.0
    case "$andr" in
      *.*) : ;;
      *) andr="${andr}.0" ;;
    esac
    echo "CPU=$cpu"
    echo "ANDROID_VERSION=$andr"
    echo "ANDROID_SHORT_VERSION=${andr%%.*}"
    ;;
  build)
    cpud="$CPUD_IN"
    method="$METHOD_IN"
    note=0
    if [ -z "$cpud" ]; then
      cpud=$(echo "$FILE" | sed -E 's/_[vb]$|_bak$//')
      note=1
    fi
    if [ -z "$method" ]; then
      method="gki_defconfig"
      note=1
    fi
    echo "CPUD=$cpud"
    echo "BUILD_METHOD=$method"
    echo "NOTE=$note"
    ;;
  *)
    echo "ERROR=1"; exit 2
    ;;
esac
