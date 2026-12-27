#!/system/bin/sh
# Ace 5 真机取证一键采集（MT 终端 / adb shell，提示符用 #，不要套 su -c）
# 用法：把本脚本推到手机后 sh kf-collect.sh，产物 /sdcard/kf.tar.gz
D=/sdcard/kf
rm -rf $D; mkdir -p $D

# 1. 设备与内核
uname -a                                  > $D/uname.txt
getprop ro.product.device                 >> $D/uname.txt
getprop ro.build.fingerprint              >> $D/uname.txt
getprop ro.build.version.release          >> $D/uname.txt
cat /proc/cmdline                         > $D/cmdline.txt

# 2. 内核配置（真值来源，最关键）
for p in /proc/config.gz /sys/kernel/config.gz; do
  [ -f "$p" ] && zcat "$p" > $D/config.txt 2>/dev/null && break
done

# 3. 内核符号表（判符号有无的唯一硬证据）
cat /proc/kallsyms                        > $D/kallsyms.txt

# 4. 运行内核 BTF（结构体布局真值）
cp -f /sys/kernel/btf/vmlinux             $D/vmlinux.btf 2>/dev/null

# 5. CPU / 调度拓扑（簇划分、频率档）
for c in /sys/devices/system/cpu/cpu[0-9]*/topology; do
  n=${c%/topology}; n=${n##*/}
  echo "$n core=$(cat $c/core_id 2>/dev/null) cluster=$(cat $c/cluster_id 2>/dev/null)" \
       "cap=$(cat $n/cpu_capacity 2>/dev/null) max=$(cat $n/cpufreq/cpuinfo_max_freq 2>/dev/null)"
done                                        > $D/cpu_topology.txt 2>&1
for p in /sys/devices/system/cpu/cpufreq/policy*; do
  echo "${p##*/} cpus=$(cat $p/affected_cpus 2>/dev/null) gov=$(cat $p/scaling_governor 2>/dev/null)"
  echo "  freq=$(cat $p/scaling_available_frequencies 2>/dev/null)"
done                                        > $D/cpufreq.txt 2>&1

# 6. 模块现状
lsmod                                     > $D/lsmod.txt
cat /proc/modules                         > $D/proc_modules.txt
ls -l /vendor/lib/modules /vendor_dlkm/lib/modules > $D/modules_dir.txt 2>&1

# 7. 风驰 / sched_ext 运行态
ls -la /sys/kernel/sched_ext/             > $D/sched_ext.txt 2>&1
cat /sys/kernel/debug/sched_ext/*        >> $D/sched_ext.txt 2>&1
cat /proc/sched_debug                     > $D/sched_debug.txt 2>&1

# 8. dmesg
dmesg                                     > $D/dmesg.txt 2>&1

# 9. 关键模块本体（判定 UND 用，缺一不可）
mkdir -p $D/mods
for m in oplus_bsp_sched_ext sched_walt oplus_bsp_sched_assist oplus_bsp_game_opt \
         oplus_bsp_qos_sched sched_penalty minidump; do
  for d in /vendor/lib/modules /vendor_dlkm/lib/modules /system/lib/modules; do
    [ -f "$d/$m.ko" ] && cp -f "$d/$m.ko" $D/mods/ && break
  done
done
for m in oplus_bsp_sched_ext sched_walt; do
  cp -f /sys/kernel/btf/$m $D/mods/$m.btf 2>/dev/null
done

# 10. boot 分区关键三段（打包模板来源：header / vbmeta / AVBf footer）
B=$(ls /dev/block/by-name/boot /dev/block/bootdevice/by-name/boot 2>/dev/null | head -1)
ls -l /dev/block/by-name/ | grep -i boot    > $D/boot_parts.txt 2>&1
if [ -n "$B" ]; then
  SZ=$(blockdev --getsize64 "$B")
  KS=$(od -An -tu4 -j8 -N4 "$B" | tr -d ' ')
  VB=$(( ((4096 + KS + 4095) / 4096) * 4096 ))
  {
    echo "boot=$B size=$SZ kernel_size=$KS vbmeta@=$VB"
  } >> $D/boot_parts.txt
  dd if="$B" of=$D/boot_hdr.bin    bs=4096 count=1
  dd if="$B" of=$D/boot_vbmeta.bin bs=1 skip=$VB count=8192
  dd if="$B" of=$D/boot_tail.bin   bs=1 skip=$((SZ - 8192)) count=8192
fi

# 11. 打包
cd /sdcard && tar czf kf.tar.gz kf && ls -l /sdcard/kf.tar.gz

# 12. 自检（每项应 > 0 字节）
echo "---- 自检 ----"
for f in config.txt kallsyms.txt vmlinux.btf cpu_topology.txt lsmod.txt dmesg.txt \
         boot_hdr.bin boot_vbmeta.bin boot_tail.bin; do
  s=$(wc -c < $D/$f 2>/dev/null || echo 0)
  echo "$f = $s"
done
echo "mods/ = $(ls $D/mods 2>/dev/null | wc -l) 个"
