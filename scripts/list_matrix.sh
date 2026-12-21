#!/bin/bash
# 生成构建矩阵：全自动模式列出全部机型，单机模式只出这一台
set -e
source "$(dirname "$0")/../lib/common.sh"

RAW="${1:-自动构建全部机型}"

is_auto() {
  case "$(printf '%s' "$1" | tr -d ' ()（）')" in
    *全部*|*自动*|*所有*|*all*|*ALL*|*AUTO*|*auto*) return 0;;
  esac
  return 1
}

json=""
count=0
add_item() {
  local key="$1" label
  label="$(device_cn "$key")"
  [ -n "$label" ] || return 0
  [ -n "$json" ] && json="$json,"
  json="$json{\"device\":\"$key\",\"label\":\"$label\"}"
  count=$((count+1))
  printf '  • %s (%s / %s)\n' "$label" "$key" "$(device_soc "$key")"
}

echo "构建清单："
if is_auto "$RAW"; then
  while IFS= read -r k; do
    [ -n "$k" ] || continue
    add_item "$k"
  done <<__KEYS__
$(device_auto_keys)
__KEYS__
else
  KEY="$(norm_device "$RAW")"
  [ -n "$KEY" ] || { echo "无法识别机型: $RAW"; exit 1; }
  add_item "$KEY"
fi

[ "$count" -gt 0 ] || { echo "构建清单为空"; exit 1; }

# 并发数必须是数字，非法值一律回落到 4
P="${MAX_PARALLEL:-4}"
case "$P" in ''|*[!0-9]*) P=4;; esac
[ "$P" -ge 1 ] 2>/dev/null || P=4
[ "$P" -gt 20 ] && P=20

MATRIX="{\"include\":[$json]}"
echo "共 $count 台设备"
if [ -n "${GITHUB_OUTPUT:-}" ]; then
  {
    echo "matrix=$MATRIX"
    echo "count=$count"
    echo "parallel=$P"
  } >> "$GITHUB_OUTPUT"
else
  echo "$MATRIX"
  echo "parallel=$P"
fi
