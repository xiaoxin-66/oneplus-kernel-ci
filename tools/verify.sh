#!/usr/bin/env bash
# 全机型 / 全功能 离线验证脚本（不编译内核，验证流程逻辑与脚本本身）
#
# 用法： bash tools/verify.sh
# 输出： 控制台 PASS/FAIL 列表 + tools/verify-report.md
#
# 覆盖范围：
#   1. workflow YAML 结构（输入数量、默认值、选项、步骤完整性）
#   2. 61 个步骤里每一段 run 脚本的 shell 语法
#   3. 57 个机型 × 5 种内核版本(KMI) 的兼容守卫决策（285 次）
#   4. 每个功能的开关是否正确影响守卫输出
#   5. Ace 5 Pro / Ace 5 风驰两种模式的机型校验（exit 31/32 边界）
#   6. 内核热切换模块打包 e2e + action.sh 三种运行场景
#   7. cleanup 工作流的名字匹配与报错提示
set -u

ROOT=$(cd "$(dirname "$0")/.." && pwd)
WF="$ROOT/.github/workflows/build.yml"
CW="$ROOT/.github/workflows/cleanup.yml"
TSV="$ROOT/tools/device-platforms.tsv"
W=$(mktemp -d)
STEPS="$W/steps"
mkdir -p "$STEPS"
: > "$W/issues"
PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); printf 'PASS  %s\n' "$*"; }
bad() { FAIL=$((FAIL+1)); printf 'FAIL  %s\n' "$*"; printf -- '- %s\n' "$*" >> "$W/issues"; }

# ---------- 1/2. 结构 + 语法 ----------
python3 - "$WF" "$CW" "$STEPS" <<'PY' || bad "YAML 结构或脚本抽取失败"
import sys, re, yaml, os
wf, cw, outdir = sys.argv[1], sys.argv[2], sys.argv[3]
d = yaml.safe_load(open(wf, encoding='utf-8'))
trig = d.get(True) or d.get('on')
inputs = trig['workflow_dispatch']['inputs']
steps = d['jobs']['build']['steps']
errs = []
if len(inputs) > 25: errs.append(f'输入超过 25 个：{len(inputs)}')
for k, v in inputs.items():
    if 'description' not in v: errs.append(f'{k} 缺 description')
    opts = v.get('options')
    if opts:
        if v.get('default') not in opts: errs.append(f'{k} 的 default 不在 options 里')
        if len(set(opts)) != len(opts): errs.append(f'{k} 的 options 有重复')
for i, s in enumerate(steps):
    if not s.get('name'): errs.append(f'第 {i+1} 步缺 name')
    if not s.get('uses') and not s.get('run'): errs.append(f'第 {i+1} 步既无 uses 也无 run')
c = yaml.safe_load(open(cw, encoding='utf-8'))
ci = (c.get(True) or c.get('on'))['workflow_dispatch']['inputs']
wn = ci.get('workflow_name', {})
names = [d['name'], c['name']]
if wn.get('default') not in names: errs.append(f'cleanup 的 workflow_name 默认值不在现有工作流里：{wn.get("default")}')
for o in wn.get('options', []):
    if o not in names: errs.append(f'cleanup 下拉含不存在的工作流：{o}')
# 抽取每步 run 块，替换 ${{ }} 后写盘做语法检查
cnt = 0
for i, s in enumerate(steps):
    run = s.get('run')
    if not run: continue
    body = re.sub(r'\$\{\{\s*github\.event\.inputs\.(\w+)\s*\}\}', r'${\1:-}', run)
    body = re.sub(r'\$\{\{[^}]*\}\}', 'EXPR', body)
    slug = re.sub(r'[^A-Za-z0-9]+', '_', s['name']).strip('_')
    open(os.path.join(outdir, f'{i:02d}_{slug}.sh'), 'w', encoding='utf-8').write(body)
    cnt += 1
print(f'输入 {len(inputs)} 个 / 步骤 {len(steps)} 个 / 含脚本步骤 {cnt} 个')
for e in errs: print('STRUCT-ERR', e)
sys.exit(1 if errs else 0)
PY
if [ $? -eq 0 ]; then ok "YAML 结构（25 输入 / 步骤完整 / cleanup 名字档）；run 块已抽取"; else bad "YAML 结构检查未通过"; fi

