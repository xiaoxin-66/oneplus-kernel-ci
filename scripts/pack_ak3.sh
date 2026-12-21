#!/bin/bash
set -e
source "$(dirname "$0")/../lib/common.sh"

DEVICE_KEY="$(norm_device "${1:-}")"
[ -n "$DEVICE_KEY" ] || DEVICE_KEY="${1:-Unknown}"
DEVICE_LABEL="$(device_cn "$DEVICE_KEY")"
CODENAME="${2:-unknown}"
SU="$(norm_su "${3:-None}")"
PATCH_DTBO="$(norm_bool "${4:-跳过}")"

ART="${ARTIFACT_DIR:?ARTIFACT_DIR 未设置，请先运行 build.sh}"
KROOT="${KROOT:?KROOT 未设置}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/output"
mkdir -p "$OUT"

[ -f "$ART/Image.gz" ] || fail "缺少 Image.gz，无法打包"

# ---------- 拉取 AK3 骨架 ----------
WORK="$(mktemp -d)"
info "获取 AnyKernel3 模板"
if ! git clone --depth 1 https://github.com/osm0sis/AnyKernel3.git "$WORK/ak3" 2>/dev/null; then
  fail "AnyKernel3 模板下载失败"
fi
rm -rf "$WORK/ak3/.git" "$WORK/ak3/README.md"

cp "$ART/Image.gz" "$WORK/ak3/Image.gz"
if [ "$PATCH_DTBO" = "true" ] && [ -f "$ART/dtbo.img" ]; then
  cp "$ART/dtbo.img" "$WORK/ak3/dtbo.img"
  info "将替换 dtbo.img(已开启风险项)"
fi

BUILD_TIME="$(date '+%Y-%m-%d %H:%M')"
VER="${KERNEL_VERSION:-unknown}"
SU_DISPLAY="$SU"
# 以实际集成结果为准：请求了但集成失败，界面不能显示已集成
if [ "$SU" = "None" ] || [ "${SU_OK:-1}" = "0" ]; then
  SU_DISPLAY="无(纯净内核)"
else
  [ "${SUSFS_OK:-0}" = "1" ] && SU_DISPLAY="$SU + SUSFS"
fi

# ---------- 刷入时显示的文本 ----------
cat > "$WORK/ak3/anykernel.sh" << 'AK3EOF'
### AnyKernel3 Ramdisk Mod Script
### 一加定制内核 / oneplus-kernel-ci

properties() { '
kernel.string=OnePlus Custom Kernel (@SU@ / @KVER@)
do.devicecheck=0
do.modules=0
do.systemless=1
do.cleanup=1
do.cleanuponabort=0
device.name1=
supported.versions=
supported.patchlevels=
supported.vendorpatchlevels=
'; }

block=/dev/block/bootdevice/by-name/boot;
is_slot_device=auto;
ramdisk_compression=auto;
patch_vbmeta_flag=auto;

. tools/ak3-core.sh;

ui_print " ";
ui_print "================================================";
ui_print "          一加定制内核  刷 入 程 序";
ui_print "================================================";
ui_print " ";
ui_print "  机型       : @DEVICE@";
ui_print "  代号       : @CODENAME@";
ui_print "  内核版本   : @KVER@";
ui_print "  Root 方案  : @SU@";
ui_print "  制作人     : HuiMiao";
ui_print "  构建时间   : @BTIME@";
ui_print " ";
ui_print "  [!] 刷机前请务必确认当前系统固件版本与";
ui_print "    本内核匹配，并已备份原厂 boot 分区。";
ui_print " ";

ui_print "- 正在校验系统分区与槽位 ...";
if [ ! -e "$block" ] && [ -e /dev/block/by-name/boot ]; then
  block=/dev/block/by-name/boot;
  ui_print "  已自动切换分区路径";
fi
if [ -e "$block" ]; then
  ui_print "  目标分区存在: $block"
else
  ui_print "  [!] 未找到 $block";
  ui_print "  可能分区布局不同，为安全起见终止刷入";
  abort
fi
ui_print "  当前槽位: $(getprop ro.boot.slot_suffix 2>/dev/null)";
ui_print " ";

ui_print "- 正在解包原始 boot 镜像 ...";
dump_boot;
ui_print "  解包完成";
ui_print " ";

ui_print "- 正在写入新内核 ...";
write_boot;
ui_print "  内核写入完成";
ui_print " ";

ui_print "- 正在处理 vbmeta / AVB 校验标记 ...";
ui_print "  vbmeta 处理策略: auto";
ui_print " ";

ui_print "- 正在清理临时文件 ...";
ui_print " ";

# ------------------------------------------------------------
# 作者频道
# ------------------------------------------------------------
key_wait() {
  _t="${1:-20}"
  _el=0
  while [ "$_el" -lt "$_t" ]; do
    if command -v timeout >/dev/null 2>&1; then
      _ev=$(timeout 5 getevent -qlc 1 2>/dev/null)
    else
      _ev=$(getevent -qlc 1 2>/dev/null)
    fi
    case "$_ev" in
      *KEY_VOLUMEUP*)   echo up;    return 0;;
      *KEY_VOLUMEDOWN*) echo down;  return 0;;
      *KEY_POWER*)      echo power; return 0;;
    esac
    _el=$((_el + 5))
  done
  echo timeout
}

