#!/usr/bin/env bash
# 功能台账：把“表单/仓库变量请求了什么”与“内核里实际生效什么”逐项摊开
# 用法:
#   feature-ledger.sh            # 打印全量功能表
#   feature-ledger.sh --assert   # 额外断言：请求了 SUSFS 就必须 CONFIG_KSU_SUSFS=y，否则退出 31
set -uo pipefail

MODE="${1:-table}"

CONF=""
for f in \
  kernel_workspace/kernel_platform/common/out/.config \
  kernel_workspace/kernel_platform/common/.config \
  kernel_workspace/kernel_platform/msm-kernel/out/.config \
  out/.config \
  .config ; do
  [ -f "$f" ] && { CONF="$f"; break; }
Nedone
done 2>/dev/null || true
[ -n "$CONF" ] || for f in $(find . -maxdepth 6 -name .config -type f 2>/dev/null | head -5); do CONF="$f"; break; done

echo "配置文件: ${CONF:-未找到}"

get() {
  [ -n "$CONF" ] || { printf '%s' '?'; return; }
  local v
  v="$(grep -E "^$1=" "$CONF" | tail -1 | cut -d= -f2-)"
  if [ -n "$v" ]; then printf '%s' "$v"
  elif grep -qxE "# $1 is not set" "$CONF"; then printf '%s' 'n'
  else printf '%s' '-'; fi
}

req() { local n="$1"; printf '%s' "${!n:-未设}"; }

printf '\n%-22s %-16s %-30s %-10s\n' '功能' '请求值' '配置符号' '实际'
printf '%s\n' '--------------------------------------------------------------------------------'
row() {
  local feat="$1" var="$2" syms="$3"
  local eff=""
  if [ -z "$syms" ]; then eff='—(未绑定配置)'
  else
    local s out=""
    for s in $syms; do out="${out}${s#CONFIG_}=$(get "CONFIG_${s#CONFIG_}") "; done
    eff="$out"
  fi
  printf '%-22s %-16s %-30s %-10s\n' "$feat" "$(req "$var")" "${syms:--}" "$eff"
}

row 'SU_MANAGER 管理器'   SU_MANAGER      'KSU'
row 'SUSFS 来源'          SUSFS_CI        'KSU_SUSFS'
row 'SUSFS-DEV'           SUSFS_DEV       'KSU_SUSFS'
row '风驰 HMBIRD'         SCHED_HMBIRD    'HMBIRD_SCHED'
row 'BBRv1'               CCM             'TCP_CONG_BBR'
row 'BBRv3'               CCM             'TCP_CONG_BBR3'
row 'ZRAM'                ZRAM            'ZRAM ZRAM_WRITEBACK'
row 'LZ4 升级'            LZ4_UPDATE      'LZ4_COMPRESS LZ4HC_COMPRESS'
row 'NoMount'             NOMOUNT         ''
row 'LSM_BBG 基带保护'    LSM_BBG         ''
row 'NETFILTER 拓展'      NETFILTER       ''
row 'Unicode 绕过修复'    UNICODE_BYPASS  ''
row 'DroidSpaces'         DROID_SPACES    ''
row 'Re-Kernel'           RE_KERNEL       ''
row 'KPM/KPN'             KPM             ''
row '热切换'              HOT_SWITCH      ''
row 'MODVERSIONS(厂商模块)' REQ_MODVERSIONS 'MODVERSIONS MODULE_UNLOAD MODULES'
row 'CFI(厂商模块)'       REQ_CFI         'CFI_CLANG'

printf '\n--- 产物与版本 ---\n'
IMG=""
for f in kernel_workspace/kernel_platform/common/out/arch/arm64/boot/Image \
         out/arch/arm64/boot/Image AnyKernel3/Image ; do
  [ -f "$f" ] && { IMG="$f"; break; }
done
if [ -n "$IMG" ]; then
  echo "Image: $IMG  $(stat -c%s "$IMG" 2>/dev/null || echo '?') B  sha256 $(sha256sum "$IMG" | cut -c1-16)"
  echo "版本串: $(grep -ao 'Linux version [^ ]*' "$IMG" 2>/dev/null | head -1)"
else
  echo "Image: 未找到"
fi
if [ -d AnyKernel3 ]; then
  echo "AK3 内核模块数: $(find AnyKernel3 -name '*.ko' 2>/dev/null | wc -l)"
  echo "AK3 do.modules: $(grep -m1 '^do.modules=' AnyKernel3/anykernel.sh 2>/dev/null)"
  [ -f AnyKernel3/modules/hotswitch.zip ] && echo "热切换模块: 已内置"
fi
if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  {
    echo '### 功能台账'
    echo ''
    echo "配置文件: \`${CONF:-未找到}\`"
    echo ''
    echo '| 功能 | 请求值 | 实际 |'
    echo '|---|---|---|'
  } >> "$GITHUB_STEP_SUMMARY"
fi

if [ "$MODE" = "--assert" ]; then
  fail=0
  want_susfs=0
  [ "${SUSFS_CI:-N/A}" != 'N/A' ] && want_susfs=1
  [ "${SUSFS_DEV:-false}" = 'true' ] && want_susfs=1
  if [ "$want_susfs" = "1" ]; then
    v="$(get CONFIG_KSU_SUSFS)"
    if [ "$v" != 'y' ]; then
      echo "::error title=SUSFS 未编进内核::请求了 SUSFS，但 CONFIG_KSU_SUSFS=${v}（缺失=被 olddefconfig 丢弃）"
      grep -nE 'KSU' "$CONF" 2>/dev/null | head -20
      fail=1
    fi
  fi
  if [ "${SCHED_HMBIRD:-false}" = 'true' ] && [ "${SUP_HMBIRD:-1}" != '0' ]; then
    v="$(get CONFIG_HMBIRD_SCHED)"
    [ "$v" = 'y' ] || { echo "::error title=风驰未编进内核::CONFIG_HMBIRD_SCHED=${v}"; fail=1; }
  fi
  [ "$fail" = "0" ] && echo "\n断言通过：请求的功能都在配置里落地了"
  exit "$fail"
fi
exit 0