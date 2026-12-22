SKIPUNZIP=0

ui_print "=================================================="
ui_print "           内核热切换 · HuiMiao / 灰渺"
ui_print "=================================================="
ui_print " 模块内置本次构建的内核镜像"
ui_print " 安装完成后，在模块页面点「执行」即可切换内核"
ui_print " 切换后重启生效，无需重刷 AK3 / 无需进 recovery"
ui_print ""
ui_print " 前提：本机已用我们的 AK3 刷过一次内核"
ui_print "       （boot 分区 AVB 校验已处理）"
ui_print ""

set_perm_recursive $MODPATH 0 0 0755 0644
set_perm_recursive $MODPATH/bin 0 0 0755 0755

ui_print "- 内核镜像：$(du -h $MODPATH/kernel 2>/dev/null | cut -f1)"
ui_print "- 版本：@VERSION@"
ui_print "- 安装完成，去模块页面点「执行」吧"