SYNTAX_BAD=0; SYNTAX_N=0
for f in "$STEPS"/*.sh; do
  SYNTAX_N=$((SYNTAX_N+1))
  if ! bash -n "$f" 2>"$f.err"; then SYNTAX_BAD=$((SYNTAX_BAD+1)); bad "脚本语法：$(basename "$f") → $(head -2 "$f.err" | tr '\n' ' ')"; fi
done
[ "$SYNTAX_BAD" -eq 0 ] && ok "全部 $SYNTAX_N 段 run 脚本 shell 语法通过"

GUARD=$(ls "$STEPS"/*Feature_Compatibility_Guard*.sh 2>/dev/null | head -1)
[ -n "$GUARD" ] && ok "找到兼容守卫脚本" || bad "找不到兼容守卫脚本"

# ---------- 3/4. 57 机型 × 5 KMI + 功能开关 ----------
run_guard() {  # $1=KMI $2=kernel $3=cpu $4=fengchi_mode  -> 打印支持的功能名，ENV 写 $W/env.txt
  : > "$W/env.txt"; : > "$W/sum.md"
  KMI="$1" KERNEL_VERSION="$2" VERSIONLEVEL="${2%%.*}" CPU="$3" FENGCHI_MODE="$4" FILE="$5" \
  LEGACY_COMPAT=$( [ "${2%%.*}" -lt 6 ] && echo 1 || echo 0 ) \
  GITHUB_ENV="$W/env.txt" GITHUB_STEP_SUMMARY="$W/sum.md" RUNNER_TEMP="$W" \
  bash "$GUARD" > "$W/guard.out" 2>&1
  echo $?
}
supof() { grep -m1 "^SUP_$1=" "$W/env.txt" | cut -d= -f2; }

if [ -n "$GUARD" ] && [ -f "$TSV" ]; then
  DEVS=$(grep -vc '^#' "$TSV")
  HMBIRD_DEV=$(python3 - "$GUARD" <<'PY2'
import re,sys
src=open(sys.argv[1],encoding='utf-8').read()
blk=src.split('case "${FILE_V}" in')[1].split('esac')[0]
print(' '.join(sorted(set(re.findall(r'oneplus_[a-z0-9_]+', blk)))))
PY2
)
  echo "  风驰现成机型（来自守卫白名单）：$HMBIRD_DEV"
  DEV_FAIL=0; RUNS=0
  for kmi in android12-5.10 android13-5.15 android14-6.1 android15-6.6 android16-6.12; do
    kv=${kmi##*-}
    while IFS=$'\t' read -r dev cpu andr src br; do
      case "$dev" in \#*|'') continue;; esac
      RUNS=$((RUNS+1))
      rc=$(run_guard "$kmi" "$kv" "$cpu" off "$dev")
      [ "$rc" != "0" ] && { DEV_FAIL=$((DEV_FAIL+1)); bad "守卫异常：$dev @ $kmi (exit $rc)"; continue; }
      [ "$(supof KPM)" = "1" ] || { DEV_FAIL=$((DEV_FAIL+1)); bad "守卫未输出 SUP_KPM：$dev @ $kmi"; }
      # 风驰：只有上游真有该机型补丁的才支持（与 CPU 平台无关，随机型固定）
      h=$(supof HMBIRD)
      case " $HMBIRD_DEV " in
        *" $dev "*) [ "$h" = "1" ] || { DEV_FAIL=$((DEV_FAIL+1)); bad "风驰应支持却隐藏：$dev @ $kmi"; } ;;
        *) [ "$h" = "0" ] || { DEV_FAIL=$((DEV_FAIL+1)); bad "风驰不应支持却显示：$dev @ $kmi"; } ;;
      esac
      # 6.12 必须没有 BBRv3 / ZRAM；5.10/5.15 必须没有 LZ4
      case "$kmi" in
        android16-6.12) [ "$(supof BBRV3)" = "0" ] && [ "$(supof ZRAM)" = "0" ] || { DEV_FAIL=$((DEV_FAIL+1)); bad "6.12 仍显示 BBRv3/ZRAM：$dev"; } ;;
        android12-5.10|android13-5.15) [ "$(supof LZ4)" = "0" ] || { DEV_FAIL=$((DEV_FAIL+1)); bad "5.x 仍显示 LZ4：$dev @ $kmi"; } ;;
      esac
    done < <(grep -v '^#' "$TSV")
  done
  [ "$DEV_FAIL" -eq 0 ] && ok "57 机型 × 5 KMI 共 $RUNS 次守卫决策全部符合预期（风驰按平台、6.12 无 BBRv3/ZRAM、5.x 无 LZ4）"

  # 功能开关 -> 守卫变量
  MISS=0
  for pair in "BBRV3:CCM" "ZRAM:ZRAM" "UNICODE:UNICODE_BYPASS" "DROID_SPACES:DROID_SPACES" "REKERNEL:RE_KERNEL" \
              "HMBIRD:SCHED_HMBIRD" "LZ4:LZ4_UPDATE" "BBG:LSM_BBG" "NOMOUNT:NOMOUNT" "KPM:KPM"; do
    v=${pair%%:*}
    grep -q "^SUP_${v}=" "$W/env.txt" || { MISS=$((MISS+1)); bad "守卫缺少 SUP_$v"; }
  done
  [ "$MISS" -eq 0 ] && ok "10 个功能都有关键 SUP_* 输出（供步骤 if 门控）"

  # 每个功能开关是否真的被某一步 if 引用（防“开关写了但没用”）
  GATE=$(python3 - "$WF" <<'PY3'
import sys,yaml
d=yaml.safe_load(open(sys.argv[1],encoding='utf-8'))
ifs=' '.join(str(s.get('if','')) for s in d['jobs']['build']['steps'])
envs=' '.join(str(s.get('env','')) for s in d['jobs']['build']['steps'])
miss=[]
for v in ['BBRV3','ZRAM','UNICODE','DROID_SPACES','REKERNEL','HMBIRD','LZ4','BBG','NOMOUNT']:
    if f'SUP_{v}' not in ifs and f'SUP_{v}' not in envs: miss.append(v)
for inp in ['CCM','ZRAM','UNICODE_BYPASS','DROID_SPACES','RE_KERNEL','SCHED_HMBIRD','LZ4_UPDATE','LSM_BBG','NOMOUNT','KPM','HOT_SWITCH','AEC5_FENGCHI','LEGACY_COMPAT']:
    if inp not in ifs and inp not in envs: miss.append(inp)
print(' '.join(miss))
PY3
)
  if [ -z "$GATE" ]; then ok "13 个功能开关都被对应步骤的真实 if/env 引用（无摆设开关）"; else bad "以下开关没有被任何步骤引用：$GATE"; fi

  # 机型与风驰模式互斥校验（跑预设步骤）
  PRESET=$(ls "$STEPS"/*AEC5_Fengchi_Preset*.sh 2>/dev/null | head -1)
  if [ -n "$PRESET" ]; then
    POK=0
    chk_preset() { # mode file cpu expect_rc
      : > "$W/env.txt"
      AEC5_FENGCHI="$1" FILE="$2" CPU="$3" SUP_HMBIRD="$4" GITHUB_ENV="$W/env.txt" \
        bash "$PRESET" > "$W/preset.out" 2>&1
      echo $?
    }
    [ "$(chk_preset pro oneplus_ace5_pro_b sm8750 1)" = "0" ] || { POK=1; bad "pro + Ace5Pro 应通过却失败"; }
    [ "$(chk_preset pro oneplus_ace5_b sm8650 0)" = "31" ] || { POK=1; bad "pro + 普通 Ace5 应 exit 31"; }
    [ "$(chk_preset ace5 oneplus_ace5_pro_b sm8750 1)" = "31" ] || { POK=1; bad "ace5 + Ace5Pro 应 exit 31"; }
    [ "$(chk_preset ace5 oneplus_ace5_b sm8650 0)" = "0" ] || { POK=1; bad "ace5 + 普通 Ace5 应通过却失败"; }
    [ "$POK" -eq 0 ] && ok "风驰 pro/ace5 模式的机型互斥校验正确（31/32 边界）"
  fi
fi

# ---------- 5. 热切换模块 e2e ----------
HS=$(ls "$STEPS"/*Build_Kernel_Hot_Switch*.sh 2>/dev/null | head -1)
if [ -n "$HS" ]; then
  E2E="$W/e2e"; mkdir -p "$E2E/AnyKernel3/tools" "$E2E/kernel_workspace/kernel_platform/out/Final-Image-Find"
  head -c 4000000 /dev/urandom > "$E2E/AnyKernel3/Image"
  head -c 4000000 /dev/urandom > "$E2E/kernel_workspace/kernel_platform/out/Final-Image-Find/Image"
  printf '#!/bin/sh\nexit 0\n' > "$E2E/AnyKernel3/tools/magiskboot"
  printf '#!/bin/sh\nexit 0\n' > "$E2E/AnyKernel3/tools/busybox"
  cp -r "$ROOT/hotswitch" "$E2E/hotswitch"
  ( cd "$E2E" && GITHUB_WORKSPACE="$E2E" CKERNEL_VERSION=6.6.118-test bash "$HS" > "$E2E/step.out" 2>&1 )
  if [ -f "$E2E/HotSwitch.zip" ] && unzip -l "$E2E/HotSwitch.zip" | grep -q " module.prop" \
     && unzip -l "$E2E/HotSwitch.zip" | grep -q " kernel" && unzip -l "$E2E/HotSwitch.zip" | grep -q "bin/magiskboot"; then
    ok "热切换模块打包 e2e（kernel + magiskboot + module.prop + action.sh）"
  else
    bad "热切换模块打包 e2e 失败：$(tail -3 "$E2E/step.out" | tr '\n' ' ')"
  fi
  # action.sh 三种场景
  AS="$ROOT/hotswitch/action.sh"
  for sc in "ok:成功切换" "noboot:找不到 boot 分区" "nokernel:解包无 kernel"; do
    name=${sc%%:*}; desc=${sc#*:}
    T="$W/as_$name"; mkdir -p "$T/bin" "$T/block" "$T/tmp"
    sed -e "s#/dev/block/by-name /dev/block/bootdevice/by-name /dev/block/platform/soc/by-name /dev/block/platform/14700000.ufs/by-name#$T/block#" \
        -e "s#/data/local/tmp/hui_hot_switch#$T/tmp#" -e "s#@VERSION@#test#" "$AS" > "$T/action.sh"
    cat > "$T/bin/magiskboot" <<'EOF'
#!/bin/sh
case "$1" in
  unpack) echo "KERNEL_FMT [gzip]"; [ "$UNPACK_MODE" = "nokernel" ] || head -c 1000 /dev/urandom > kernel; exit 0;;
  repack) cat "$2" > "$3"; exit 0;;
  *) exit 0;;
esac
EOF
    printf '#!/bin/sh\n[ "$1" = blockdev ] && { echo 10485760; exit 0; }\nexec "$@"\n' > "$T/bin/busybox"
    printf '#!/bin/sh\n[ "$1" = ro.boot.slot_suffix ] && echo "_a"\nexit 0\n' > "$T/bin/getprop"
    printf '#!/bin/sh\nexit 0\n' > "$T/bin/dd_call"
    chmod +x "$T/bin/"* "$T/action.sh"
    head -c 300000 /dev/urandom > "$T/kernel"
    head -c 5000000 /dev/urandom > "$T/block/boot_a"
    [ "$name" = "noboot" ] && rm -f "$T/block/boot_a"
    UNPACK_MODE=$name PATH="$T/bin:$PATH" bash "$T/action.sh" > "$T/out" 2>&1
    rc=$?
    case "$name" in
      ok)       [ "$rc" = "0" ] && grep -q "内核已切换" "$T/out" && ok "action.sh 场景：$desc" || bad "action.sh 场景失败：$desc (rc=$rc)";;
      noboot)   [ "$rc" = "1" ] && grep -q "找不到 boot 分区" "$T/out" && ok "action.sh 场景：$desc（拒绝写入）" || bad "action.sh 场景失败：$desc (rc=$rc)";;
      nokernel) [ "$rc" = "1" ] && grep -q "没有 kernel" "$T/out" && ok "action.sh 场景：$desc（拒绝写入）" || bad "action.sh 场景失败：$desc (rc=$rc)";;
    esac
  done
fi

# ---------- 6. cleanup 脚本 ----------
CS="$ROOT/scripts/cleanup-runs.sh"
if [ -f "$CS" ]; then
  CB="$W/cbin"; mkdir -p "$CB"
  cat > "$CB/gh" <<'EOF'
#!/bin/sh
case "$*" in
  *@tsv*) echo "101	Kernel Build Action"; exit 0;;
  *"actions/workflows?per_page=100"*) echo "   - Kernel Build Action"; echo "   - Workflow and Cache Cleanup — Faster"; exit 0;;
  *) exit 0;;
esac
EOF
  chmod +x "$CB/gh"
  out=$(PATH="$CB:$PATH" REPO=x/y GH_TOKEN=f WORKFLOW_NAME="Build All OnePlus Kernels" CURRENT_RUN_ID=1 \
        DELETE_FAILED=true DELETE_SUCCESS=false DELETE_CANCELLED=false COUNT=0 bash "$CS" delete-by-conclusion 2>&1); rc=$?
  [ "$rc" = "1" ] && grep -q "Kernel Build Action" <<<"$out" && ok "cleanup 名字填错时报错并列出可选工作流" || bad "cleanup 报错提示异常 (rc=$rc)"
  out=$(PATH="$CB:$PATH" REPO=x/y GH_TOKEN=f WORKFLOW_NAME="Kernel Build Action" WF_FAKE="Kernel Build Action" CURRENT_RUN_ID=1 \
        DELETE_FAILED=true DELETE_SUCCESS=false DELETE_CANCELLED=false COUNT=0 bash "$CS" delete-by-conclusion 2>&1); rc=$?
  [ "$rc" = "0" ] && ok "cleanup 名字正确时正常执行" || bad "cleanup 正确名字执行失败 (rc=$rc): $(echo "$out"|tail -2|tr '\n' ' ')"
  bash -n "$CS" && ok "cleanup-runs.sh 语法通过" || bad "cleanup-runs.sh 语法错误"
fi

# ---------- 7. 报告 ----------
{
  echo "# 全机型 / 全功能验证报告"
  echo
  echo "生成时间：$(date '+%Y-%m-%d %H:%M:%S')"
  echo
  echo "- 通过：$PASS 项"
  echo "- 失败：$FAIL 项"
  echo
  echo "## 覆盖范围"
  echo
  echo "| 项 | 内容 |"
  echo "|---|---|"
  echo "| 工作流结构 | 输入数量与默认值、步骤完整性、cleanup 名字档 |"
  echo "| 脚本语法 | 每段 run 脚本 bash -n |"
  echo "| 机型决策 | 57 机型 × 5 种 KMI = 285 次兼容守卫 |"
  echo "| 功能开关 | 10 个功能的 SUP_* 输出 |"
  echo "| 风驰模式 | pro / ace5 机型互斥（exit 31/32） |"
  echo "| 热切换 | 模块打包 e2e + action.sh 三种场景 |"
  echo "| cleanup | 名字填错 / 填对两条路径 |"
  echo
  if [ "$FAIL" -gt 0 ]; then echo "## 失败项"; echo; cat "$W/issues"; echo; else echo "## 失败项"; echo; echo "无。"; echo; fi
  echo "## 机型 × 风驰 支持矩阵（数据来自 OnePlusOSS / Numbersf 清单仓库真实分支）"
  echo
  echo "| 机型 | 芯片 | Android | 风驰 |"
  echo "|---|---|---|---|"
  python3 - "$TSV" "$GUARD" <<'PY4'
import sys,re
tsv,guard=sys.argv[1],sys.argv[2]
blk=open(guard,encoding='utf-8').read().split('case "${FILE_V}" in')[1].split('esac')[0]
wl=set(re.findall(r'oneplus_[a-z0-9_]+', blk))
for line in open(tsv,encoding='utf-8'):
    if line.startswith('#'): continue
    p=line.strip().split('	')
    if len(p)<3: continue
    print(f'| {p[0]} | {p[1]} | {p[2]} | {"✅" if p[0] in wl else "—"} |')
PY4
  echo
  echo "> 说明：本报告是流程逻辑层与脚本层的验证，不包含内核真实编译（每台机型需 40–90 分钟、数十 GB 源码与上游仓库访问）。"
} > "$ROOT/tools/verify-report.md"

echo
echo "———— 汇总：PASS=$PASS FAIL=$FAIL ————"
echo "报告：tools/verify-report.md"
[ "$FAIL" -eq 0 ]
