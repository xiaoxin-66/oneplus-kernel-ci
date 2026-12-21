#!/bin/bash
# 通用函数库
# 统一 UTF-8，避免中文机型名在 awk/sed 里触发 multibyte 警告
case "${LC_ALL:-}" in
  *UTF-8|*utf8|*UTF8) : ;;
  *) if locale -a 2>/dev/null | grep -qx 'C.utf8'; then export LC_ALL=C.utf8
     elif locale -a 2>/dev/null | grep -qx 'C.UTF-8'; then export LC_ALL=C.UTF-8; fi;;
esac
info() { printf '\033[32m[INFO]\033[0m %s\n' "$1"; }
warn() { printf '\033[33m[WARN]\033[0m %s\n' "$1"; }
fail() { printf '\033[31m[FAIL]\033[0m %s\n' "$1"; exit 1; }

# 从源码树 Makefile 读内核版本，输出 6.6.30 形式
kernel_version() {
  local d="${1:-.}"
  local v p s
  v=$(sed -n 's/^VERSION *= *//p' "$d/Makefile" | head -n1)
  p=$(sed -n 's/^PATCHLEVEL *= *//p' "$d/Makefile" | head -n1)
  s=$(sed -n 's/^SUBLEVEL *= *//p' "$d/Makefile" | head -n1)
  [ -n "$v" ] && [ -n "$p" ] && [ -n "$s" ] || { echo "unknown"; return; }
  echo "$v.$p.$s"
}

kernel_mm() { echo "$1" | cut -d. -f1,2; }

gen_suffix() { tr -dc 'a-z0-9' </dev/urandom | head -c 6; }

# 伪官方后缀：模仿 Android 官方内核构建串，如 android16-4-g7f3a9c2b18e5
gen_fake_suffix() {
  local rel="${1:-16}" n h
  n=$(( ( $(od -An -N1 -tu1 /dev/urandom) % 8 ) + 2 ))
  h=$(tr -dc '0-9a-f' </dev/urandom | head -c 12)
  printf 'android%s-%s-g%s' "$rel" "$n" "$h"
}

# 写 GITHUB_ENV
put_env() {
  [ -n "${GITHUB_ENV:-}" ] || return 0
  printf '%s=%s\n' "$1" "$2" >> "$GITHUB_ENV"
}

# ---------------- 分支挑选 ----------------
# 归一化：小写并去掉分隔符，便于用机型关键字匹配分支名
norm_name() { printf '%s' "$1" | tr 'A-Z' 'a-z' | tr -d '/_ .-'; }

# 按 Android 版本字母(b>v>u>t>s)与版本号排序，输出从优到劣
rank_branches() {
  awk -F'_' '{
    b=$0; l="";
    for(i=1;i<=NF;i++){ if($i=="b"||$i=="v"||$i=="u"||$i=="t"||$i=="s"){l=$i;break} }
    r=0
    if(l=="b")r=6; else if(l=="v")r=5; else if(l=="u")r=4; else if(l=="t")r=3; else if(l=="s")r=2
    ver="0"
    for(i=1;i<=NF;i++){ if($i==l && i<NF){ver=$(i+1); break} }
    split(ver,a,".")
    num=(a[1]+0)*10000+(a[2]+0)*100+(a[3]+0)
    printf "%d %06d %s\n", r, num, b
  }' | sort -rn -k1,1 -k2,2 | awk '{print $3}'
}

# pick_branch <机型关键字> <换行分隔的分支列表>
# 先选后缀精确匹配(机型名在分支末尾)，再选包含匹配，最后按版本排序兜底
pick_branch() {
  _kw=$(norm_name "$1")
  _exact=""; _loose=""
  while IFS= read -r _b; do
    [ -n "$_b" ] || continue
    _nb=$(norm_name "$_b")
    case "$_nb" in
      *"$_kw")  _exact="$_exact$_b"$'\n';;
      *"$_kw"*) _loose="$_loose$_b"$'\n';;
    esac
  done <<__EOF__
$2
__EOF__
  if [ -n "$_exact" ]; then printf '%s' "$_exact" | sed '/^$/d' | rank_branches | head -n1; return; fi
  if [ -n "$_loose" ]; then printf '%s' "$_loose" | sed '/^$/d' | rank_branches | head -n1; return; fi
  printf '%s\n' "$2" | sed '/^$/d' | rank_branches | head -n1
}

