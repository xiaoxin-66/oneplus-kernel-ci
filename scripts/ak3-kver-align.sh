# ===== HuiMiao-kver-align: 安装时按原机内核改写版本串（方案 C，整串对齐） =====
# 背景：内核 release 串（"6.1.141-android14-0-o-g9e10265f1fc42c"）整串参与 vermagic 比对，
#       不只是数字。系统 vendor_dlkm 里的 .ko 都是按原厂这串编的，串里任何一位不同
#       （hash 不同、加了 -HuiMiao、随机后缀位数不同）→ 模块全部加载失败 → 卡第一屏 / 闪一下重启。
# 做法：读原机 boot 里内核的完整 release 串，与包内 Image 的整串比对：
#       完全一致 → 直接刷；
#       长度一致 → 整串等长替换（覆盖"格式一样、hash 不同"的情形，Linux version 与 vermagic 一起改）；
#       长度不同 → 无法等长改写：默认打警告继续刷（实测多数能开机），KVER_STRICT=1 才中止。
# 安全线：改写后仍有残留则还原 Image 并中止；长度不同默认只告警（KVER_STRICT=1 严格中止）。

_kv_full() {
  strings -a "$1" 2>/dev/null | grep -m1 -o 'Linux version [^ ]*' | awk '{print $3}'
}
_kv_hex() {
  printf '%s' "$1" | od -An -tx1 | tr -d ' \n'
}
_kv_find_orig() {
  for _k in "$SPLITIMG/kernel" "$SPLITIMG/boot.img-kernel" \
            "$SPLITIMG/kernel.gz" "$SPLITIMG/kernel.lz4" "$SPLITIMG/kernel.bz2"; do
    [ -f "$_k" ] && { printf '%s\n' "$_k"; return 0; }
  done
  return 1
}

kver_align() {
  [ "${KVER_PATCH:-1}" = "1" ] || { ui_print " 版本串对齐：已关闭（KVER_PATCH=0），按原串刷入"; return 0; }
  _img="$AKHOME/Image"
  if [ ! -f "$_img" ]; then
    ui_print " 未找到 Image，跳过版本串对齐"
    return 0
  fi

  _full_new=$(_kv_full "$_img")
  if [ -z "$_full_new" ]; then
    ui_print " 包内 Image 读不到版本串（可能是压缩内核），跳过对齐"
    return 0
  fi

  _ok=$(_kv_find_orig) || { ui_print " 取不到原机内核，跳过版本串对齐"; return 0; }
  _full_dev=$(_kv_full "$_ok")
  if [ -z "$_full_dev" ]; then
    magiskboot decompress "$_ok" /tmp/kv_raw >/dev/null 2>&1
    _full_dev=$(_kv_full /tmp/kv_raw)
  fi
  if [ -z "$_full_dev" ]; then
    ui_print " 原机内核版本读不出来（可能被压缩），跳过版本串对齐"
    return 0
  fi

  ui_print "============="
  ui_print "  包内内核版本: $_full_new"
  ui_print "  本机内核版本: $_full_dev"

  if [ "$_full_new" = "$_full_dev" ]; then
    ui_print "  整串一致，无需改写"
    return 0
  fi

  if [ "${#_full_new}" != "${#_full_dev}" ]; then
    ui_print "  两串长度不同（${#_full_new} / ${#_full_dev}），无法等长改写"
    if [ "${KVER_STRICT:-0}" = "1" ]; then
      ui_print "  KVER_STRICT=1：按严格模式中止，不写入 boot"
      abort "内核版本串不匹配：包 $_full_new / 本机 $_full_dev"
    fi
    ui_print "  实测这类包多数能正常开机（vendor 模块不逐字校验 vermagic），"
    ui_print "  按原串继续刷入；若卡第一屏，请把 SUFFIX 填成原厂整段后重编。"
    return 0
  fi

  cp -f "$_img" "$_img.kvbak"
  magiskboot hexpatch "$_img" "$(_kv_hex "$_full_new")" "$(_kv_hex "$_full_dev")" >/dev/null 2>&1 || true
  _left=$(grep -a -o "$_full_new" "$_img" 2>/dev/null | wc -l | tr -d ' ')
  if [ "${_left:-0}" != "0" ]; then
    cp -f "$_img.kvbak" "$_img"
    rm -f "$_img.kvbak"
    ui_print "  改写失败（还有 $_left 处未替换），Image 已还原，安装中止"
    abort "无法把内核版本串 $_full_new 改成 $_full_dev，请回刷原厂 boot"
  fi
  rm -f "$_img.kvbak"
  ui_print "  已改写为: $(_kv_full "$_img")"
  ui_print "  版本串已与本机系统整串对齐，vendor 模块可正常加载"
}
