#!/usr/bin/env bash
# OnePlus 16 的 soc-repo 分支缺少 OnePlus 15 里存在的一些 OPLUS 符号链接。
# 这里按 OnePlus 15 的链接表补上；目标不存在时跳过（对应特性可能已在 16 上移除）。
set -u

SOC_ROOT="${1:-kernel_platform/soc-repo}"
if [ ! -d "$SOC_ROOT" ]; then
  echo "ℹ️ 未找到 $SOC_ROOT，跳过 soc-repo 符号链接修复"
  exit 0
fi

LINKS=(
  "arch/arm64/boot/dts/vendor|../../../../../qcom/opensource/devicetree"
  "Documentation/devicetree/bindings|../../arch/arm64/boot/dts/vendor/bindings"
  "drivers/block/zram/hybridswap|../../../../../vendor/oplus/kernel/mm/hybridswap_zram/hybridswap"
  "drivers/dma-buf/heaps/aizerofs|../../../../../vendor/oplus/kernel/mm/aizerofs"
  "drivers/dma-buf/heaps/mm_boost_pool|../../../../../vendor/oplus/kernel/mm/mm_boost_pool"
  "drivers/power/oplus|../../../../vendor/oplus/kernel/charger"
  "drivers/soc/oplus/power|../../../../../vendor/oplus/kernel/power"
  "include/dt-bindings/arm/msm/qcom_dma_heap_dt_constants.h|../../../linux/qcom_dma_heap_dt_constants.h"
  "include/frame_boost|../../../vendor/oplus/kernel/cpu/sched/frame_boost"
  "include/freq_qos_arbiter/qos_arbiter.h|../../../../vendor/oplus/kernel/cpu/freq_qos_arbiter/qos_arbiter.h"
  "include/linux/bwmon.h|../../drivers/soc/qcom/dcvs/bwmon.h"
  "include/linux/bwmon_geas.h|../../../../vendor/oplus/kernel/cpu/geas/system/bwmon_geas.h"
  "include/linux/cpufreq_bouncing.h|../../../../vendor/oplus/kernel/cpu/cpufreq_bouncing/cpufreq_bouncing.h"
  "include/linux/debug_symbol.h|../../drivers/soc/qcom/debug_symbol.h"
  "include/linux/geas_ctrl.h|../../../../vendor/oplus/kernel/cpu/game_opt/geas_ctrl.h"
  "include/linux/osi_healthinfo.h|../../../../vendor/oplus/kernel/cpu/sched/sched_info/osi_healthinfo.h"
  "include/linux/osi_healthinfo.h|../../../../vendor/oplus/kernel/cpu/sched/sched_assist/osi_healthinfo.h"
  "include/linux/pogo_common.h|../../../../vendor/oplus/kernel/device_info/pogo_keyboard/pogo_common.h"
  "include/linux/sa_common.h|../../../../vendor/oplus/kernel/cpu/sched/sched_assist/sa_common.h"
  "include/linux/sa_common_struct.h|../../../../vendor/oplus/kernel/cpu/sched/sched_assist/sa_common_struct.h"
  "include/linux/sa_group.h|../../../../vendor/oplus/kernel/cpu/sched/sched_assist/sa_group.h"
  "include/linux/sa_oemdata.h|../../../../vendor/oplus/kernel/cpu/sched/sched_assist/sa_oemdata.h"
  "include/linux/sa_oemdata_mgr.h|../../../../vendor/oplus/kernel/cpu/sched/sched_assist/sa_oemdata_mgr.h"
  "include/linux/sched_assist.h|../../../../vendor/oplus/kernel/cpu/sched/sched_assist/sched_assist.h"
  "include/linux/task_overload.h|../../../../vendor/oplus/kernel/cpu/oplus_overload/task_overload.h"
  "include/linux/trace-dcvs.h|../../drivers/soc/qcom/dcvs/trace-dcvs.h"
  "include/linux/walt.h|../../kernel/sched/walt/walt.h"
  "include/mm_osvelte|../../../vendor/oplus/kernel/mm/mm_osvelte"
  "include/sched_assist|../../../vendor/oplus/kernel/cpu/sched/sched_assist"
  "include/soc/oplus/boot|../../../../../vendor/oplus/kernel/boot/include"
  "include/soc/oplus/device_info.h|../../../../../vendor/oplus/kernel/device_info/device_info/device_info.h"
  "include/soc/oplus/dfr|../../../../../vendor/oplus/kernel/dfr/include"
  "include/soc/oplus/dft|../../../../../vendor/oplus/kernel/dft/include"
  "include/soc/oplus/magcvr_notify.h|../../../../../vendor/oplus/kernel/device_info/magnetic_cover/magtransfer/magcvr_notify.h"
  "include/soc/oplus/system|../../../../../vendor/oplus/kernel/boot/include"
  "include/soc/oplus/touchpanel_event_notify.h|../../../../../vendor/oplus/kernel/touchpanel/touchpanel_notify/touchpanel_event_notify.h"
  "include/soc/oplus/ufs-oplus-dbg.h|../../../../../vendor/oplus/kernel/storage/storage_feature_in_module/common/ufs_oplus_dbg/ufs-oplus-dbg.h"
  "scripts/dtc/include-prefixes/arm64|../../../arch/arm64/boot/dts"
  "scripts/dtc/include-prefixes/dt-bindings|../../../include/dt-bindings"
  "scripts/dummy-tools/nm|ld"
  "scripts/dummy-tools/objcopy|ld"
)

for entry in "${LINKS[@]}"; do
  path="${entry%%|*}"
  target="${entry#*|}"
  dest="$SOC_ROOT/$path"
  if [ -e "$dest" ] || [ -L "$dest" ]; then
    continue
  fi
  dir=$(dirname "$dest")
  # 用 realpath -m 解析：soc-repo 里 include/soc/oplus 这种目录 16 可能整个没有，
  # 直接用 $dir/$target 判断会因为中间目录不存在而误判「目标不存在」。
  if [ -e "$(realpath -m "$dir/$target")" ]; then
    mkdir -p "$dir"
    ln -s "$target" "$dest"
    echo "✅ 补上 soc-repo/$path -> $target"
  else
    echo "ℹ️ 跳过 soc-repo/$path（目标不存在：$target）"
  fi
done
