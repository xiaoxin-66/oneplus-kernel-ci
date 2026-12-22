#!/system/bin/sh
# 内核热切换 · HuiMiao / 灰渺
# 在管理器（SukiSU Nova / FinaSU / BaKaSU / KernelSU / Magisk）的模块页面点「执行」，
# 就会把本模块内置的内核镜像写进当前槽位的 boot 分区，无需重刷任何 zip。
#
# 前提：
#   1. 本机已经用我们的 AK3 刷过一次内核（boot 分区的 AVB 校验已经处理过）；
#   2. 管理器有 root 权限（模块「执行」按钮本身就是 root shell）。

MODDIR=${0%/*}
[ -f "$MODDIR/module.prop" ] || MODDIR=$(dirname "$0")
MODDIR=$(cd "$MODDIR" 2>/dev/null && pwd) || exit 1
BIN="$MODDIR/bin"
TMP=/data/local/tmp/hui_hot_switch
VER="@VERSION@"

log() { echo "[hot-switch] $*"; }

if [ ! -x "$BIN/magiskboot" ]; then
  log "❌ 缺少 bin/magiskboot，模块不完整，已停止（没有做任何写入）"
  exit 1
fi
if [ ! -f "$MODDIR/kernel" ]; then
  log "❌ 缺少内核镜像 kernel，已停止（没有做任何写入）"
  exit 1
fi

mkdir -p "$TMP" || exit 1
cd "$TMP" || exit 1

# ---------- 1. 定位 boot 分区（自动识别 A/B 槽位） ----------
SLOT=$(getprop ro.boot.slot_suffix)
if [ -z "$SLOT" ]; then
  S=$(getprop ro.boot.slot)
  [ -n "$S" ] && SLOT="_${S#_}"
fi
[ -z "$SLOT" ] && SLOT=""

BLOCK=""
for d in /dev/block/by-name /dev/block/bootdevice/by-name /dev/block/platform/soc/by-name /dev/block/platform/14700000.ufs/by-name; do
  if [ -e "$d/boot$SLOT" ]; then BLOCK="$d/boot$SLOT"; break; fi
done
if [ -z "$BLOCK" ] && [ -n "$SLOT" ]; then
  for d in /dev/block/by-name /dev/block/bootdevice/by-name; do
    if [ -e "$d/boot" ]; then BLOCK="$d/boot"; break; fi
  done
fi
if [ -z "$BLOCK" ]; then
  log "❌ 找不到 boot 分区，已停止（没有做任何写入）"
  exit 1
fi
log "目标分区：$BLOCK（槽位：${SLOT:-A-only}）"

# ---------- SELinux 上下文检查（Enforcing 下写 block 设备可能被 avc 拦） ----------
ENF=$(getenforce 2>/dev/null || echo Unknown)
CTX=$(ls -Z "$BLOCK" 2>/dev/null | awk '{$1=$1} {print $1}' || true)
log "SELinux：$ENF；分区上下文：${CTX:-读不到}"

# ---------- 2. 首次运行时备份当前 boot ----------
if [ ! -f "$TMP/boot-orig.img" ]; then
  if dd if="$BLOCK" of="$TMP/boot-orig.img" bs=1048576 2>/dev/null; then
    log "已备份当前 boot → $TMP/boot-orig.img"
  else
    log "⚠️ 备份失败，仍继续（请自行确保有 fastboot 刷机条件）"
  fi
fi

# ---------- 3. 取出当前 boot 并解包 ----------
rm -f boot.img new-boot.img kernel ramdisk.cpio* dtb extra* second kernel_dtb
if ! dd if="$BLOCK" of="$TMP/boot.img" 2>/dev/null; then
  log "❌ 读取 boot 分区失败，已停止（没有做任何写入）"
  [ "$ENF" = "Enforcing" ] && log "   SELinux 处于 Enforcing，可能是 avc 拦截：换 Magisk 管理器执行，或临时 setenforce 0 后再试"
  exit 1
fi

INFO=$("$BIN/magiskboot" unpack -h boot.img 2>&1)
echo "$INFO"
if [ ! -f kernel ]; then
  log "❌ 解包后没有 kernel（该机型内核可能不在 boot 分区），已停止（没有做任何写入）"
  exit 1
fi

# ---------- 4. 换成我们的内核（与 AK3 刷入一致：直接放原始 Image） ----------
cp "$MODDIR/kernel" ./kernel || { log "❌ 写入 kernel 失败，已停止"; exit 1; }

# ---------- 5. 重新打包 ----------
if ! "$BIN/magiskboot" repack boot.img new-boot.img; then
  log "❌ 重打包失败，已停止（没有做任何写入）"
  exit 1
fi

NEWSZ=$(stat -c %s new-boot.img 2>/dev/null || echo 0)
PARTSZ=$("$BIN/busybox" blockdev --getsize64 "$BLOCK" 2>/dev/null || echo 0)
if [ "$PARTSZ" -gt 0 ] && [ "$NEWSZ" -gt "$PARTSZ" ]; then
  log "❌ 新镜像 $NEWSZ 字节 > 分区容量 $PARTSZ 字节，已停止（没有做任何写入）"
  exit 1
fi

# ---------- 6. 写回分区 ----------
if ! dd if="$TMP/new-boot.img" of="$BLOCK" 2>/tmp/hui_dd.err; then
  ERR=$(cat /tmp/hui_dd.err 2>/dev/null)
  log "❌ 写入 boot 分区失败${ERR:+：$ERR}"
  if [ "$ENF" = "Enforcing" ]; then
    log "   当前 SELinux 是 Enforcing，很可能是域权限拦截（avc denial）。两种办法："
    log "   1) 换到 Magisk 管理器里点「执行」（magisk 域一般可写块设备）；"
    log "   2) 临时 setenforce 0 → 再点执行 → 结束立刻 setenforce 1 恢复。"
  fi
  exit 1
fi
sync

log "✅ 内核已切换：$VER"
log "   备份：$TMP/boot-orig.img"
log "   恢复：fastboot flash boot $TMP/boot-orig.img"
log "   请重启设备生效；首次开机耗时较长属正常。"