# ---------------- Root 管理器兜底集成 ----------------
# setup.sh 失败时(上游私有源不可达等)手动完成同等集成：
# 克隆管理器到 $KROOT/KernelSU，软链 drivers/kernelsu，写入 Makefile/Kconfig
ksu_manual_integrate() {
  local url="$1" branch="$2" root="$3"
  local drv="$root/drivers"
  [ -d "$drv" ] || { warn "无 drivers 目录，无法集成 Root"; return 1; }
  [ -f "$drv/Makefile" ] || { warn "无 drivers/Makefile，无法集成 Root"; return 1; }

  rm -rf "$root/KernelSU"
  if ! git clone --depth 1 --single-branch --branch "$branch" "$url" "$root/KernelSU" >/dev/null 2>&1; then
    git clone --depth 1 "$url" "$root/KernelSU" >/dev/null 2>&1 || { warn "克隆失败: $url"; return 1; }
  fi
  [ -d "$root/KernelSU/kernel" ] || { warn "克隆结果无 kernel/ 目录: $url"; rm -rf "$root/KernelSU"; return 1; }

  rm -f "$drv/kernelsu"
  if ! ln -sfn "$(realpath --relative-to="$drv" "$root/KernelSU/kernel" 2>/dev/null || echo "../KernelSU/kernel")" "$drv/kernelsu" 2>/dev/null; then
    cp -r "$root/KernelSU/kernel" "$drv/kernelsu" || { warn "软链/复制 drivers/kernelsu 失败"; return 1; }
  fi

  grep -q 'kernelsu' "$drv/Makefile" 2>/dev/null || printf '\nobj-$(CONFIG_KSU) += kernelsu/\n' >> "$drv/Makefile"
  if [ -f "$drv/Kconfig" ]; then
    if ! grep -q 'drivers/kernelsu/Kconfig' "$drv/Kconfig" 2>/dev/null; then
      # 与上游保持一致：插在最后一个 endmenu 之前，没有 endmenu 才放最前面
      local last
      last=$(grep -n '^endmenu' "$drv/Kconfig" | tail -n1 | cut -d: -f1)
      if [ -n "$last" ]; then
        sed -i "${last}i source \"drivers/kernelsu/Kconfig\"" "$drv/Kconfig"
      else
        sed -i '1i source "drivers/kernelsu/Kconfig"' "$drv/Kconfig"
      fi
    fi
  fi

  [ -e "$drv/kernelsu" ] || return 1
  info "兜底集成完成: $(basename "$url") @ $branch"
  return 0
}

# ---------------- 机型表驱动（全设备） ----------------
DEVICE_TABLE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/configs/devices.tsv"

# 读取表行：key 	 中文名 	 soc 	 branch_key 	 auto
device_rows() {
  [ -f "$DEVICE_TABLE" ] || return 0
  awk -F'\t' '!/^#/ && NF>=5 {print $1"\t"$2"\t"$3"\t"$4"\t"$5}' "$DEVICE_TABLE"
}

device_all_keys() { device_rows | cut -f1; }
device_all_labels() { device_rows | cut -f2; }
device_auto_keys() { device_rows | awk -F'\t' '$5=="1"{print $1}'; }

# 按内部标识或中文名查某一列(1=key 2=中文 3=soc 4=分支关键字)
device_field() {
  local q="$1" col="$2" rows
  rows="$(device_rows)"
  [ -n "$rows" ] || return 0
  printf '%s\n' "$rows" | awk -F'\t' -v q="$q" -v c="$col" 'tolower($1)==tolower(q){print $c; found=1; exit} END{if(!found) exit 1}' && return 0
  printf '%s\n' "$rows" | awk -F'\t' -v q="$q" -v c="$col" '$2==q{print $c; found=1; exit} END{if(!found) exit 1}' && return 0
  return 1
}

# 模糊归一化：中文名/英文名/别名 → 内部标识（取最长命中的分支关键字，越具体越优先）
norm_device() {
  local raw="$1"
  [ -n "$raw" ] || { echo ""; return; }
  case "$raw" in
    *自定义*|*Custom_Manifest*|*custom_manifest*) echo "Custom_Manifest"; return;;
  esac
  local k
  k="$(device_field "$raw" 1)" && { echo "$k"; return; }

  # 中文名/英文代号包含匹配，取最长命中；用 python 处理 UTF-8 最稳
  if command -v python3 >/dev/null 2>&1; then
    python3 - "$DEVICE_TABLE" "$raw" <<'__PY__'
