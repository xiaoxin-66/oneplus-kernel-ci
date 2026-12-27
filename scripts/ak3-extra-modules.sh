# ===== HuiMiao-extra-modules: 随包安装额外模块 =====
# 由构建流程追加到 anykernel.sh 末尾：
#   ZRAM 等可选模块刷入后询问一次，音量下安装 / 音量上跳过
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
  _rest=""
  for _z in "$AKHOME"/modules/*.zip; do
    [ -e "$_z" ] || continue
    _rest="$_rest $_z"
  done
  if [ -n "$_rest" ]; then
    ui_print "   ┌ 随包模块 ──────────────────────────────────────"
    for _z in $_rest; do
      ui_print "   │ · 可选  $(basename "$_z")"
    done
    ui_print "   ├────────────────────────────────────────────────"
    ui_print "   │   音量下 = 一起装上    音量上 = 跳过"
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
  fi
fi
