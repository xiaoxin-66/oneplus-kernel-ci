# ===== HuiMiao-extra-modules: 随包安装额外模块 =====
# 由构建流程追加到 anykernel.sh 末尾：
#   1) 热切换模块（modules/hotswitch.zip）强制安装，不询问、不可跳过
#   2) 其余模块（ZRAM 等）刷入后询问一次，音量上跳过 / 音量下安装
# 文案：方框 + 项目符号，框线统一 52 列（中文按两列算），TWRP / ksud 都能对齐
_mm_installer() {
  for _p in /data/adb/ksud /data/adb/ksu/bin/ksud /data/adb/sukisu/ksud; do
    [ -f "$_p" ] && { echo "$_p"; return 0; }
  done
  command -v magisk >/dev/null 2>&1 && { echo "magisk"; return 0; }
  return 1
}
_mm_install() {
  _z="$1"
  _ins=$(_mm_installer) || return 2
  if [ "$_ins" = "magisk" ]; then
    magisk --install-module "$_z" >/dev/null 2>&1
  else
    "$_ins" module install "$_z" >/dev/null 2>&1
  fi
}

if [ -d "$AKHOME/modules" ]; then
  # ---------- 1) 热切换模块：强制安装 ----------
  if [ -f "$AKHOME/modules/hotswitch.zip" ]; then
    ui_print "   ┌ 随包模块 ──────────────────────────────────────"
    ui_print "   │ · 内核热切换  hotswitch.zip  (必装)"
    if _mm_install "$AKHOME/modules/hotswitch.zip"; then
      ui_print "   │ √ 热切换已安装（管理器里可切内核）"
    else
      ui_print "   │ × 没找到 ksud / magisk，装不上"
      ui_print "   │   开机后到管理器里手动装 hotswitch.zip"
      for _d in /sdcard/Download /data/media/0/Download /tmp; do
        [ -d "$_d" ] && [ -w "$_d" ] && cp -f "$AKHOME/modules/hotswitch.zip" "$_d/" 2>/dev/null && ui_print "   │   已复制到 $_d/hotswitch.zip" && break
      done
    fi
  fi

  # ---------- 2) 其余模块：询问一次 ----------
  _rest=""
  for _z in "$AKHOME"/modules/*.zip; do
    [ -e "$_z" ] || continue
    case "$(basename "$_z")" in hotswitch.zip) continue;; esac
    _rest="$_rest $_z"
  done
  if [ -n "$_rest" ]; then
    [ -f "$AKHOME/modules/hotswitch.zip" ] || ui_print "   ┌ 随包模块 ──────────────────────────────────────"
    for _z in $_rest; do
      ui_print "   │ · 可选  $(basename "$_z")"
    done
    ui_print "   ├────────────────────────────────────────────────"
    ui_print "   │   音量下 = 一起装上    音量上 = 只留热切换"
    ui_print "   │   正在等按键 ..."
    _key=""
    while [ "$_key" = "" ]; do
      _key=$(getevent -qlc 1 | awk '{ print $3 }' | grep 'KEY_VOLUME')
      sleep 0.2
    done
    if [ "$_key" = "KEY_VOLUMEDOWN" ]; then
      for _z in $_rest; do
        ui_print "   · 正在安装 $(basename "$_z") ..."
        if _mm_install "$_z"; then
          ui_print "   │ √ $(basename "$_z") 装好了"
        else
          ui_print "   │ × $(basename "$_z") 装失败（没有 ksud / magisk）"
          break
        fi
      done
    else
      ui_print "   │ · 已跳过可选模块"
    fi
    ui_print "   └────────────────────────────────────────────────"
  elif [ -f "$AKHOME/modules/hotswitch.zip" ]; then
    ui_print "   └────────────────────────────────────────────────"
  fi
fi
