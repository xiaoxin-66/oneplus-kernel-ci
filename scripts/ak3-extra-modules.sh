# ===== HuiMiao-extra-modules: 随包安装额外模块 =====
# 由构建流程追加到 anykernel.sh 末尾：
#   1) 热切换模块（modules/hotswitch.zip）强制安装，不询问、不可跳过
#   2) 其余模块（ZRAM 等）刷入后询问一次，音量上跳过 / 音量下安装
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
    ui_print "============="
    ui_print " 安装内核热切换模块（必装）..."
    if _mm_install "$AKHOME/modules/hotswitch.zip"; then
      ui_print " 热切换模块安装完成"
    else
      ui_print " 热切换模块安装失败：未找到 ksud / magisk"
      ui_print " 内核已刷入，开机后到管理器里手动安装 hotswitch.zip"
      for _d in /sdcard/Download /data/media/0/Download /tmp; do
        [ -d "$_d" ] && [ -w "$_d" ] && cp -f "$AKHOME/modules/hotswitch.zip" "$_d/" 2>/dev/null && ui_print " 已复制到 $_d/hotswitch.zip" && break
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
    ui_print "============="
    ui_print " 发现可选模块："
    for _z in $_rest; do ui_print "  - $(basename "$_z")"; done
    ui_print "-----------------"
    ui_print " 音量上键：跳过安装（内核照常刷入）"
    ui_print " 音量下键：安装这些模块"
    ui_print "============="
    _key=""
    while [ "$_key" = "" ]; do
      _key=$(getevent -qlc 1 | awk '{ print $3 }' | grep 'KEY_VOLUME')
      sleep 0.2
    done
    if [ "$_key" = "KEY_VOLUMEDOWN" ]; then
      for _z in $_rest; do
        ui_print " 安装 $(basename "$_z") ..."
        if _mm_install "$_z"; then
          ui_print " 安装完成"
        else
          ui_print " 安装失败（没有 ksud / magisk）"
          break
        fi
      done
    else
      ui_print " 已跳过可选模块（内核与热切换模块已处理好）。"
    fi
  fi
fi