QQ_BADGE="HX00000OvO"
TG_BADGE="@OnePlusXingQiu"

ui_print "================================================";
ui_print "                 作 者 频 道";
ui_print "================================================";
ui_print "  是否前往作者总频道？";
ui_print "    音量上 = 前往";
ui_print "    音量下 = 跳过";
ui_print "    电源键 = 退出";
ui_print "    20 秒无操作按跳过处理";
ui_print " ";

_k1=$(key_wait 20)

case "$_k1" in
  up)
    ui_print " ";
    ui_print "- 请选择频道";
    ui_print "    音量上 = QQ 频道";
    ui_print "    音量下 = TG 频道（需要 VPN）";
    ui_print "    电源键（锁屏键）= 退出";
    ui_print " ";
    _k2=$(key_wait 30)
    case "$_k2" in
      up)
        ui_print " ";
        ui_print "  QQ 频道：一加星球";
        ui_print "  频道号：$QQ_BADGE";
        ui_print "  重启后在 QQ「频道」里搜索该频道号";
        ;;
      down)
        ui_print " ";
        ui_print "  TG 频道：一加星球（需要 VPN）";
        ui_print "  频道：$TG_BADGE";
        ui_print "  重启后先连 VPN，再在 Telegram 搜索该频道";
        ;;
      power)
        ui_print "  已按电源键退出频道菜单";
        ;;
      *)
        ui_print "  无操作，已退出频道菜单";
        ;;
    esac
    ;;
  power)
    ui_print "  已按电源键退出频道菜单";
    ;;
  *)
    ui_print "  已跳过频道跳转";
    ;;
esac

ui_print " ";
ui_print "  提示：recovery 内无法打开 QQ / TG，";
ui_print "        请重启后按上面的频道号手动搜索。";
ui_print " ";

ui_print "================================================";
ui_print "              刷 入 完 成";
ui_print "================================================";
ui_print "  制作人：HuiMiao";
ui_print "  请重启设备，首次开机会耗时较长。";
ui_print "  如卡开机，请回刷原厂 boot 恢复。";
ui_print " ";
ui_print "  重启命令: reboot system";
ui_print " ";
AK3EOF

sed -i "s|@DEVICE@|$DEVICE_LABEL|g; s|@CODENAME@|$CODENAME|g; s|@KVER@|$VER|g; s|@SU@|$SU_DISPLAY|g; s|@BTIME@|${BUILD_TIME}|g; s|@PTIME@|${BUILD_TIME}|g" "$WORK/ak3/anykernel.sh"

if [ "$SU_DISPLAY" = "无(纯净内核)" ]; then
  SU_TAG="Pure"
elif [ "${SUSFS_OK:-0}" = "1" ]; then
  SU_TAG="${SU}-SUSFS"
else
  SU_TAG="$SU"
fi
ZIP="$OUT/AK3_${DEVICE_KEY}_${SU_TAG}_$(echo "$VER" | tr '.' '_')_$(date +%Y%m%d%H%M).zip"
info "生成刷入包"
(cd "$WORK/ak3" && zip -q -r "$ZIP" . -x '*.git*')

rm -rf "$WORK"
info "打包完成: $(basename "$ZIP")"
ls -lh "$ZIP"
