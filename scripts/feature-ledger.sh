#!/usr/bin/env bash
# 功能台账：把“表单/仓库变量请求了什么”与“内核里实际生效什么”逐项摊开
# 用法:
#   feature-ledger.sh            # 打印全量功能表
#   feature-ledger.sh --assert   # 断言：请求了 SUSFS / 风驰就必须真的编进 .config，否则退出 1
set -uo pipefail

MODE="${1:-table}"

CONF=""
for f in \
  kernel_workspace/kernel_platform/common/out/.config \
  kernel_workspace/kernel_platform/common/.config \
  kernel_workspace/kernel_platform/msm-kernel/out/.config \
  out/.config \
  .config ; do
  if [ -f "$f" ]; then CONF="$f"; break; fi
done
if [ -z "$CONF" ]; then
  for f in $(find . -maxdepth 6 -name .config -type f 2>/dev/null | head -5); do CONF="$f"; break; done
fi

echo "配置文件: ${CONF:-未找到}"

get() {
  [ -n "$CONF" ] || { printf '%s' '?'; return; }
  local v
  v="$(grep -E "^$1=" "$CONF" | tail -1 | cut -d= -f2-)"
  if [ -n "$v" ]; then
    printf '%s' "$v"
  elif grep -qxE "# $1 is not set" "$CONF"; then
    printf '%s' 'n'
  else
    printf '%s' '-'
  fi
}

row() {
  local feat="$1" reqv="$2" syms="$3"
  local eff
  if [ -z "$syms" ]; then
    eff='--(未绑定配置)'
  else
    local s out=""
    for s in $syms; do out="${out}${s}=$(get "CONFIG_${s}") "; done
    eff="$out"
  fi
  printf '%-24s %-14s %-26s %s\n' "$feat" "$reqv" "${syms:--}" "$eff"
}

printf '\n%-24s %-14s %-26s %s\n' '功能' '请求值' '配置符号' '实际'
printf '%s\n' '------------------------------------------------------------------------------------'

row 'SU_MANAGER 管理器'  "${SU_MANAGER:-未设}"    'KSU'
row 'SUSFS 来源'         "${SUSFS_CI:-未设}"       'KSU_SUSFS'
row 'SUSFS-DEV'          "${SUSFS_DEV:-未设}"      'KSU_SUSFS'
row '风驰 HMBIRD'        "${SCHED_HMBIRD:-未设}"   'HMBIRD_SCHED'
row 'BBRv1'              "${CCM:-未设}"            'TCP_CONG_BBR'
row 'BBRv3'              "${CCM:-未设}"            'TCP_CONG_BBR3'
row 'ZRAM'               "${ZRAM:-未设}"           'ZRAM ZRAM_WRITEBACK'
row 'LZ4 升级'           "${LZ4_UPDATE:-未设}"     'LZ4_COMPRESS LZ4HC_COMPRESS'
row 'NoMount'            "${NOMOUNT:-未设}"        ''
row 'LSM_BBG 基带保护'   "${LSM_BBG:-未设}"        ''
row 'NETFILTER 拓展'     "${NETFILTER:-未设}"      ''
row 'Unicode 绕过修复'   "${UNICODE_BYPASS:-未设}" ''
row 'DroidSpaces'        "${DROID_SPACES:-未设}"   ''
row 'Re-Kernel'          "${RE_KERNEL:-未设}"      ''
row 'KPM/KPN'            "${KPM:-未设}"            ''
row '热切换'             "${HOT_SWITCH:-未设}"     ''
row 'MODVERSIONS(厂商模块)' 'y(强制)'              'MODVERSIONS MODULE_UNLOAD MODULES'
row 'CFI(厂商模块)'      '跟随原厂'                'CFI_CLANG'

printf '\n--- 产物与版本 ---\n'
IMG=""
for f in kernel_workspace/kernel_platform/common/out/arch/arm64/boot/Image \
         out/arch/arm64/boot/Image AnyKernel3/Image ; do
  if [ -f "$f" ]; then IMG="$f"; break; fi
done
if [ -n "$IMG" ]; then
  echo "Image: $IMG  $(stat -c%s "$IMG" 2>/dev/null || echo '?') B"
  echo "sha256: $(sha256sum "$IMG" | cut -c1-16)"
  echo "版本串: $(grep -ao 'Linux version [^ ]*' "$IMG" 2>/dev/null | head -1)"
else
  echo "Image: 未找到"
fi
if [ -d AnyKernel3 ]; then
  echo "AK3 内核模块数: $(find AnyKernel3 -name '*.ko' 2>/dev/null | wc -l)"
  echo "AK3 do.modules: $(grep -m1 '^do.modules=' AnyKernel3/anykernel.sh 2>/dev/null || echo '未设置')"
  if [ -f AnyKernel3/modules/hotswitch.zip ]; then echo "热切换模块: 已内置"; fi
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
  if [ "${SUSFS_CI:-N/A}" != 'N/A' ]; then want_susfs=1; fi
  if [ "${SUSFS_DEV:-false}" = 'true' ]; then want_susfs=1; fi
  if [ "$want_susfs" = '1' ]; then
    v="$(get CONFIG_KSU_SUSFS)"
    if [ "$v" != 'y' ]; then
      echo "::error title=SUSFS 未编进内核::请求了 SUSFS，但 CONFIG_KSU_SUSFS=${v}（缺失=被 olddefconfig 丢弃）"
      grep -nE 'KSU' "$CONF" 2>/dev/null | head -20 || true
      fail=1
    fi
  fi
  if [ "${SCHED_HMBIRD:-false}" = 'true' ] && [ "${SUP_HMBIRD:-1}" != '0' ]; then
    v="$(get CONFIG_HMBIRD_SCHED)"
    if [ "$v" != 'y' ]; then
      echo "::error title=风驰未编进内核::CONFIG_HMBIRD_SCHED=${v}"
      fail=1
    fi
  fi
  if [ "$fail" = '0' ]; then echo ""; echo "断言通过：请求的功能都在配置里落地了"; fi
  exit "$fail"
fi
exit 0
