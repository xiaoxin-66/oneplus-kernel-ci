# ===== HuiMiao-ak3-splash: AK3 刷入内核时同步刷入开机画面 =====
# 由构建流程追加到 anykernel.sh 末尾（在随包模块之前）。
# 仅当 AK3 包根目录带有 splash.img 时生效；镜像由构建流程按机型放入。
# 会写入 splash_a / splash_b（若存在），否则写 splash；绝不碰 splash_odm。
# 刷前会尝试把原分区备份到 /sdcard（不可写时跳过）。

_sp_find() {
  _sp_name="$1"
  for _sp_base in \
    /dev/block/by-name \
    /dev/block/bootdevice/by-name \
    /dev/block/platform/*/by-name \
    /dev/block/platform/*/*/by-name; do
    if [ -e "$_sp_base/$_sp_name" ]; then
      echo "$_sp_base/$_sp_name"
      return 0
    fi
  done
  return 1
}

_sp_flash_part() {
  _sp_part="$1"
  _sp_dev=$(_sp_find "$_sp_part") || _sp_dev=""
  [ -n "$_sp_dev" ] || return 1

  _sp_devsz=$(blockdev --getsize64 "$_sp_dev" 2>/dev/null || wc -c < "$_sp_dev" 2>/dev/null)
  if [ -n "$_sp_devsz" ] && [ "$_sp_imgsz" -gt "$_sp_devsz" ]; then
    ui_print "   │ × $_sp_part 分区小于镜像，跳过"
    _sp_fail=1
    return 0
  fi

  if [ -d /sdcard ] && [ -w /sdcard ]; then
    _sp_stamp=$(date +%Y%m%d_%H%M%S 2>/dev/null)
    [ -n "$_sp_stamp" ] || _sp_stamp=backup
    _sp_bak="/sdcard/${_sp_part}_backup_${_sp_stamp}.img"
    if dd if="$_sp_dev" of="$_sp_bak" bs=4096 2>/dev/null; then
      ui_print "   │ · 已备份 $_sp_part -> $_sp_bak"
    else
      ui_print "   │ · 备份 $_sp_part 失败，继续"
    fi
  else
    ui_print "   │ · /sdcard 不可写，跳过 $_sp_part 备份"
  fi

  _sp_isro=$(blockdev --getro "$_sp_dev" 2>/dev/null)
  blockdev --setrw "$_sp_dev" 2>/dev/null
  if dd if="$_sp_img" of="$_sp_dev" bs=4096 2>/dev/null; then
    ui_print "   │ √ 已写入 $_sp_part"
    _sp_flashed=1
  else
    ui_print "   │ × 写入 $_sp_part 失败"
    _sp_fail=1
  fi
  if [ "$_sp_isro" = "1" ]; then
    blockdev --setro "$_sp_dev" 2>/dev/null
  fi
  return 0
}

if [ -n "$AKHOME" ] && [ -s "$AKHOME/splash.img" ]; then
  _sp_img="$AKHOME/splash.img"
  _sp_imgsz=$(wc -c < "$_sp_img")
  _sp_flashed=0
  _sp_fail=0
  _sp_found=0

  ui_print "   ┌ 开机画面 ──────────────────────────────────────"
  for _sp_slot in a b; do
    if _sp_flash_part "splash_$_sp_slot"; then
      _sp_found=1
    fi
  done
  if [ "$_sp_found" = "0" ]; then
    if _sp_flash_part "splash"; then
      _sp_found=1
    fi
  fi

  if [ "$_sp_found" = "0" ]; then
    ui_print "   │ · 未找到 splash 分区，开机画面未刷入"
    ui_print "   └────────────────────────────────────────────────"
  elif [ "$_sp_flashed" = "1" ] && [ "$_sp_fail" = "0" ]; then
    ui_print "   └ 开机画面已写入"
  else
    ui_print "   └ 开机画面部分失败，见上方提示"
  fi
  sync
fi