import sys, re
table, raw = sys.argv[1], sys.argv[2]
strip = re.compile(r'[\s_\-·　]')
def norm(x): return strip.sub('', x).lower()
s = norm(raw)
best, blen = '', 0
try:
    with open(table, encoding='utf-8') as fh:
        for line in fh:
            if not line.strip() or line.startswith('#'):
                continue
            f = line.rstrip('\n').split('\t')
            if len(f) < 5:
                continue
            for cand in (f[1], f[3]):
                c = norm(cand)
                if c and c in s and len(c) > blen:
                    best, blen = f[0], len(c)
except FileNotFoundError:
    pass
print(best)
__PY__
    return
  fi

  # 无 python 时退回分支关键字匹配（纯 ASCII，足够覆盖英文输入）
  local s2
  s2="$(printf '%s' "$raw" | tr 'A-Z' 'a-z' | tr -d ' _-')"
  device_rows | awk -F'\t' -v s="$s2" 'index(s,tolower($4))>0{print $1; exit}'
}

device_cn() { local v; v="$(device_field "$1" 2)" && { echo "$v"; return; }; echo "$1"; }
device_soc() { device_field "$1" 3; }
device_branch_key() { device_field "$1" 4; }
device_repo() { local s; s="$(device_soc "$1")"; [ -n "$s" ] && echo "https://github.com/OnePlusOSS/android_kernel_oneplus_$s"; }

# 选项文本清洗：去掉括注与空格，便于中文选项精确匹配
plain_opt() {
  if command -v python3 >/dev/null 2>&1; then
    python3 - "$1" <<'__PO__'
import re, sys
s = sys.argv[1]
s = re.sub(r'[（(][^）)]*[）)]', '', s)
s = re.sub(r'[\s_·　]', '', s)
print(s.lower())
__PO__
  else
    printf '%s' "$1" | tr -d ' ()' | tr 'A-Z' 'a-z'
  fi
}

# 各类开关：接受 中英文/自动/跳过 等写法，输出 true|false
norm_bool() {
  local s; s="$(plain_opt "$1")"
  case "$s" in
    true|1|是|on|开启|打开|启用|自动|集成|替换|极速|浅克隆|fast) echo "true";;
    *) echo "false";;
  esac
}

# Root 管理器
norm_su() {
  local s; s="$(printf '%s' "$1" | tr 'A-Z' 'a-z' | tr -d ' ()' | sed 's/[（）。]//g')"
  case "$s" in
    *不集成*|*纯净*|*无root*|none|无|不|"") echo "None";;
    *suksu*|*suki*)                        echo "SukiSU";;
    *next*)                                echo "KernelSU-Next";;
    *kernelsu*)                            echo "KernelSU";;
    *)                                     echo "SukiSU";;
  esac
}

# 后缀模式：伪官方/纯随机/不加
norm_suffix_mode() {
  local s; s="$(plain_opt "$1")"
  case "$s" in
    纯随机|random|随机)            echo "random";;
    不加|无|none|官方|官方原版|不加后缀) echo "none";;
    *)                             echo "fake";;
  esac
}

# ---------------- 官方 manifest 选择 ----------------
# 在 kernel_manifest 仓库里挑选与机型匹配的 xml（优先 Android 新版本 _b 清单）
choose_manifest_xml() {
  local dir="$1" kw="$2" br="$3"
  command -v python3 >/dev/null 2>&1 || return 0
  python3 - "$dir" "$kw" "$br" <<'__PY__'
import os, re, sys
d, kw, br = sys.argv[1], sys.argv[2].lower(), sys.argv[3].lower()
strip = re.compile(r'[\s_\-.]')
def n(x): return strip.sub('', x).lower()
target = n(kw)
want_new = '_b_' in br or br.endswith('_b')
best, score = '', -1
for f in sorted(os.listdir(d)):
    if not f.endswith('.xml') or f.lower().startswith('jiugefacai'):
        continue
    base = n(f[:-4])
    sc = -1
    if n('oneplus' + kw) and n('oneplus' + kw) in base:
        sc = 100
    elif target and target in base:
        sc = 90
    if sc < 0:
        continue
    if want_new and base.endswith('b'):
        sc += 10
    if base.endswith('global'):
        sc -= 5
    if sc > score:
        best, score = f, sc
print(best)
__PY__
}
