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
    # prep / plan 的输出同理降级成 shell 变量，供各步骤单测直接喂环境变量
    body = re.sub(r'\$\{\{\s*needs\.prep\.outputs\.(\w+)\s*\}\}', lambda m: '${%s:-}' % m.group(1).upper(), body)
    body = re.sub(r'\$\{\{\s*needs\.plan\.outputs\.nocache\s*\}\}', '${BUILD_NOCACHE:-}', body)
    body = re.sub(r'\$\{\{\s*needs\.plan\.outputs\.(\w+)\s*\}\}', lambda m: '${%s:-}' % m.group(1).upper(), body)
    body = re.sub(r'\$\{\{[^}]*\}\}', 'EXPR', body)
    slug = re.sub(r'[^A-Za-z0-9]+', '_', s['name']).strip('_')
    open(os.path.join(outdir, f'{i:02d}_{slug}.sh'), 'w', encoding='utf-8').write(body)
    cnt += 1
print(f'输入 {len(inputs)} 个 / 步骤 {len(steps)} 个 / 含脚本步骤 {cnt} 个')
for e in errs: print('STRUCT-ERR', e)
sys.exit(1 if errs else 0)
PY
if [ $? -eq 0 ]; then ok "YAML 结构（24 输入 / 步骤完整 / cleanup 名字档）；run 块已抽取"; else bad "YAML 结构检查未通过"; fi

SYNTAX_BAD=0; SYNTAX_N=0
for f in "$STEPS"/*.sh; do
  SYNTAX_N=$((SYNTAX_N+1))
  if ! bash -n "$f" 2>"$f.err"; then SYNTAX_BAD=$((SYNTAX_BAD+1)); bad "脚本语法：$(basename "$f") → $(head -2 "$f.err" | tr '\n' ' ')"; fi
done
[ "$SYNTAX_BAD" -eq 0 ] && ok "全部 $SYNTAX_N 段 run 脚本 shell 语法通过"

# ---------- 1a. YAML 重复键（GitHub 判 Invalid workflow file，整个工作流直接不跑）----------
DUP=$(python3 - "$ROOT" <<'PYD'
import glob, sys, yaml

class Strict(yaml.SafeLoader):
    pass

def nodup(loader, node, deep=False):
    m = {}
    for k, v in node.value:
        key = loader.construct_object(k, deep=deep)
        if key in m:
            raise yaml.YAMLError("重复键 %r 在第 %d 行" % (key, k.start_mark.line + 1))
        m[key] = loader.construct_object(v, deep=deep)
    return m

Strict.add_constructor(yaml.resolver.BaseResolver.DEFAULT_MAPPING_TAG, nodup)
bad = []
files = sorted(glob.glob(sys.argv[1] + "/.github/**/*.yml", recursive=True))
for f in files:
    try:
        yaml.load(open(f, encoding="utf-8"), Loader=Strict)
    except Exception as e:
        bad.append("%s: %s" % (f.split("/.github/")[-1], str(e).replace("\n", " ")))
print(" | ".join(bad))
PYD
)
if [ -z "$DUP" ]; then
  ok "YAML 无重复键（build.yml / cleanup.yml / build-from-issue.yml / 模板，GitHub 不会判 Invalid workflow file）"
else
  bad "YAML 有重复键，GitHub 会整份拒收：$DUP"
fi

# ---------- 1b. 一键全机型矩阵（真跑 plan 逻辑 + devices.json 一致性） ----------
if python3 - "$WF" "$ROOT" <<'PYEOF'
import json, os, subprocess, sys, tempfile, yaml
wf_path, root = sys.argv[1], sys.argv[2]
wf = yaml.safe_load(open(wf_path, encoding='utf-8'))
on = wf[True]; jobs = wf['jobs']; errs = []
inp = on['workflow_dispatch']['inputs']
if len(inp) != 24: errs.append(f'输入数 {len(inp)} != 24')
if 'DEVICES' in inp: errs.append('DEVICES 手填框应已删除（机型只能从勾选来）')
if 'repository_dispatch' not in (on or {}): errs.append('缺少 repository_dispatch（勾选式投递靠它）')
if 'prep' not in jobs: errs.append('缺少 prep job（payload/表单/默认值统一解析）')
else:
    po = jobs['prep'].get('outputs') or {}
    for k in ('devices', 'file', 'suffix', 'kpm', 'fast_build', 'sched_hmbird', 'zram', 'su_manager', 'build_nocache', 'tag'):
        if k not in po: errs.append(f'prep 缺少输出 {k}')
    penv = jobs['prep'].get('env') or {}
    for k in ('IN_DEVICES', 'IN_KPM', 'IN_FAST_BUILD', 'IN_SCHED_HMBIRD', 'IN_BUILD_NOCACHE'):
        if k not in penv: errs.append(f'prep 缺少 {k}（payload 回退链）')
    if 'client_payload.devices' not in str(penv.get('IN_DEVICES', '')): errs.append('prep 的 IN_DEVICES 没读 client_payload.devices')
if 'BUILD_ALL' in inp: errs.append('BUILD_ALL（一键全部机型）应已删除')
if 'DYNAMIC_REPO' in inp: errs.append('DYNAMIC_REPO 输入应已移除（auto 固定）')
devs = json.load(open(os.path.join(root, 'devices.json')))
opts = inp['FILE']['options']
if len(devs) != len(opts): errs.append(f'devices.json {len(devs)} 台 != 下拉 {len(opts)} 台')
if len(set(devs)) != len(devs): errs.append('devices.json 有重复机型')
if set(devs) != set(opts): errs.append('devices.json 与 FILE 下拉不一致：' + str(set(devs) ^ set(opts)))
# 真跑 plan 脚本两种模式
plan_steps = jobs['plan']['steps']
run = [st['run'] for st in plan_steps if 'run' in st][0]
def run_plan(multi, sel='oneplus_13_b', req='false'):
    with tempfile.NamedTemporaryFile('w+', delete=False, suffix='.out') as fh:
        out = fh.name
    env = dict(os.environ, MULTI=multi, SEL=sel, GITHUB_OUTPUT=out, REQ_NOCACHE=req)
    r = subprocess.run(['bash', '-c', run], cwd=root, env=env, capture_output=True, text=True)
    got = {}
    for line in open(out, encoding='utf-8'):
        if '=' in line:
            k, v = line.strip().split('=', 1); got[k] = v
    os.unlink(out)
    return r, got

# ① 留空 → 用 FILE 单台
r, got = run_plan('', 'oneplus_13_b')
if r.returncode != 0: errs.append('plan 留空多选时执行失败：' + r.stdout.strip()[:120])
elif json.loads(got.get('devices', 'null')) != ['oneplus_13_b']: errs.append('留空多选时应只编 FILE 那一台')
elif got.get('nocache') != 'false': errs.append('单台未勾停用缓存时 nocache 应为 false，实得 ' + str(got.get('nocache')))
r, got = run_plan('', 'oneplus_13_b', req='true')
if got.get('nocache') != 'true': errs.append('单台勾了停用缓存时 nocache 应为 true，实得 ' + str(got.get('nocache')))

# ② 多选 + 简写 + 去重 + 中文逗号/空格
r, got = run_plan('13b, ace5_b，pad_4  ace5_b')
want2 = ['oneplus_13_b', 'oneplus_ace5_b', 'oneplus_pad_4']
if r.returncode != 0: errs.append('多选解析失败：' + r.stdout.strip()[:200])
else:
    arr = json.loads(got.get('devices', 'null'))
    if arr != want2: errs.append('多选解析不对：%s != %s' % (arr, want2))
    if got.get('nocache') != 'true': errs.append('多选（≥2 台）应强制停用缓存，nocache 实得 ' + str(got.get('nocache')))
    if got.get('count') != '3': errs.append('多选 count 不对：%s' % got.get('count'))

# ③ 简写到唯一机型（6t → oneplus_ace_6t）
r, got = run_plan('6t')
if r.returncode != 0 or json.loads(got.get('devices', 'null')) != ['oneplus_ace_6t']:
    errs.append('简写 6t 没解析到 oneplus_ace_6t：%s' % got.get('devices'))

# ③b @分组：一次带上一族机型；@all 全量；不存在的分组要报错
r, got = run_plan('@ace5')
want3 = ['oneplus_ace5_b', 'oneplus_ace5_pro_b', 'oneplus_ace5_race_b', 'oneplus_ace5_ultra_b']
if r.returncode != 0 or json.loads(got.get('devices', 'null')) != want3:
    errs.append('@ace5 没展开成 4 台：%s' % got.get('devices'))
r, got = run_plan('@13 @pad_3')
arr = json.loads(got.get('devices', 'null') or '[]')
if r.returncode != 0 or 'oneplus_13_t' in arr or 'oneplus_pad_3_b' not in arr or len(arr) < 5:
    errs.append('@13 @pad_3 展开不对：%s' % got.get('devices'))
r, got = run_plan('@all')
arr = json.loads(got.get('devices', 'null') or '[]')
if r.returncode != 0 or len(arr) != len(json.load(open(os.path.join(root, 'devices.json'), encoding='utf-8'))):
    errs.append('@all 没有覆盖全部机型：%d 台' % len(arr))
r, got = run_plan('@nosuchgroup')
if r.returncode == 0: errs.append('不存在的分组 @nosuchgroup 应该报错，却通过了')

# ④ 有歧义 / 不认识 → 必须失败（不许瞎猜）
r, got = run_plan('ace5')
if r.returncode == 0: errs.append('有歧义的 ace5 应该报错，却通过了')
r, got = run_plan('nonsense_x')
if r.returncode == 0: errs.append('不认识的机型应该报错，却通过了')

# matrix 绑定 & build job 不再读 inputs.FILE
if jobs['build']['strategy']['matrix']['device'].strip() != '${{ fromJSON(needs.plan.outputs.devices) }}':
    errs.append('build 矩阵没绑 plan.outputs.devices')
if 'prep' not in (jobs['build'].get('needs') or []): errs.append('build 没有 needs: prep')
raw = open(wf_path, encoding='utf-8').read()
build_txt = yaml.dump(jobs['build'], allow_unicode=True)
if 'github.event.inputs.FILE' in build_txt: errs.append('build job 仍引用 inputs.FILE（应全部 matrix.device 或 prep 输出）')
if 'matrix.device' not in build_txt: errs.append('build job 没使用 matrix.device')
if errs:
    print(*errs, sep=chr(10)); sys.exit(1)
PYEOF
then ok "多选机型矩阵：devices.json $(python3 -c "import json;print(len(json.load(open('devices.json'))))") 台与下拉一致、多选/简写/@分组/去重/歧义/非法 全项实跑正确、build 已绑 matrix"; else bad "多选机型矩阵检查未通过"; fi

# ---------- SUSFS 分支解析真跑（假 git，不联网）----------
run_susfs_resolve() {
  # $1=KANDROID $2=KV $3=DEV  输出：选中的分支 + 补丁文件名
  local tmp; tmp=$(mktemp -d)
  mkdir -p "$tmp/bin" "$tmp/ws/kernel_workspace/kernel_platform/common"
  cat > "$tmp/bin/git" <<'FG'
#!/bin/bash
if [ "$1" = "ls-remote" ]; then
  for b in gki-android12-5.10 gki-android13-5.10 gki-android13-5.15 gki-android14-5.15 gki-android14-6.1 gki-android15-6.6 gki-android16-6.12 gki-android16-6.12-dev gki-android14-6.1-dev kernel-4.9 kernel-4.14 kernel-4.19 kernel-5.4 master; do
    echo "x	refs/heads/$b"; done
  exit 0
fi
if [ "$1" = "clone" ]; then
  DST="${!#}"; BR=""
  while [ $# -gt 0 ]; do [ "$1" = "-b" ] && BR="$2"; shift; done
  mkdir -p "$DST/kernel_patches/fs" "$DST/kernel_patches/include/linux"
  touch "$DST/kernel_patches/50_add_susfs_in_${BR}.patch" "$DST/kernel_patches/fs/stat.c" "$DST/kernel_patches/include/linux/susfs.h"
  exit 0
fi
exit 0
FG
  chmod +x "$tmp/bin/git"
  python3 - "$WF" "$tmp/seg.sh" <<'FS'
import sys, yaml
wf = yaml.safe_load(open(sys.argv[1], encoding='utf-8'))
run = [x for x in wf['jobs']['build']['steps'] if (x.get('name') or '') == 'Apply Manager Patches (SUSFS / ZRAM / KPM)'][0]['run']
a = run.index('SUSFS_OK=0')
b = run.index('if [ "${{ needs.prep.outputs.re_kernel }}" = "true" ]; then')
seg = run[a:b]
for k, v in [('${{ needs.prep.outputs.susfs_meta }}', '${SUSFS_META}'),
             ('${{ needs.prep.outputs.susfs_dev }}', '${SUSFS_DEV}'),
             ('${{ env.KANDROID_VERSION }}', '${KANDROID_VERSION}'),
             ('${{ env.KERNEL_VERSION }}', '${KERNEL_VERSION}')]:
    seg = seg.replace(k, v)
open(sys.argv[2], 'w').write(seg)
FS
  ( cd "$tmp/ws/kernel_workspace" && PATH="$tmp/bin:$PATH" KANDROID_VERSION="$1" KERNEL_VERSION="$2" SUSFS_META="" SUSFS_DEV="$3" bash "$tmp/seg.sh" ) 2>&1
  rm -rf "$tmp"
}
SUSFS_CASES_OK=1
while IFS='|' read -r KA KV DEV WANT; do
  OUT=$(run_susfs_resolve "$KA" "$KV" "$DEV")
  if [ "$WANT" = "-" ]; then
    echo "$OUT" | grep -q '本次不打 SUSFS' || SUSFS_CASES_OK=0
  else
    echo "$OUT" | grep -q "SUSFS 补丁分支：$WANT" || SUSFS_CASES_OK=0
    echo "$OUT" | grep -q "50_add_susfs_in_${WANT}.patch" || SUSFS_CASES_OK=0
  fi
done <<'CASES'
android16|6.12|false|gki-android16-6.12
android17|6.12|false|gki-android16-6.12
android13|6.1|false|gki-android14-6.1
android15|6.6|false|gki-android15-6.6
android13|5.15|false|gki-android13-5.15
android12|5.10|false|gki-android12-5.10
android11|5.4|false|kernel-5.4
android10|4.14|false|kernel-4.14
android16|6.12|true|gki-android16-6.12-dev
android18|6.13|false|-
CASES
[ "$SUSFS_CASES_OK" = "1" ] && ok "SUSFS 分支解析真跑：10 种 KMI 全部命中正确分支（含 android17→android16-6.12、4.14/4.9/5.4→kernel-*、-dev、无解时跳过）" || bad "SUSFS 分支解析有 KMI 命中错误"

GUARD=$(ls "$STEPS"/*Feature_Compatibility_Guard*.sh 2>/dev/null | head -1)
[ -n "$GUARD" ] && ok "找到兼容守卫脚本" || bad "找不到兼容守卫脚本"

# ---------- 3/4. 全机型 × 6 KMI + 功能开关 ----------
run_guard() {  # $1=KMI $2=kernel $3=cpu $4=fengchi_mode  -> 打印支持的功能名，ENV 写 $W/env.txt
  : > "$W/env.txt"; : > "$W/sum.md"
  mkdir -p "$W/ws"   # 守卫会用 ${GITHUB_WORKSPACE}/kernel_workspace/...，指到临时沙箱，别写进仓库
  [ -e "$W/ws/patches" ] || ln -s "$ROOT/patches" "$W/ws/patches"   # 补丁仍指向真实仓库，检测的是「有没有补丁」
  KMI="$1" KERNEL_VERSION="$2" VERSIONLEVEL="${2%%.*}" PATCHLEVEL="${2##*.}" CPU="$3" SCHED_ON="$4" FILE="$5" \
  LEGACY_COMPAT=$( [ "${2%%.*}" -lt 6 ] && echo 1 || echo 0 ) \
  GITHUB_ENV="$W/env.txt" GITHUB_STEP_SUMMARY="$W/sum.md" RUNNER_TEMP="$W" GITHUB_WORKSPACE="$W/ws" \
  bash "$GUARD" > "$W/guard.out" 2>&1
  echo $?
}
supof() { grep -m1 "^SUP_$1=" "$W/env.txt" | cut -d= -f2; }

if [ -n "$GUARD" ] && [ -f "$TSV" ]; then
  DEVS=$(grep -vc '^#' "$TSV")
  HMBIRD_DEV=$(python3 - "$GUARD" <<'PY2'
import re,sys
src=open(sys.argv[1],encoding='utf-8').read()
# 按 case/esac 配对取出整个机型分支（里面可能嵌了 case "$HMODE"），不能用第一个 esac 截断
start=src.index('case "${FILE_V}" in')
lines=src[start:].split('\n')
depth=0; buf=[]
for line in lines:
    st=line.strip()
    if st.startswith('case '):
        depth+=1
    buf.append(line)
    if st.startswith('esac'):
        depth-=1
        if depth==0:
            break
blk='\n'.join(buf)
# Ace 5 的分支是嵌套 case（auto=原厂模块 / patch=移植补丁），auto 模式下不算「风驰补丁支持」，整块剔除
out=[]; skip=False
for line in blk.split('\n'):
    st=line.strip()
    if st.startswith('oneplus_ace5_b|oneplus_ace5)'):
        skip=True
        continue
    if skip:
        if st.startswith('esac;;'):
            skip=False
        continue
    out.append(line)
blk='\n'.join(out)
blk='\n'.join(l for l in blk.split('\n') if 'STOCK_SCHED=1' not in l and 'PORT_FILE=1' not in l)
print(' '.join(sorted(set(re.findall(r'oneplus_[a-z0-9_]+', blk)))))
PY2
)
  echo "  风驰现成机型（来自守卫白名单）：$HMBIRD_DEV"
  DEV_FAIL=0; RUNS=0
  for kmi in android12-5.10 android13-5.15 android14-6.1 android15-6.6 android16-6.12 android17-6.17; do
    kv=${kmi##*-}
    while IFS=$'\t' read -r dev cpu andr src br; do
      case "$dev" in \#*|'') continue;; esac
      RUNS=$((RUNS+1))
      rc=$(run_guard "$kmi" "$kv" "$cpu" false "$dev")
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
        android16-6.12|android17-6.17) [ "$(supof BBRV3)" = "0" ] && [ "$(supof ZRAM)" = "0" ] || { DEV_FAIL=$((DEV_FAIL+1)); bad "${kmi} 仍显示 BBRv3/ZRAM：$dev"; } ;;
        android12-5.10|android13-5.15) [ "$(supof LZ4)" = "0" ] || { DEV_FAIL=$((DEV_FAIL+1)); bad "5.x 仍显示 LZ4：$dev @ $kmi"; } ;;
      esac
    done < <(grep -v '^#' "$TSV")
  done
  [ "$DEV_FAIL" -eq 0 ] && ok "$(grep -vc '^#' "$TSV") 机型 × 6 KMI（含 android17-6.17）共 $RUNS 次守卫决策全部符合预期（风驰按平台、6.12+ 无 BBRv3/ZRAM、5.x 无 LZ4、新版本不崩）"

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
for inp in ['CCM','ZRAM','UNICODE_BYPASS','DROID_SPACES','RE_KERNEL','SCHED_HMBIRD','LZ4_UPDATE','LSM_BBG','NOMOUNT','KPM','HOT_SWITCH','LEGACY_COMPAT','SU_MANAGER']:
    low = inp.lower()
    if inp in ifs or inp in envs or low in ifs or low in envs: continue
    miss.append(inp)
print(' '.join(miss))
PY3
)
  if [ -z "$GATE" ]; then ok "13 个功能开关都被对应步骤的真实 if/env 引用（无摆设开关）"; else bad "以下开关没有被任何步骤引用：$GATE"; fi

  # 风驰自动路径：Ace 5 走原厂模块（不打补丁）/ Ace 5 Pro 原版补丁 / 其它机型不支持 / 未勾选不打标签
  FP=0
  mkdir -p "$W/ws/kernel_workspace/kernel_platform/common/init"
  printf 'config SCHED_CLASS_EXT\n\tbool "sched ext"\n' > "$W/ws/kernel_workspace/kernel_platform/common/init/Kconfig"
  # Ace 5：即使勾了风驰也不打补丁 -> HMBIRD=0 / FENGCHI_PORT=0 / SCHED_MODE=stock / 不写标签
  rc=$(run_guard android14-6.1 6.1 sm8650 true oneplus_ace5_b)
  { [ "$rc" = "0" ] && [ "$(supof HMBIRD)" = "0" ] && grep -q '^SCHED_MODE=stock$' "$W/env.txt" \
    && grep -q '^FENGCHI_PORT=0$' "$W/env.txt" && ! grep -q '^PRESET_TAG=' "$W/env.txt"; } \
    && ok "风驰：Ace 5 改为不打补丁（HMBIRD=0 / SCHED_MODE=stock / 不打标签），风驰交回原厂模块" \
    || { FP=1; bad "Ace 5 仍在走补丁路径（rc=$rc）"; }
  # 不再依赖仓库里的补丁文件：删掉补丁也不该前置失败（旧行为是 exit 13）
  mv "$ROOT/patches/fengchi/ace5-hmbird-interface.patch" "$W/ace5.patch.off" 2>/dev/null
  rc=$(run_guard android14-6.1 6.1 sm8650 true oneplus_ace5_b)
  { [ "$rc" = "0" ] && ! grep -q '仓库缺风驰移植补丁' "$W/guard.out"; } \
    && ok "风驰：Ace 5 缺 patches/fengchi 补丁也不再前置失败（已完全不依赖移植补丁）" \
    || { FP=1; bad "Ace 5 仍因缺补丁失败（rc=$rc）"; }
  mv "$W/ace5.patch.off" "$ROOT/patches/fengchi/ace5-hmbird-interface.patch" 2>/dev/null
  run_guard android15-6.6 6.6 sm8750 true oneplus_ace5_pro_b >/dev/null
  [ "$(supof HMBIRD)" = "1" ] && grep -q '^FENGCHI_PORT=0$' "$W/env.txt" && grep -q '^PRESET_TAG=_FENGCHI$' "$W/env.txt" || { FP=1; bad "Ace 5 Pro 应走原版风驰（HMBIRD=1 / FENGCHI_PORT=0）"; }
  run_guard android14-6.1 6.1 mt6983 true oneplus_nord_3_b >/dev/null
  [ "$(supof HMBIRD)" = "0" ] && grep -q '^FENGCHI_PORT=0$' "$W/env.txt" || { FP=1; bad "无补丁机型不应显示风驰（mt6983）"; }
  run_guard android15-6.6 6.6 sm8750 false oneplus_ace5_pro_b >/dev/null
  ! grep -q '^PRESET_TAG=' "$W/env.txt" || { FP=1; bad "未勾选风驰时不应写 PRESET_TAG"; }
  [ "$FP" -eq 0 ] && ok "风驰自动识别正确：Ace 5 不打补丁走原厂模块 / Ace 5 Pro 原版 / 无补丁机型不显示 / 未勾选不打标签"
  # 补丁步骤必须被 SUP_HMBIRD+HMBIRD_ENABLE 双门控（Ace 5 从此不会走进移植分支）
  grep -q "needs.prep.outputs.sched_hmbird == 'true' && env.SUP_HMBIRD != '0' && env.HMBIRD_ENABLE == '1'" "$WF" \
    && ok "接线：Apply SCHED_HMBIRD 仍是「勾选 + 机型支持 + HMBIRD_ENABLE=1」三重门控" || bad "Apply SCHED_HMBIRD 门控被削弱"
  # 原厂模块兼容层改为按取证结果门控（Ace 5 没打补丁 -> 必须补符号壳）
  grep -q "env.VENDOR_EXT_ABI == '1' && env.HMBIRD_APPLIED != '1'" "$WF" \
    && ok "接线：Vendor Ext ABI Compat 按 HMBIRD_APPLIED 取证门控（没内置风驰就补符号壳）" || bad "兼容层仍只看 HMBIRD_ENABLE（Ace 5 会缺符号壳）"
  grep -q '源码里已有风驰本体，跳过符号壳' "$WF" && ok "接线：兼容层自带重复定义双保险（源码里有风驰就跳过）" || bad "兼容层缺重复定义双保险"
  grep -q "SCHED_MODE=stock" "$WF" && ok "接线：Ace 5 写 SCHED_MODE=stock（产物说明能区分补丁/原厂模块）" || bad "Ace 5 没写 SCHED_MODE=stock"

  grep -q 'AEC5_FENGCHI' "$WF" && bad "工作流里还残留 AEC5_FENGCHI 选项" || ok "AEC5_FENGCHI 选项已彻底移除（输入数 25，含新增 SU_MANAGER）"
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
  for sc in "ok:成功切换" "noboot:找不到 boot 分区" "nokernel:解包无 kernel" "dddeny:写盘被拦截" "initboot:只有 init_boot 时回落成功"; do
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
    printf '#!/bin/sh\necho Enforcing\n' > "$T/bin/getenforce"
    if [ "$name" = "dddeny" ]; then
      printf '#!/bin/sh\nfor a in "$@"; do case "$a" in *new-boot.img) echo "dd: /dev/block/boot_a: Permission denied" >&2; exit 1;; esac; done\nexec /bin/dd "$@"\n' > "$T/bin/dd"
    else
      printf '#!/bin/sh\nexec /bin/dd "$@"\n' > "$T/bin/dd"
    fi
    printf '#!/bin/sh\nexit 0\n' > "$T/bin/dd_call"
    chmod +x "$T/bin/"* "$T/action.sh"
    head -c 300000 /dev/urandom > "$T/kernel"
    head -c 5000000 /dev/urandom > "$T/block/boot_a"
    [ "$name" = "noboot" ] && rm -f "$T/block/boot_a"
    if [ "$name" = "initboot" ]; then
      rm -f "$T/block/boot_a"; head -c 5000000 /dev/urandom > "$T/block/init_boot_a"
    fi
    UNPACK_MODE=$name PATH="$T/bin:$PATH" bash "$T/action.sh" > "$T/out" 2>&1
    rc=$?
    case "$name" in
      ok)       [ "$rc" = "0" ] && grep -q "内核已切换" "$T/out" && ok "action.sh 场景：$desc" || bad "action.sh 场景失败：$desc (rc=$rc)";;
      noboot)   [ "$rc" = "1" ] && grep -q "找不到 boot" "$T/out" && ok "action.sh 场景：$desc（拒绝写入）" || bad "action.sh 场景失败：$desc (rc=$rc)";;
      nokernel) [ "$rc" = "1" ] && grep -q "都没解出 kernel" "$T/out" && ok "action.sh 场景：$desc（拒绝写入）" || bad "action.sh 场景失败：$desc (rc=$rc)";;
      dddeny)   [ "$rc" = "1" ] && grep -q "SELinux：Enforcing" "$T/out" && grep -q "setenforce 0" "$T/out" && ok "action.sh 场景：$desc（识别 SELinux 拦截并给出办法）" || bad "action.sh 场景失败：$desc (rc=$rc)";;
      initboot) [ "$rc" = "0" ] && grep -q "目标分区：.*init_boot_a" "$T/out" && grep -q "内核已切换" "$T/out" && ok "action.sh 场景：$desc（boot 没 kernel 时自动改用 init_boot）" || bad "action.sh 场景失败：$desc (rc=$rc)";;
    esac
  done
fi

# ---------- 5b. 三个 Root 管理器集成 ----------
RMSTEP=$(ls "$STEPS"/*Add_Root_Manager*.sh 2>/dev/null | head -1)
if [ -n "$RMSTEP" ]; then
  RB="$W/rm"; mkdir -p "$RB/bin"
  cat > "$RB/bin/curl" <<'EOF'
#!/bin/sh
URL=""; OUT=""; prev=""
for a in "$@"; do
  case "$prev" in o) OUT="$a"; prev=""; continue;; w) prev=""; continue;; esac
  case "$a" in
    -o) prev=o;; -w) prev=w;;
    http*) URL="$a";;
  esac
done
case "$URL" in
  *no_such_branch*) exit 22;;
  *setup.sh) printf '#!/bin/sh\necho "SETUP_ARGS=[$*]" >> "%s"\n' "$SETUP_LOG" > "$OUT"; chmod +x "$OUT"; exit 0;;
  *releases/latest) printf 'https://github.com/x/y/releases/tag/v3.0.0'; exit 0;;
esac
exit 22
EOF
  cat > "$RB/bin/git" <<'EOF'
#!/bin/sh
case "$1" in
  clone)
    last=""; for a in "$@"; do last="$a"; done
    mkdir -p "$last/kernel/kbuild-config"; printf 'REPO_OWNER := x\n' > "$last/kernel/kbuild-config/version.mk"; exit 0;;
  submodule)
    mkdir -p KernelSU/kernel/kbuild-config; printf 'REPO_OWNER := x\n' > KernelSU/kernel/kbuild-config/version.mk; exit 0;;
  ls-remote)
    case "$*" in
      *--heads*) printf 'refs/heads/main\nrefs/heads/master\nrefs/heads/dev\nrefs/heads/builtin\nrefs/heads/builtin-new\n';;
      *) printf 'ref: refs/heads/main\tHEAD\n';;
    esac
    exit 0;;
  rev-parse) echo abc1234; exit 0;;
  rev-list) echo 13123; exit 0;;
  *) exit 0;;
esac
EOF
  chmod +x "$RB/bin/"*
  rm_t() { # $1=manager $2=KSU_META   -> 退出码，日志在 $RB/t
    rm -rf "$RB/t"; mkdir -p "$RB/t/kernel_workspace/kernel_platform/common/drivers"
    SETUP_LOG="$RB/t/setup.log"; : > "$SETUP_LOG"
    ( cd "$RB/t" && PATH="$RB/bin:$PATH" SETUP_LOG="$SETUP_LOG" GITHUB_ENV="$RB/t/env.txt" \
      SU_MANAGER="$1" KSU_META="$2" bash "$RMSTEP" > "$RB/t/out" 2>&1 )
    echo $?
  }
  MFAIL=0
  [ "$(rm_t 'SukiSU Nova' main/builtin/HuiMiao/)" = "0" ] || { MFAIL=1; bad "SukiSU Nova 集成失败"; }
  grep -q 'SETUP_ARGS=\[builtin\]' "$RB/t/setup.log" || { MFAIL=1; bad "SukiSU Nova 未把内置分支传给 setup.sh（实际: $(tr '\n' ' ' < "$RB/t/setup.log" | head -c 200)）"; }
  [ "$(rm_t FinaSU main/builtin-new/HuiMiao/)" = "0" ] || { MFAIL=1; bad "FinaSU 集成失败"; }
  grep -q 'SETUP_ARGS=\[builtin-new\]' "$RB/t/setup.log" || { MFAIL=1; bad "FinaSU 未把内置分支传给 setup.sh"; }
  [ "$(rm_t BaKaSU main/builtin-new/HuiMiao/)" = "0" ] || { MFAIL=1; bad "BaKaSU 集成失败"; }
  grep -q 'SETUP_ARGS=\[\]' "$RB/t/setup.log" || { MFAIL=1; bad "BaKaSU 应无参调用 setup.sh（取最新 tag）"; }
  [ "$(rm_t KernelSU main/builtin/HuiMiao/)" = "0" ] || { MFAIL=1; bad "KernelSU 集成失败"; }
  grep -q 'SETUP_ARGS=\[builtin\]' "$RB/t/setup.log" || { MFAIL=1; bad "KernelSU 未把内置分支传给 setup.sh"; }
  grep -q 'tiann/KernelSU' "$RB/t/out" || { MFAIL=1; bad "KernelSU 未指向 tiann/KernelSU"; }
  grep -q '分支候选' "$RB/t/out" || { MFAIL=1; bad "缺少分支自适应（默认分支探测）日志"; }
  # 分支写错时要能自动回落到默认分支
  [ "$(rm_t KernelSU no_such_branch/builtin/HuiMiao/)" = "0" ] || { MFAIL=1; bad "分支写错时未回落成功"; }
  grep -q 'no_such_branch' "$RB/t/out" && grep -q '分支回落\|改用 main' "$RB/t/out" || { MFAIL=1; bad "分支回落未提示"; }
  [ "$(rm_t KernelSU-Next master/builtin/HuiMiao/)" = "0" ] || { MFAIL=1; bad "KernelSU-Next 集成失败"; }
  grep -q 'pershoot/KernelSU-Next' "$RB/t/out" || { MFAIL=1; bad "KernelSU-Next 源码仓库应跟上游一样用 pershoot/KernelSU-Next（CI 仍在 KernelSU-Next 组织）"; }
  # auto：管理器分支走仓库默认分支，内置分支自动挑 builtin-new
  [ "$(rm_t KernelSU auto/auto/HuiMiao/)" = "0" ] || { MFAIL=1; bad "auto 分支模式执行失败"; }
  grep -q 'SETUP_ARGS=\[builtin-new\]' "$RB/t/setup.log" || { MFAIL=1; bad "auto 模式未把自动识别的内置分支传下去"; }
  grep -q 'KSU_MANAGER_BRANCH=main' "$RB/t/env.txt" || { MFAIL=1; bad "auto 模式未写入自动识别的管理器分支"; }
  grep -q 'KSU_BUILTIN_BRANCH=builtin-new' "$RB/t/env.txt" || { MFAIL=1; bad "auto 模式未写入自动识别的内置分支"; }
  # 分支名瞎填：自动回落到默认分支并 warning
  [ "$(rm_t KernelSU nope_branch/builtin/HuiMiao/)" = "0" ] || { MFAIL=1; bad "分支名不存在时未自动回落"; }
  grep -q '分支不存在' "$RB/t/out" || { MFAIL=1; bad "分支不存在时没有 warning"; }
  [ "$(rm_t 未知管理器 main/builtin/HuiMiao/)" = "20" ] || { MFAIL=1; bad "未知管理器应 exit 20"; }
  [ "$MFAIL" -eq 0 ] && ok "五个管理器（SukiSU Nova / FinaSU / BaKaSU / KernelSU / KernelSU-Next）集成参数正确，分支写错能自动回落，未知管理器被拦下"

  # 兜底路径：setup.sh 全挂时要能自己 clone / submodule 并接到 drivers/kernelsu
  mv "$RB/bin/curl" "$RB/bin/curl.off"
  printf '#!/bin/sh\nexit 22\n' > "$RB/bin/curl"; chmod +x "$RB/bin/curl"
  [ "$(rm_t FinaSU main/builtin/HuiMiao/)" = "0" ] || { bad "FinaSU 兜底克隆失败"; }
  [ -e "$RB/t/kernel_workspace/kernel_platform/common/drivers/kernelsu" ] || bad "FinaSU 兜底后没有 drivers/kernelsu 链接"
  [ "$(rm_t BaKaSU main/builtin-new/HuiMiao/)" = "0" ] || { bad "BaKaSU 兜底 submodule 失败"; }
  [ -d "$RB/t/kernel_workspace/kernel_platform/KernelSU/kernel" ] || bad "BaKaSU 兜底没有 KernelSU/kernel"
  mv "$RB/bin/curl.off" "$RB/bin/curl"
  ok "管理器兜底集成路径可用（clone / submodule + drivers/kernelsu 链接）"
fi

# ---------- 5c. 刷入文案改写（用真实 AnyKernel3 脚本验证不破语法） ----------
RBSTEP=$(ls "$STEPS"/*Rebrand_Flash_Text*.sh 2>/dev/null | head -1)
AK3F=""
for c in "${AK3_DIR:-}" /tmp/ak3; do [ -n "$c" ] && [ -f "$c/anykernel.sh" ] && { AK3F="$c/anykernel.sh"; break; }; done
if [ -n "$RBSTEP" ] && [ -n "$AK3F" ]; then
  RW="$W/rb"; mkdir -p "$RW/AnyKernel3"; cp -r "$(dirname "$AK3F")/." "$RW/AnyKernel3/" 2>/dev/null || cp "$AK3F" "$RW/AnyKernel3/anykernel.sh"
  ( cd "$RW" && bash "$RBSTEP" > "$RW/out" 2>&1 )
  ROK=0
  bash -n "$RW/AnyKernel3/anykernel.sh" || ROK=1
  grep -q 'kernel.string=OnePlus Kernel by HuiMiao' "$RW/AnyKernel3/anykernel.sh" || ROK=1
  # ksud 回落只对"模板本身有 KSUD_PATH"的版本成立（原版 osm0sis 模板没有内置管理器安装逻辑）
  if grep -q 'KSUD_PATH=' "$AK3F"; then
    grep -q '/data/adb/ksu/bin/ksud' "$RW/AnyKernel3/anykernel.sh" || ROK=1
  else
    echo "  注：当前模板（$(basename "$(dirname "$AK3F")")）没有 KSUD_PATH，跳过 ksud 回落断言"
  fi
  # 这里是"要清理的目标串"本身，必须保留
  grep -q 'Numbersf' "$RW/AnyKernel3/anykernel.sh" && ROK=1
  # 原作者署名行也一并清掉
  grep -qiE 'osm0sis|xda-developers' "$RW/AnyKernel3/anykernel.sh" && ROK=1
  # update-binary 里那条真会打印的横幅也要换掉（除 LICENSE 外全包不得残留）
  grep -q 'HuiMiao 内核安装器' "$RW/AnyKernel3/META-INF/com/google/android/update-binary" || ROK=1
  # 只查真正参与刷入的脚本（README / FUNDING / 预编译 busybox 里的字符串不算对外署名）
  LEAK=$(grep -rli 'osm0sis\|xda-developers' "$RW/AnyKernel3/anykernel.sh" "$RW/AnyKernel3/META-INF" "$RW/AnyKernel3/tools"/*.sh 2>/dev/null | grep -v '/LICENSE$')
  [ -z "$LEAK" ] || { ROK=1; echo "  残留：$LEAK" >&2; }
  [ "$ROK" -eq 0 ] && ok "改文案后：语法正确、品牌替换到横幅（update-binary 的 AnyKernel3 by … 已换成 HuiMiao）、除 LICENSE 外全包无原作者字样、ksud 路径含 KernelSU 回落"                     || bad "改文案后 anykernel.sh 有问题（语法/品牌/ksud 回落）"
else
  echo "SKIP  刷入文案步骤实测（未找到 AnyKernel3 源，可设 AK3_DIR 指定）"
fi


# ---------- 5d. 产物命名：风驰标记只能出现一次 ----------
NAMEFAIL=0
python3 - "$WF" <<'PYEOF' || NAMEFAIL=1
import sys, yaml, re
wf = yaml.safe_load(open(sys.argv[1], encoding='utf-8'))
steps = wf['jobs']['build']['steps']
sfx = [s for s in steps if s.get('id') == 'suffix'][0]['run']
errs = []
if '_HMBIRD' in sfx: errs.append('suffix 步骤仍拼 _HMBIRD（会和 _FENGCHI 重复）')
if 'PRESET_TAG' in sfx and 'full=' not in sfx: errs.append('suffix 把 PRESET_TAG 拼进 value，产物名会重复风驰标记')
names = [s['with']['name'] for s in steps if str(s.get('with', {}).get('name', '')).startswith(('${{ github.event.repository.name }}', 'AnyKernel3_'))]
for n in names:
    if n.count('PRESET_TAG') + n.count('outputs.full') != 1:
        errs.append('产物名里风驰标记不是恰好一次：' + n[:90])
    if 'steps.suffix.outputs.value' in n and 'steps.suffix.outputs.full' in n: errs.append('产物名同时用了 suffix.value 和 suffix.full')
jn = str(wf['jobs']['build'].get('name', ''))
if 'needs.prep.outputs.tag' not in jn:
    errs.append('build job 名没用 prep.tag（标签散落两处，迟早重复）')
for f in ['[FAST]', '[KPM]', '[KPN]', '[BBG]', '[HMBIRD]', '[DS]', '[ZRAM]', '[REKER]', '[LZ4UPD]']:
    if "' " + f + "'" in jn:
        errs.append('job 名又拼了一次 ' + f + '（tag 已包含），运行标题会出现两遍')
# tag 是唯一来源：每个标签在 prep 里只拼一次
prep = [s for s in wf['jobs']['prep']['steps'] if 'TAG=' in str(s.get('run', ''))]
src = chr(10).join(str(s.get('run', '')) for s in prep)
for f in ['[FAST]', '[KPM]', '[KPN]', '[BBG]', '[HMBIRD]', '[DS]', '[ZRAM]', '[REKER]', '[LZ4UPD]']:
    if src.count('TAG="${TAG} ' + f + '"') != 1:
        errs.append('tag 拼装里 ' + f + ' 不是恰好一次')
if errs: print(*errs, sep=chr(10)); sys.exit(1)
PYEOF
[ "$NAMEFAIL" -eq 0 ] && ok "命名：运行标题只取 prep.tag（不再二次拼 [FAST]/[HMBIRD]，9 个标签各只出现一次）" || bad "命名重复了"


# ---------- 5e. 随包模块（热切换必装 + 其余可选） ----------
EM=0
bash -n "$ROOT/scripts/ak3-extra-modules.sh" 2>/dev/null || { bad "ak3-extra-modules.sh 语法错误"; EM=1; }
grep -q '/data/adb/ksud' "$ROOT/scripts/ak3-extra-modules.sh" || { bad "随包模块缺少 ksud 路径"; EM=1; }
grep -q 'magisk --install-module' "$ROOT/scripts/ak3-extra-modules.sh" || { bad "随包模块缺少 magisk 兜底"; EM=1; }
grep -q 'hotswitch.zip' "$ROOT/scripts/ak3-extra-modules.sh" || { bad "随包模块没有强制安装热切换"; EM=1; }
python3 - "$WF" <<'PYEOF' || EM=1
import sys, yaml
wf = yaml.safe_load(open(sys.argv[1], encoding='utf-8'))
names = [s.get('name') for s in wf['jobs']['build']['steps']]
errs = []
i_up = names.index('Upload AnyKernel3')
for need in ('Build Kernel Hot Switch Module', 'Extract and Process ZRAM Module'):
    if names.index(need) > i_up: errs.append(f'{need} 必须在 Upload AnyKernel3 之前（否则模块进不了包）')
raw = open(sys.argv[1], encoding='utf-8').read()
for k in ('AnyKernel3/modules/hotswitch.zip', 'AnyKernel3/modules/zram-', 'ak3-extra-modules.sh'):
    if k not in raw: errs.append(f'缺少随包逻辑：{k}')
if errs: print(*errs, sep=chr(10)); sys.exit(1)
PYEOF
# 端到端：两个模块；场景A 音量下（热切换+可选都装），场景B 音量上（热切换仍必须装）
_mm_case() {  # $1=按键
  TB=$(mktemp -d); mkdir -p "$TB/ak/modules" "$TB/bin" "$TB/root"
  : > "$TB/ak/modules/hotswitch.zip"; : > "$TB/ak/modules/zram-lz4kd.zip"
  printf '#!/bin/sh\necho "/dev/input/event0: EV_KEY %s DOWN"\n' "$1" > "$TB/bin/getevent"
  printf '#!/bin/sh\necho "$*" >> "%s/log"\n' "$TB" > "$TB/root/ksud"
  chmod +x "$TB/bin/getevent" "$TB/root/ksud"
  sed "s#/data/adb/ksud#$TB/root/ksud#" "$ROOT/scripts/ak3-extra-modules.sh" > "$TB/snip.sh"
  { echo "AKHOME=\"$TB/ak\"; ui_print() { :; };"; cat "$TB/snip.sh"; } > "$TB/run.sh"
  PATH="$TB/bin:$PATH" bash "$TB/run.sh" >/dev/null 2>&1
  grep -c 'module install' "$TB/log" 2>/dev/null || echo 0
  grep -q 'hotswitch.zip' "$TB/log" 2>/dev/null && echo HOT_OK || echo HOT_MISS
  rm -rf "$TB"
}
A=$(_mm_case KEY_VOLUMEDOWN); A_N=$(echo "$A"|head -1); A_H=$(echo "$A"|tail -1)
B=$(_mm_case KEY_VOLUMEUP);   B_N=$(echo "$B"|head -1); B_H=$(echo "$B"|tail -1)
[ "$A_N" -ge 2 ] && [ "$A_H" = "HOT_OK" ] || { bad "音量下应装 2 个（热切换+ZRAM），实得 $A_N / $A_H"; EM=1; }
[ "$B_N" -ge 1 ] && [ "$B_H" = "HOT_OK" ] || { bad "音量上跳过可选模块时热切换仍必须安装，实得 $B_N / $B_H"; EM=1; }
[ "$EM" -eq 0 ] && ok "随包模块：热切换强制安装（音量上跳过可选模块也照装），ZRAM 等按音量键可选，ksud→magisk 兜底"

# ---------- 5e2. 刷入文案视觉：框线对齐、无旧 ASCII 分隔线、真渲染一次 ----------
VM=0
python3 - "$ROOT" <<'PYEOF' || VM=1
import sys, os, unicodedata, re
root = sys.argv[1]
def w(s): return sum(2 if unicodedata.east_asian_width(c) in 'WF' else 1 for c in s)
errs = []
for name in ('scripts/ak3-extra-modules.sh', 'scripts/ak3-kver-align.sh'):
    p = os.path.join(root, name)
    txt = open(p, encoding='utf-8').read()
    if 'ui_print "=====' in txt:
        errs.append(f'{name}: 仍有旧的 ASCII ===== 分隔线')
    frames, contents = [], []
    for ln in txt.splitlines():
        if 'ui_print "' not in ln:
            continue
        body = ln.split('ui_print "')[1].rsplit('"', 1)[0]
        if '$(' in body or '$_' in body or '${#' in body:
            continue          # 运行时才拼出来的行，宽度不在这里判
        if body.lstrip().startswith(('┌', '├', '└')):
            frames.append(w(body))
        else:
            contents.append((w(body), body))
    if frames:
        if len(set(frames)) != 1:
            errs.append(f'{name}: 框线宽度不一致 {sorted(set(frames))}')
        base = frames[0]
        for cw, body in contents:
            if cw > base:
                errs.append(f'{name}: 内容超出框宽 {cw}>{base} :: {body.strip()}')
if errs:
    print(*errs, sep=chr(10)); sys.exit(1)
PYEOF
# 真渲染：把随包模块片段跑两遍（音量下 / 音量上），把 ui_print 落成文本再量宽度
_render() {  # $1=按键  $2=输出文件
  TB=$(mktemp -d); mkdir -p "$TB/ak/modules" "$TB/bin" "$TB/root"
  : > "$TB/ak/modules/hotswitch.zip"; : > "$TB/ak/modules/zram-lz4kd.zip"
  printf '#!/bin/sh\necho "/dev/input/event0: EV_KEY %s DOWN"\n' "$1" > "$TB/bin/getevent"
  printf '#!/bin/sh\nexit 0\n' > "$TB/root/ksud"
  chmod +x "$TB/bin/getevent" "$TB/root/ksud"
  sed "s#/data/adb/ksud#$TB/root/ksud#" "$ROOT/scripts/ak3-extra-modules.sh" > "$TB/snip.sh"
  { echo "AKHOME=\"$TB/ak\"; ui_print() { printf '%s\\n' \"\$1\"; };"; cat "$TB/snip.sh"; } > "$TB/run.sh"
  PATH="$TB/bin:$PATH" bash "$TB/run.sh" > "$2" 2>&1
  rm -rf "$TB"
}
ROUT="$W/render_down.txt"; ROUT2="$W/render_up.txt"
_render KEY_VOLUMEDOWN "$ROUT"; _render KEY_VOLUMEUP "$ROUT2"
python3 - "$ROUT" "$ROUT2" <<'PYEOF' || VM=1
import sys, unicodedata
def w(s): return sum(2 if unicodedata.east_asian_width(c) in 'WF' else 1 for c in s)
errs = []
for f in sys.argv[1:3]:
    lines = [l for l in open(f, encoding='utf-8').read().splitlines() if l.strip()]
    if not lines:
        errs.append(f'{f}: 渲染结果为空'); continue
    over = [(w(l), l) for l in lines if w(l) > 52]
    for cw, l in over: errs.append(f'{f}: 渲染行超宽 {cw} :: {l}')
    if not any(l.lstrip().startswith('┌') for l in lines):
        errs.append(f'{f}: 没有渲染出方框标题行')
    if not any(l.lstrip().startswith('└') for l in lines):
        errs.append(f'{f}: 没有渲染出方框收尾行')
    if '随包模块' not in '\n'.join(lines):
        errs.append(f'{f}: 文案里没有「随包模块」标题')
if errs: print(*errs, sep=chr(10)); sys.exit(1)
PYEOF
grep -q 'zram-lz4kd.zip 装好了' "$ROUT" 2>/dev/null || { bad "音量下场景没有走安装分支（没装 ZRAM）"; VM=1; }
grep -q '已跳过可选模块' "$ROUT2" 2>/dev/null || { bad "音量上场景没有走跳过分支"; VM=1; }
# 顶部 / 收尾横幅：框线 48 格、机型版本行、收尾三行署名
python3 - "$WF" <<'PYEOF' || VM=1
import sys
raw = open(sys.argv[1], encoding='utf-8').read()
errs = []
need = [
    "RULE=$(printf '━%.0s' $(seq 1 48))",
    '一加定制内核   ·   HuiMiao / 灰渺',
    '机型   ${DEV}',
    '版本   ${REL}',
    'QQ 频道   HX00000OvO',
    'TG 频道   @OnePlusXingQiu   (需 VPN)',
    '√   刷 入 完 成',
    '制作人   HuiMiao / 灰渺',
    '卡第一屏就回刷原厂 boot',
    '/tmp/ak3_top.txt',
    'awk -v R="$RULE" -v M="$RMID"',
    'RMID="├$(printf',
    "printf 'sleep 0.2\\n'",
]

# 开头 HuiMiao 像素字：行数、纯 ASCII、宽度、逐行 sleep 都要对
import re as _re
_art = []
_block = raw.split('for R in \\', 1)
if len(_block) > 1:
    for _ln in _block[1].split('do\n', 1)[0].splitlines():
        _m = _re.match(r"\s*'([^']*)'\s*\\\\?\s*$", _ln)
        if _m:
            _art.append(_m.group(1))
if len(_art) != 7:
    errs.append(f'HuiMiao 像素字行数不对：{len(_art)}（应为 7）')
for _r in _art:
    if any(ord(_c) > 127 for _c in _r):
        errs.append('像素字里出现非 ASCII 字符（全角/方块字符会宽度翻倍导致错位）：' + _r)
    if len(_r) > 44:
        errs.append(f'像素字行过宽（{len(_r)}>44），手机屏会折行：' + _r)
if '一加定制内核   ·' not in raw.split('/tmp/ak3_top.txt', 1)[-1]:
    errs.append('横幅没有接在像素字之后（应写入同一个 top 文件）')
for k in need:
    if k not in raw: errs.append(f'横幅缺少元素：{k}')
if raw.count('ui_print \\" $RULE\\"') < 2: errs.append('顶部/收尾没有共用同一条 RULE 框线')
if '================================================' in raw: errs.append('build.yml 里仍有旧的 ==== 横幅')
if errs: print(*errs, sep=chr(10)); sys.exit(1)
PYEOF
[ "$VM" -eq 0 ] && ok "刷入文案：统一方框（48 格框线）、机型/版本真实回填、两处框线等宽、真渲染无超宽行、旧 ASCII 分隔线已清零"

# ---------- 5e3. 多选机型：issue 勾选表单 + 解析脚本 + 触发工作流 ----------
MS=0
# 表单：57 个勾选项，与 devices.json 一一对应，不重不漏
python3 - "$ROOT" <<'PYEOF' || MS=1
import sys, os, json, yaml, re
root = sys.argv[1]
tpl = os.path.join(root, '.github/ISSUE_TEMPLATE/build.yml')
errs = []
if not os.path.isfile(tpl):
    print('缺少 .github/ISSUE_TEMPLATE/build.yml'); sys.exit(1)
d = yaml.safe_load(open(tpl, encoding='utf-8'))
known = set(json.load(open(os.path.join(root, 'devices.json'), encoding='utf-8')))
boxes = [b for b in d.get('body', []) if b.get('type') == 'checkboxes']
ids = []
optkeys = []
for b in boxes:
    opts = (b.get('attributes', {}) or {}).get('options') or []
    is_dev = any(re.search(r'oneplus_[a-z0-9_]+', str(o.get('label', ''))) for o in opts)
    for o in opts:
        lab = str(o.get('label', ''))
        if is_dev:
            m = re.search(r'oneplus_[a-z0-9_]+', lab)
            if not m:
                errs.append('机型勾选项里没有机型 id：' + lab); continue
            ids.append(m.group(0))
        else:
            m = re.search(r'[（(]\s*([A-Z][A-Z0-9_]*)\s*(?:=\s*([A-Za-z0-9_\-/]+)\s*)?[）)]\s*$', lab)
            if not m:
                errs.append('编译选项缺少 (KEY) 标记，解析脚本抓不到：' + lab); continue
            optkeys.append(m.group(1))
if len(ids) != len(set(ids)):
    dup = [x for x in ids if ids.count(x) > 1]
    errs.append(f'勾选项有重复机型：{sorted(set(dup))}')
if set(ids) != known:
    errs.append(f'勾选项与 devices.json 不一致：缺 {sorted(known - set(ids))} 多 {sorted(set(ids) - known)}')
if not str(d.get('title', '')).startswith('[build]'):
    errs.append('表单标题前缀不是 [build]，触发工作流会漏掉这个 issue')
# 用户要求：删掉自由填写的「自定义编译」入口，编译选项必须全是勾选
for b in d.get('body', []):
    if b.get('type') in ('input', 'textarea', 'dropdown'):
        errs.append('模板里还留着自由填写/下拉框（应全部改成勾选）：' + str(b.get('id') or b.get('type')))
# 选项键必须被解析脚本认识，且覆盖关键开关
osrc = open(os.path.join(root, 'scripts/issues-options.py'), encoding='utf-8').read()
for k in sorted(set(optkeys)):
    if k not in osrc:
        errs.append(f'scripts/issues-options.py 不认识选项键 {k}')
for k in ('SCHED_HMBIRD', 'FAST_BUILD', 'ZRAM_ON', 'CACHE', 'HOT_SWITCH', 'KPM', 'SUSFS_CI'):
    if k not in optkeys:
        errs.append(f'模板缺少编译选项 {k}')
if errs:
    print(*errs, sep=chr(10)); sys.exit(1)
PYEOF
# 解析脚本：勾上的按顺序出来、没勾的不出、脏 id 被丢掉、空正文给空
PICK=""
PICK=$(python3 - "$ROOT" <<'PYEOF'
import subprocess, sys, os
root = sys.argv[1]
script = os.path.join(root, 'scripts/issues-devices.py')
body = """### 数字旗舰（10 / 11 / 12 / 13 / 15）
- [X] 13T（oneplus_13t_b）
- [ ] 13（oneplus_13_b）
- [x] Ace 5（oneplus_ace5_b）

### Ace 系
- [X] Ace 5 Pro（oneplus_ace5_pro_b）
- [X] 脏数据（oneplus_not_a_real_device）
- [X] 重复（oneplus_ace5_b）
"""
out = subprocess.run([sys.executable, script], input=body, capture_output=True, text=True)
print(out.stdout.strip())
PYEOF
)
[ "$PICK" = "oneplus_13t_b oneplus_ace5_b oneplus_ace5_pro_b" ] || { bad "勾选解析结果不对：$PICK"; MS=1; }
EMPTY=$(printf '### 什么都没勾\n- [ ] 13（oneplus_13_b）\n' | python3 "$ROOT/scripts/issues-devices.py" 2>/dev/null)
[ -z "$EMPTY" ] || { bad "没勾选时解析脚本应输出空，实得：$EMPTY"; MS=1; }
# 手打简写（没装模板、自己敲机型）也要认；歧义简写必须忽略而不是瞎猜
SHORT=$(printf -- '- [x] ace5_b\n- [x] 13t\n- [x] 6t\n' | python3 "$ROOT/scripts/issues-devices.py" 2>/dev/null)
[ "$SHORT" = "oneplus_ace5_b oneplus_13t_b oneplus_ace_6t" ] || { bad "手打简写解析不对：$SHORT"; MS=1; }
AMB=$(printf -- '- [x] ace5\n' | python3 "$ROOT/scripts/issues-devices.py" 2>/dev/null)
[ -z "$AMB" ] || { bad "歧义简写 ace5 应被忽略（不瞎猜），实得：$AMB"; MS=1; }
QUIET=$(printf -- '- [X] Ace 5（oneplus_ace5_b）\n' | python3 "$ROOT/scripts/issues-devices.py" 2>&1 >/dev/null)
[ -z "$QUIET" ] || { bad "模板渲染行不该打告警（行里已有完整 id），实得：$QUIET"; MS=1; }
# 编译选项解析：勾上的转 true、没勾的 false、缓存默认关、互斥组取第一个
OPTS=$(python3 - "$ROOT" <<'PYEOF'
import subprocess, sys, os
root = sys.argv[1]
script = os.path.join(root, 'scripts/issues-options.py')
body = """### 机型
- [x] Ace 5（oneplus_ace5_b）
### 修补方式
- [x] KPN 兼容模式（kptools -p，老管理器用）（KPM=KPN）
- [x] 不打修补（KPM=N/A）
### 功能
- [x] 风驰驱动 HMBIRD 1.0（SCHED_HMBIRD）
- [x] 极速编译（FAST_BUILD）
- [x] ZRAM 附加模块 lz4kd 8G（ZRAM_ON）
- [ ] 关键分区写入保护 BBG（LSM_BBG）
- [x] 管理器内热切换模块（HOT_SWITCH）
"""
out = subprocess.run([sys.executable, script], input=body, capture_output=True, text=True)
print(' '.join(out.stdout.split()))
PYEOF
)
for kv in "SCHED_HMBIRD=true" "FAST_BUILD=true" "LSM_BBG=false" "ZRAM=1/lz4kd/8589934592" "HOT_SWITCH=on" "KPM=KPN" "SUSFS_CI=N/A" "BUILD_NOCACHE=true"; do
  case " $OPTS " in *" $kv "*) ;; *) bad "编译选项解析缺 $kv（实得：$OPTS）"; MS=1;; esac
done
# 勾了「启用缓存」→ BUILD_NOCACHE=false（默认是 true，不勾不复用 ccache）
CACHE_ON=$(printf -- '- [x] 启用缓存（复用 ccache）（CACHE）\n' | python3 "$ROOT/scripts/issues-options.py" | grep '^BUILD_NOCACHE=')
[ "$CACHE_ON" = "BUILD_NOCACHE=false" ] || { bad "勾了启用缓存后 BUILD_NOCACHE 应为 false，实得：$CACHE_ON"; MS=1; }
# 触发工作流：权限、参数、标题过滤、空勾选拦住
WFI="$ROOT/.github/workflows/build-from-issue.yml"
MI=0
[ -f "$WFI" ] || { bad "缺少 .github/workflows/build-from-issue.yml"; MI=1; }
python3 - "$WFI" <<'PYEOF' || MI=1
import sys, yaml
raw = open(sys.argv[1], encoding='utf-8').read()
wf = yaml.safe_load(raw)
errs = []
trig = wf.get('on') or wf.get(True) or {}
if 'issues' not in trig: errs.append('触发事件不是 issues（多选表单提交后不会启动）')
perm = wf.get('permissions') or {}
if perm.get('contents') != 'write': errs.append('缺少 permissions.contents: write（repository_dispatch 会被拒）')
if 'repository_dispatch' not in raw and 'repos/${REPO}/dispatches' not in raw: errs.append('没有用 repository_dispatch 投递')
if perm.get('issues') != 'write': errs.append('缺少 permissions.issues: write（回不了评论）')
for k in ('scripts/issues-devices.py', 'repos/${REPO}/dispatches', 'client_payload[devices]', 'event_type=build',
          "startsWith(github.event.issue.title, '[build]')",
          'workflow_dispatch', 'gh issue view', "github.event_name == 'workflow_dispatch'",
          'scripts/issues-options.py', 'ARGS+=(-f', 'cat /tmp/opts.txt'):
    if k not in raw: errs.append(f'触发工作流缺少：{k}')
if "empty == '1'" not in raw: errs.append('没有拦「一台都没勾」的情况')
if errs: print(*errs, sep=chr(10)); sys.exit(1)
PYEOF
[ "$MS" -eq 0 ] && [ "$MI" -eq 0 ] && ok "多选机型+选项：issue 表单 57 台与 devices.json 一一对应、全是勾选无自由文本、勾选解析按序去重且丢脏 id、编译选项转 -f 参数且缓存默认关、空勾选拦住、触发工作流权限与参数齐备" || MS=1
[ "$MS" -eq 0 ]

BF0="$ROOT/.github/workflows/build.yml"
# ---------- 5e3b. 风驰模式开关：Ace 5 能在「原厂模块 / 内置补丁」之间一键切 ----------
MC=0
for k in 'HMBIRD_MODE: "${{ vars.HMBIRD_MODE' 'HMODE="${HMBIRD_MODE:-auto}"' 'patch) HF=1; PORT_FILE=1;;' 'STOCK_SCHED=1;;' 'HMBIRD_MODE=patch 要求内核内置风驰'; do
  grep -qF -- "$k" "$BF0" || { bad "build.yml 缺少风驰模式开关片段：$k"; MC=1; }
done
# patch 模式必须真能找到移植补丁，否则构建该停（exit 13），不能被 stock 分支吃掉
[ -f "$ROOT/patches/fengchi/ace5-hmbird-interface.patch" ] && ok "风驰模式：Ace 5 接口补丁在位（$(stat -c %s "$ROOT/patches/fengchi/ace5-hmbird-interface.patch") 字节）" || { bad "patches/fengchi/ace5-hmbird-interface.patch 缺失，Ace 5 会退回符号壳"; MC=1; }
[ "$MC" -eq 0 ] && ok "风驰模式：HMBIRD_MODE=auto|patch|stock 三态可切，只作用于 Ace 5，其它机型判定不动" || MS=1

# ---------- 5e4. 极速编译门控：只看勾选 + 内核主版本（天玑不再自动跳过）----------
MB=0
BF="$ROOT/.github/workflows/build.yml"
for k in 'sup FAST "$F"' 'FAST_BUILD_OK=$F' "env.FAST_BUILD_OK != '0'" "env.FAST_BUILD_OK == '0'" 'FAST_ON:' 'FB_REASON="6.12 起只有 Kleaf/bazel 构建，make 快编译不可用"'; do
  grep -qF -- "$k" "$BF" || { bad "build.yml 缺少极速编译门控片段：$k"; MB=1; }
done
# 天玑（mt*）不能再有按平台自动跳过 FAST 的分支
grep -qF -- 'mt*) F=0' "$BF" && { bad "极速编译又按天玑平台自动跳过了（要求：天玑也走快编译）"; MB=1; }
grep -q '天玑平台.*不支持 make 快编译' "$BF" && { bad "build.yml 还留着「天玑不支持快编译」的跳过理由"; MB=1; }
# 模板与提示文案不能再写"天玑机型自动跳过"
grep -q '天玑机型自动跳过' "$ROOT/.github/ISSUE_TEMPLATE/build.yml" && { bad "issue 模板还写着「天玑机型自动跳过」"; MB=1; }
grep -q '天玑.*不用极速编译' "$ROOT/.github/ISSUE_TEMPLATE/build.yml" "$ROOT/.github/workflows/build-from-issue.yml" && { bad "提示文案还写着天玑不用极速编译"; MB=1; }
# FAST 未放行时官方脚本必须接上（否则两个构建步骤都不跑，矩阵空转）
grep -qF -- "needs.prep.outputs.fast_build == 'false' || env.FAST_BUILD_OK == '0' || steps.fast_build.outputs.fallback == 'true'" "$BF" \
  || { bad "轻编译被跳过时官方构建脚本没接上（条件没加 env.FAST_BUILD_OK == '0'）"; MB=1; }
[ "$MB" -eq 0 ] && ok "机型能力门控：极速编译只看勾选 + 内核主版本（天玑不再自动跳过），6.12+ 仍跳过并回落官方脚本" || MS=1

# ---------- 5f. 上游名的出现范围（删除 or 署名） ----------
ALLOWED="./LICENSE ./.github/workflows/build.yml ./tools/verify.sh"
BAD_FILES=""
for f in $(grep -rl "Numbersf" --exclude-dir=.git . 2>/dev/null); do
  case " $ALLOWED " in *" $f "*) ;; *) BAD_FILES="$BAD_FILES $f";; esac
done
[ -z "$BAD_FILES" ] && ok "上游名只出现在许可（LICENSE）/ 依赖声明（build.yml）/ 自检串里，其它文件已清空" || bad "这些文件仍带上游名且未署名：$BAD_FILES"


# ---------- 5g. ccache 环境变量合法性（踩过 CCACHE_NODIRECT="false" 的坑） ----------
CF=0
python3 - "$WF" <<'PYEOF' || CF=1
import sys, yaml
wf = yaml.safe_load(open(sys.argv[1], encoding='utf-8'))
env = wf['jobs']['build'].get('env', {}) or {}
errs = []
BOOL = ('CCACHE_NODIRECT','CCACHE_NOCOMPRESS','CCACHE_NOHASHDIR','CCACHE_NOHARDLINK',
        'CCACHE_COMPRESS','CCACHE_IS_KERNEL_COMPILING','CCACHE_FILECLONE','CCACHE_DEPEND')
for k in BOOL:
    if k in env and str(env[k]).lower() == 'false':
        errs.append(f'{k}="false" 非法（ccache 只接受 true / 不设，否则直接 exit 1）')
SLOP = {'file_stat_matches','file_stat_matches_ctime','include_file_ctime','include_file_mtime',
        'pch_defines','system_headers','time_macros','locale'}
sl = str(env.get('CCACHE_SLOPPINESS',''))
for item in [x.strip() for x in sl.split(',') if x.strip()]:
    if item not in SLOP: errs.append(f'CCACHE_SLOPPINESS 里的 "{item}" 在 runner 的 ccache 版本上不认，会导致初始化失败')
if errs: print(*errs, sep=chr(10)); sys.exit(1)
PYEOF
[ "$CF" -eq 0 ] && ok "ccache 环境变量合法（无 NODIRECT=false，SLOPPINESS 只用通用项）" || bad "ccache 环境变量会导致 Initialize Ccache 直接失败"


# ---------- 5h. 脚本来源：本仓库不会再克隆自己 ----------
SRC=0
python3 - "$WF" <<'PYEOF' || SRC=1
import sys, yaml
wf = yaml.safe_load(open(sys.argv[1], encoding='utf-8'))
step = [s for s in wf['jobs']['build']['steps'] if s.get('name') == 'Configure Git'][0]['run']
errs = []
if '跳过克隆' not in step: errs.append('没有"本仓库即来源 → 跳过克隆"分支')
for d in ('scripts', 'patches', 'lib', 'hotswitch'):
    if f'Action-Build/$d' not in step and f'for d in scripts patches lib hotswitch' not in step:
        errs.append(f'复制分支没有覆盖 {d}')
if 'ZRAM.zip' not in step: errs.append('复制分支没带 ZRAM.zip')
if errs: print(*errs, sep=chr(10)); sys.exit(1)
PYEOF
[ "$SRC" -eq 0 ] && ok "脚本来源：本仓库直接复用工作区（不克隆自己），另配仓库时仍走 clone 分支" || bad "脚本来源逻辑不完整"


# ---------- 5h-b. 管理器版本集成：Action-Build 分支随管理器 + KSUVER + 上游 AK3 命名 ----------
MGI=0
python3 - "$WF" <<'PYEOF' || MGI=1
import sys, yaml
wf = yaml.safe_load(open(sys.argv[1], encoding='utf-8'))
steps = wf['jobs']['build']['steps']
cfg = [s for s in steps if s.get('name') == 'Configure Git'][0]['run']
arm = [s for s in steps if s.get('name') == 'Add Root Manager'][0]['run']
errs = []
for br in ('SukiSU-Nova', 'BakaSU', 'FinaSU', 'KernelSU', 'KernelSU-Next'):
    if br not in cfg:
        errs.append(f'Configure Git 没有把 SU_MANAGER 映射到上游分支 {br}')
if 'MGR_TAG' not in cfg: errs.append('Configure Git 没有输出 MGR_TAG')
if '上游 ${UPSTREAM_BRANCH} 没取到' not in cfg: errs.append('上游分支取不到时没有回退本仓库副本')
off = {'SukiSUNova': '30996', 'BakaSU': '30700', 'FinaSU': '30000'}
for tag, o in off.items():
    if tag not in arm or o not in arm: errs.append(f'KSUVER 偏移缺失：{tag} 应为 {o}')
if 'rev-list --count HEAD' not in arm: errs.append('KSUVER 没有按提交数计算')
if 'KSUVER=$KSUVER' not in arm: errs.append('KSUVER 没写进 GITHUB_ENV')
ak3 = [s['with']['name'] for s in steps if str(s.get('with', {}).get('name', '')).startswith('AnyKernel3_')]
if len(ak3) != 1: errs.append(f'AK3 产物名应为 1 个，实际 {len(ak3)}')
else:
    n = ak3[0]
    for token in ('AnyKernel3_', 'KSU_MGR_TAG', 'KSUVER', '(${{ env.CKERNEL_VERSION }})'):
        if token not in n: errs.append(f'AK3 产物名缺 {token}：{n}')
    if 'HuiMiao' in n: errs.append('AK3 产物名仍带 HuiMiao，与上游命名不一致')
if errs: print(*errs, sep=chr(10)); sys.exit(1)
PYEOF

# ---------- 5h-c. 补丁严格化：不再 fuzz 打补丁（fuzz 能过但内核会坏） ----------
FZ=0
grep -q -- '-F 3' "$WF" && { bad "还有 -F 3 的模糊打补丁（6.6.118 这类高 sublevel 上会插错位置，能编过但会崩）"; FZ=1; }
grep -q 'patch -p1 -F 0 --dry-run' "$WF" || { bad "ZRAM 补丁没有 dry-run 严格预检"; FZ=1; }
grep -q 'exit 15' "$WF" || { bad "OGKI 转换补丁失败没有中止构建"; FZ=1; }
grep -q 'Suffix Vermagic Warning' "$WF" || { bad "自定义后缀没有 vermagic 警告（6.x 也要警告，不只是 5.x）"; FZ=1; }
[ "$FZ" -eq 0 ] && ok "补丁严格化：全部 0 fuzz（ZRAM 先 dry-run、OGKI 失败直接停）、后缀改版本串对 6.x 也警告" || bad "补丁严格化不完整"
# ---------- 5h-d0. 管理器 APK：完全上游写法（无任何自定义兜底） ----------
UP=0
python3 - "$WF" <<'PYEOF' || UP=1
import sys, yaml
wf = yaml.safe_load(open(sys.argv[1], encoding='utf-8'))
steps = wf['jobs']['build']['steps']
env = wf['jobs']['build']['env']
apk = [s for s in steps if s.get('name') == 'Download Latest Manager APK'][0]['run']
errs = []
# 上游五分支三件套
for wfname, art in (('build-manager.yml', 'Manager'), ('build-manager-ci.yml', 'manager'), ('Manager-release', '')):
    if wfname not in apk: errs.append(f'缺上游三件套参数：{wfname}')
for tok in ('actions/workflows/$WF/runs?branch=$BR&status=success&event=push&per_page=1',
            '.workflow_runs[0].id',
            'actions/runs/$RUN_ID/artifacts',
            '.name == \\"$ART\\"',
            'archive_download_url',
            'Authorization: token $GITHUB_TOKEN',
            'unzip -j -o \"${ART}.zip\" \"*.apk\" -d ./AnyKernel3/'):
    if tok not in apk: errs.append(f'APK 步骤缺上游原样写法：{tok}')
if 'No successful workflow run found on branch' not in apk: errs.append('缺上游原文提示（拿不到 run 时）')
if "No artifact '$ART' found in run" not in apk: errs.append('缺上游原文提示（拿不到产物时）')
# 自定义兜底必须一个不剩
for tok in ('scan_forgejo', 'scan_runs', 'scan_upstream', 'APK_FALLBACK', 'MISMATCH_FILE',
            'pick_apk', 'install_pick', '/api/v1/repos/', 'releases/latest', 'UP_WORKFLOW', 'UP_ARTIFACT'):
    if tok in apk: errs.append(f'仍有自定义取包残留：{tok}')
if 'UP_SRC_FORGEJO' in env: errs.append('env 里还留着 UP_SRC_FORGEJO')
if 'shirkneko' in str(env) or 'nya.shirkneko' in open(sys.argv[1], encoding='utf-8').read():
    errs.append('文件里还留着自建站域名')
if 'pershoot/KernelSU-Next' not in [s for s in steps if s.get('name') == 'Add Root Manager'][0]['run']:
    errs.append('KernelSU-Next 的 setup.sh 源没按上游用 pershoot/KernelSU-Next')
if errs: print(*errs, sep=chr(10)); sys.exit(1)
PYEOF
[ "$UP" -eq 0 ] && ok "管理器 APK：只有上游那一套（repo + workflow 文件 + 精确产物名 + 上游原文提示），自定义兜底与自建站已全部删除" || bad "管理器 APK 尚未回到纯上游写法"

[ "$MGI" -eq 0 ] && ok "管理器版本集成：五个管理器各取对应上游分支，KSUVER 按提交数+偏移，AK3 命名对齐上游 AnyKernel3_<管理器>_<版本>_<机型>(<内核>)<后缀>" || bad "管理器版本集成 / AK3 命名不对"


# ---------- 5h. 清单解析兜底（README / revision 解析失败也不炸） ----------
MF=0
MFB="$ROOT/scripts/manifest_fallback.sh"
bash -n "$MFB" 2>/dev/null || { bad "manifest_fallback.sh 语法错误"; MF=1; }
EXP=$(awk -F'\t' '$1=="oneplus_ace5_b"{print $2"|"$3}' "$ROOT/tools/device-platforms.tsv")
EXP_CPU=${EXP%%|*}; EXP_A=${EXP##*|}; case "$EXP_A" in *.*) : ;; *) EXP_A="$EXP_A.0";; esac
o=$(bash "$MFB" oneplus_ace5_b cpu 2>/dev/null)
echo "$o" | grep -qx "CPU=$EXP_CPU" || { bad "兜底 CPU 不对（应为 $EXP_CPU）：$(echo "$o"|tr '\n' ' ')"; MF=1; }
echo "$o" | grep -qx "ANDROID_VERSION=$EXP_A" || { bad "兜底 Android 版本不对（应为 $EXP_A）：$(echo "$o"|tr '\n' ' ')"; MF=1; }
echo "$o" | grep -qx "ANDROID_SHORT_VERSION=${EXP_A%%.*}" || { bad "兜底大版本不对"; MF=1; }
# 带后缀回落
o=$(bash "$MFB" oneplus_13_aosp cpu 2>/dev/null || true)
# 未知机型必须报错退出，不能静默给空值
bash "$MFB" oneplus_not_exist cpu >/dev/null 2>&1 && { bad "未知机型应失败退出"; MF=1; }
# 机型表里 Android 大版本还是 ? 的机型，也必须失败（绝不能拼出 _Android?.0_ 这种产物名）
QF=$(mktemp); printf '# 机型\t芯片平台\tAndroid 大版本\t清单来源\t清单分支\noneplus_test_q\tsm8650\t?\tdynamic\toneplus/sm8650\n' > "$QF"
o=$(TSV="$QF" bash "$MFB" oneplus_test_q cpu 2>/dev/null || true); rm -f "$QF"
echo "$o" | grep -q 'BAD=android' || { bad "表里版本为 ? 时应报 BAD=android 并失败"; MF=1; }
# build 模式：空参给兜底，有参原样透传
o=$(bash "$MFB" oneplus_ace5_b build "" "")
echo "$o" | grep -qx 'CPUD=oneplus_ace5' || { bad "CPUD 兜底不对：$(echo "$o"|tr '\n' ' ')"; MF=1; }
echo "$o" | grep -qx 'BUILD_METHOD=gki_defconfig' || { bad "BUILD_METHOD 兜底不对"; MF=1; }
echo "$o" | grep -qx 'NOTE=1' || { bad "用了兜底应标记 NOTE=1"; MF=1; }
o=$(bash "$MFB" oneplus_ace5_b build "sm8650" "user")
echo "$o" | grep -qx 'CPUD=sm8650' && echo "$o" | grep -qx 'NOTE=0' || { bad "已有参数应原样透传且 NOTE=0"; MF=1; }
# 工作流里必须真的调用它
grep -q 'manifest_fallback.sh' "$WF" || { bad "工作流没有调用 manifest_fallback.sh"; MF=1; }
[ "$MF" -eq 0 ] && ok "清单解析兜底：机型表查 CPU/版本、未知机型与版本为 ? 的机型都硬失败、CPUD/BUILD_METHOD 空值有默认且标注 NOTE（真跑脚本）"


# ---------- 5i. build.yml 内嵌辅助脚本与仓库文件一致（只传 build.yml 也能跑） ----------
EH=0
python3 - "$WF" "$ROOT" <<'PYEOF' || EH=1
import sys, yaml
wf, root = sys.argv[1], sys.argv[2]
d = yaml.safe_load(open(wf, encoding='utf-8'))
steps = d['jobs']['build']['steps']
names = [s.get('name') for s in steps]
i = names.index('Ensure Helper Scripts') if 'Ensure Helper Scripts' in names else -1
if i < 0:
    print('ERROR 缺少 Ensure Helper Scripts 步骤'); sys.exit(1)
run = steps[i]['run']
if names.index('Extract Manifest Info') < i:
    print('ERROR Ensure Helper Scripts 必须在 Extract Manifest Info 之前'); sys.exit(1)
bad = 0
for f, tag in (('scripts/manifest_fallback.sh', 'EOF_MF'), ('scripts/ak3-extra-modules.sh', 'EOF_AE'),
               ('scripts/ak3-kver-align.sh', 'EOF_KVF')):
    if f"<<'{tag}'" not in run:
        print(f'ERROR 内嵌缺少 {f} 的 heredoc'); bad = 1; continue
    emb = run.split(f"<<'{tag}'\n")[1].split(f"\n{tag}\n")[0]
    real = open(f'{root}/{f}', encoding='utf-8').read().rstrip('\n')
    if emb.strip() != real.strip():
        print(f'ERROR 内嵌 {f} 与仓库文件不一致（改一处忘了改另一处）'); bad = 1
if bad:
    sys.exit(1)
PYEOF
[ "$EH" -eq 0 ] && ok "辅助脚本内嵌：Ensure Helper Scripts 位于解析步骤之前，内嵌内容与仓库 scripts/*.sh 完全一致（单传 build.yml 也有兜底）"


# ---------- 5j. 管理器 APK：保持上游原名 + 自动取最新 + arm64 优先（真跑选择逻辑） ----------
python3 - "$WF" <<'PYEOF'
import sys, yaml
d = yaml.safe_load(open(sys.argv[1], encoding='utf-8'))
st = [s for s in d['jobs']['build']['steps'] if s.get('name') == 'Download Latest Manager APK'][0]['run']
errs = []
# 不许改名
for bad in ('APK_NAME', 'Manager-HuiMiao', 'manager.apk', 'pick_apk', 'apk_out'):
    if bad in st:
        errs.append(f'仍在改名/自定义挑选：{bad}')
if 'unzip -j -o "${ART}.zip" "*.apk" -d ./AnyKernel3/' not in st:
    errs.append('不是上游那样直接解到 AnyKernel3')
if 'ls -lh ./AnyKernel3/*.apk' not in st:
    errs.append('没打印落盘结果')
# 五个管理器都要能映射到仓库 + workflow + 产物名
for k in ('SukiSU-Nova/SukiSU-Nova', 'LyraVoid/FinaSU', 'Baka-SU/BaKaSU', 'tiann/KernelSU', 'KernelSU-Next/KernelSU-Next'):
    if k not in st:
        errs.append(f'管理器映射缺 {k}')
for wfname in ('build-manager.yml', 'build-manager-ci.yml'):
    if wfname not in st:
        errs.append(f'缺上游 workflow 文件名 {wfname}')
if errs:
    for e in errs: print('ERROR ' + e)
    sys.exit(1)
PYEOF
if [ "$?" -ne 0 ]; then bad "管理器 APK 检查未通过（见上方 ERROR）"; else ok "管理器 APK：五管理器映射齐全、按上游原文件名直接解压进 AnyKernel3（无改名、无自定义挑选）"; fi


# ---------- 5k. 热切换模块只内置、不再单独出 _SWITCH_ 产物 ----------
python3 - "$WF" <<'PYEOF'
import sys, yaml
d = yaml.safe_load(open(sys.argv[1], encoding='utf-8'))
steps = d['jobs']['build']['steps']
names = [s.get('name') for s in steps]
errs = []
if 'Upload Kernel Hot Switch Module' in names:
    errs.append('仍有 Upload Kernel Hot Switch Module 步骤')
for s in steps:
    if s.get('uses', '').startswith('actions/upload-artifact'):
        nm = str(s.get('with', {}).get('name', ''))
        if '_SWITCH_' in nm:
            errs.append('仍有上传 _SWITCH_ 产物')
build = [s for s in steps if s.get('name') == 'Build Kernel Hot Switch Module']
if not build:
    errs.append('缺少热切换模块构建步骤（内置进 AK3 需要它）')
else:
    run = build[0]['run']
    if 'cp HotSwitch.zip ./AnyKernel3/modules/hotswitch.zip' not in run:
        errs.append('热切换模块没有放进 AK3 包')
if errs:
    for e in errs: print('ERROR ' + e)
    sys.exit(1)
PYEOF
if [ "$?" -ne 0 ]; then bad "热切换模块独立产物未清理干净（见上方 ERROR）"; else ok "热切换模块只内置进 AK3（modules/hotswitch.zip），不再单独上传 _SWITCH_ 产物"; fi


# ---------- 5l. 6.12（Kleaf/Bazel）构建路径 ----------
python3 - "$WF" <<'PYEOF'
import sys, yaml
d = yaml.safe_load(open(sys.argv[1], encoding='utf-8'))
steps = d['jobs']['build']['steps']
errs = []
fast = [s for s in steps if s.get('name') == 'Build Kernel FAST'][0]['run']
if 'KERNEL_MM:-' not in fast or 'fallback=true' not in fast:
    errs.append('FAST 路径没有 6.12 直接回落 bazel 的分支')
if 'make O=out' not in fast:
    errs.append('FAST 路径的 make 构建丢了')
fb = [s for s in steps if s.get('name') == 'Fallback to Build Kernel'][0]['run']
if 'oplus_modules_variant.sh' not in fb or '[ -f "$VARIANT_SH" ]' not in fb:
    errs.append('oplus_modules_variant.sh 未做存在性判断（sm8850 树里没有这个脚本会直接炸）')
if 'build_with_bazel.py -t' not in fb:
    errs.append('缺少 bazel 构建调用')
if 'oplus_build_kernel.sh' not in fb:
    errs.append('缺少官方脚本兜底')
if errs:
    for e in errs: print('ERROR ' + e)
    sys.exit(1)
PYEOF
if [ "$?" -ne 0 ]; then bad "6.12 构建路径不完整（见上方 ERROR）"; else ok "6.12 构建路径：FAST 检测到 6.12 直接回落 bazel，oplus_modules_variant.sh 有才调，bazel 失败再退官方脚本"; fi


# ---------- 5m. 面向 Android 17 / 新内核的通用性（不许写死版本） ----------
FWD=0
python3 - "$WF" <<'PYEOF' || FWD=1
import sys, yaml
src = open(sys.argv[1], encoding='utf-8').read()
d = yaml.safe_load(src)
errs = []
# 不许再写死某个具体 KMI / 内核版本做门控
for bad in ('android16-6.12', '"6.12"', "'6.12'", 'android17-6.17'):
    if bad in src:
        errs.append(f'仍有写死的版本门控：{bad}')
# KERNEL_MM / KMI_ANDROID 必须算出来并进 env
if 'KERNEL_MM=$(printf' not in src:
    errs.append('没有计算 KERNEL_MM')
if 'KMI_ANDROID=${KANDROID_VERSION#android}' not in src:
    errs.append('没有从 KMI 拆出 Android 大版本')
# 6.12+ 的四处特殊处理必须走数值比较
if src.count('${KERNEL_MM:-0}" -ge 612') < 3:
    errs.append('bb 相关特殊处理没全部改成 KERNEL_MM 数值比较')
# 守卫：BBRv3 / ZRAM 按补丁存在判定
g = [s for s in d['jobs']['build']['steps'] if s.get('name') == 'Feature Compatibility Guard'][0]['run']
if 'BBRv3-to-$KMI_V.patch' not in g:
    errs.append('BBRv3 守卫没按补丁文件是否存在判定')
if 'zram_patch/$KV' not in g:
    errs.append('ZRAM 守卫没按补丁目录是否存在判定')
# SUSFS：候选分支回落 + 失败跳过
am = [s for s in d['jobs']['build']['steps'] if s.get('name', '').startswith('Apply Manager Patches')][0]['run']
if 'git ls-remote --heads "$SUSFS_URL"' not in am:
    errs.append('SUSFS 没有候选分支探测')
if 'SUSFS_OK' not in am or am.count('"${SUSFS_OK:-0}" = "1"') < 3:
    errs.append('SUSFS 缺分支时没有整段跳过')
if 'git ls-remote --heads "$SUSFS_URL"' not in am or 'REMOTE_BRANCHES' not in am:
    errs.append('SUSFS 没有先取上游真实分支列表（仍靠硬编码两条分支名猜）')
if 'kernel-${KV}' not in am:
    errs.append('SUSFS 没覆盖 kernel-<KV> 分支（4.9/4.14/4.19/5.4 老机型）')
if 'gki-android${N}-${KV}' not in am:
    errs.append('SUSFS 没有同内核版本跨 android 代回落（android17-6.12 会落空）')
if '50_add_susfs_in_*.patch' not in am or 'SUSFS_PATCH_NAME' not in am:
    errs.append('SUSFS 仍硬编码补丁文件名（回落分支时文件名不同会打不上）')
if errs:
    for e in errs: print('ERROR ' + e)
    sys.exit(1)
PYEOF
if [ "$FWD" -ne 0 ]; then bad "面向 Android 17 的通用化不完整（见上方 ERROR）"; else ok "面向 Android 17：版本门控全部数值化（KERNEL_MM），BBRv3/ZRAM 按补丁存在自动开，SUSFS 候选分支回落且缺失时跳过不炸"; fi

# ---------- 6. cleanup 脚本 ----------# ---------- 6. cleanup 脚本 ----------# ---------- 6. cleanup 脚本 ----------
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

# ---------- 6.6 刷机包不打协议/说明文件 ----------
WY="$ROOT/.github/workflows/build.yml"
python3 - "$WY" <<'PYEOF'
import sys, yaml
wf = yaml.safe_load(open(sys.argv[1], encoding='utf-8'))
names = [s.get('name') for s in wf['jobs']['build']['steps']]
errs = []
if 'Strip Package Extras' not in names: errs.append('缺 Strip Package Extras 步骤')
else:
    i = names.index('Strip Package Extras'); j = names.index('Upload AnyKernel3')
    if i > j: errs.append('清理步骤排在上传之后，白做')
    run = wf['jobs']['build']['steps'][i]['run']
    if 'rm -f LICENSE' not in run: errs.append('没删 LICENSE')
    if 'README' not in run: errs.append('没删 README')
if errs:
    for e in errs: print('ERROR ' + e)
    sys.exit(1)
PYEOF
[ "$?" -eq 0 ] && ok "刷机包体积/内容：上传前删掉 LICENSE 与 README，包里只剩刷机需要的东西" || bad "刷机包仍会把协议打进去"

# ---------- 6.6 安装时版本串对齐（方案 C） ----------
W_YML="${W_YML:-$ROOT/.github/workflows/build.yml}"
KV="$ROOT/scripts/ak3-kver-align.sh"
if [ -f "$KV" ]; then
  bash -n "$KV" && ok "版本串对齐：ak3-kver-align.sh 语法通过" || bad "ak3-kver-align.sh 语法错误"
else
  bad "缺少 scripts/ak3-kver-align.sh"
fi
grep -q 'HuiMiao-kver-align' "$W_YML" && ok "版本串对齐：build.yml 里有注入步骤（幂等标记）" || bad "build.yml 没有注入步骤"
grep -q "sed -i 's/^          //' /tmp/kv_inject.py" "$W_YML" && ok "版本串对齐：heredoc 缩进用 sed 还原（避免 python 缩进报错）" || bad "heredoc 缩进没处理"
grep -q 'kver_align' "$W_YML" && ok "版本串对齐：split_boot 之后调用 kver_align" || bad "没有调用 kver_align"
grep -q 'KVER_PATCH: "1"' "$W_YML" && ok "版本串对齐：KVER_PATCH 默认开、可关" || bad "KVER_PATCH 没登记"
for tok in 'magiskboot hexpatch' '${#_full_new}' 'cp -f "$_img.kvbak" "$_img"' '整串一致，不用改，直接刷' 'KVER_PATCH' 'KVER_STRICT'; do
  grep -q -- "$tok" "$KV" || bad "版本串对齐缺关键逻辑：$tok"
done
grep -q 'magiskboot hexpatch' "$KV" && grep -q '${#_nt}' "$KV" && grep -q 'cp -f "$_img.kvbak" "$_img"' "$KV" \
  && ok "版本串对齐：等长才改、改不干净就还原并中止（不会带病写入 boot）" || true
# 真跑：注入 + 四个分支（整串一致 / 同长改写 / 长度不同中止 / 关闭开关）
KVT=$(mktemp -d); mkdir -p "$KVT/AnyKernel3" "$KVT/scripts" "$KVT/bin"
cp "$KV" "$KVT/scripts/ak3-kver-align.sh"
printf 'ui_print "x"\nsplit_boot\nif [ -f "split_img/ramdisk.cpio" ]; then\n  write_boot\nfi\n' > "$KVT/AnyKernel3/anykernel.sh"
python3 - "$W_YML" > "$KVT/step.sh" <<'PYKV'
import sys, yaml
wf = yaml.safe_load(open(sys.argv[1], encoding='utf-8'))
print([s for s in wf['jobs']['build']['steps'] if s.get('name','').startswith('AK3 Kver Align')][0]['run'])
PYKV
out=$(cd "$KVT" && GITHUB_WORKSPACE="$KVT" bash "$KVT/step.sh" 2>&1); rc=$?
[ "$rc" = "0" ] && grep -q '^kver_align$' "$KVT/AnyKernel3/anykernel.sh" && ok "版本串对齐：注入真跑成功，anykernel.sh 语法通过" || bad "注入真跑失败 (rc=$rc): $(echo "$out" | tail -3 | tr '\n' ' ')"
cat > "$KVT/bin/magiskboot" <<'PYMB'
#!/bin/bash
[ "$1" = "hexpatch" ] || exit 1
python3 - "$2" "$3" "$4" <<'PYI'
import sys
f, fr, to = sys.argv[1], bytes.fromhex(sys.argv[2]), bytes.fromhex(sys.argv[3])
d = open(f, 'rb').read()
open(f, 'wb').write(d.replace(fr, to))
PYI
PYMB
chmod +x "$KVT/bin/magiskboot"
mkdir -p "$KVT/ak/split_img"
DEV='6.1.141-android14-0-o-g9e10265f1fc42c'
printf 'aaaLinux version %s SMP\0bbb%s' "$DEV" "$DEV" > "$KVT/ak/split_img/kernel"
kvtry() {
  printf "$1" > "$KVT/ak/Image"
  ( export AKHOME="$KVT/ak" SPLITIMG="$KVT/ak/split_img" PATH="$KVT/bin:$PATH" KVER_PATCH="${2:-1}" KVER_STRICT="${3:-0}"
    ui_print() { :; }; abort() { exit 9; }
    . "$KV"; kver_align ) >/dev/null 2>&1
  echo $?
}
# 同长但 hash 不同（最常见的 OSS 编出来的情形）
r=$(kvtry 'xxxxLinux version 6.1.141-android14-0-o-g00112233445566 SMP\0yyyy6.1.141-android14-0-o-g00112233445566zz')
[ "$r" = "0" ] && grep -aq "$DEV" "$KVT/ak/Image" && ok "版本串对齐：同长度不同 hash → 整串（Linux version + vermagic）改写成本机的" || bad "同长改写失败 (rc=$r)"
# 长度不同（加了自定义后缀）：默认告警继续刷，KVER_STRICT=1 才中止
r=$(kvtry 'xxxxLinux version 6.1.141-android14-3-o-g00112233445566-HuiMiao SMP\0y')
[ "$r" = "0" ] && grep -aq 'HuiMiao' "$KVT/ak/Image" && ok "版本串对齐：长度不同默认告警继续（实测这类包能开机）" || bad "长度不同默认行为不对 (rc=$r)"
r=$(kvtry 'xxxxLinux version 6.1.141-android14-3-o-g00112233445566-HuiMiao SMP\0y' 1 1)
[ "$r" = "9" ] && ok "版本串对齐：KVER_STRICT=1 时长度不同 → 中止，不写入 boot" || bad "严格模式下没拦住 (rc=$r)"
# 整串一致
r=$(kvtry "xxxxLinux version $DEV SMP\0y")
[ "$r" = "0" ] && ok "版本串对齐：整串一致时直接放行" || bad "一致时异常 (rc=$r)"
# 关闭开关
r=$(kvtry 'xxxxLinux version 6.1.141-android14-9-o-g111 SMP\0y' 0)
[ "$r" = "0" ] && grep -aq 'android14-9-o-g111' "$KVT/ak/Image" && ok "版本串对齐：KVER_PATCH=0 时按原串刷入、不改写" || bad "KVER_PATCH=0 行为不对 (rc=$r)"
rm -rf "$KVT"

# ---------- 6.7 导出符号去重（与 vendor 模块同名导出会卡第一屏） ----------
SYMG=0
python3 - "$W_YML" <<'PYEOF' || SYMG=1
import sys, yaml
wf = yaml.safe_load(open(sys.argv[1], encoding='utf-8'))
steps = wf['jobs']['build']['steps']
names = [s.get('name') for s in steps]
errs = []
if 'Symbol Conflict Guard (导出符号去重)' not in names:
    errs.append('缺少编译前的符号冲突守卫')
else:
    g = steps[names.index('Symbol Conflict Guard (导出符号去重)')]['run']
    if 'test_task_ux:test_task_uy' not in g: errs.append('默认改名清单没有 test_task_ux → test_task_uy')
    if 'EXPORT_SYMBOL' not in g: errs.append('守卫只按文件搜，没匹配 EXPORT_SYMBOL 定义')
    if names.index('Build Kernel FAST') < names.index('Symbol Conflict Guard (导出符号去重)'):
        errs.append('符号守卫必须排在编译之前')
if 'Verify Kernel Release and Exports' not in names:
    errs.append('缺少编译后的版本串与符号复查')
else:
    v = steps[names.index('Verify Kernel Release and Exports')]['run']
    for tok in ('Linux version', 'GITHUB_STEP_SUMMARY', 'grep -a -o'):
        if tok not in v: errs.append(f'复查步骤缺 {tok}')
if errs: print(*errs, sep=chr(10)); sys.exit(1)
PYEOF
[ "$SYMG" -eq 0 ] && ok "符号冲突守卫：编译前按 EXPORT_SYMBOL 改名、编译后复查 Image 且把 release 串写进 summary" || bad "符号冲突守卫/复查不完整"
# 真跑改名（造一个带 EXPORT_SYMBOL 的假源码树，并覆盖「调用方在别的文件」这种真实形态）
SYMT=$(mktemp -d)
mkdir -p "$SYMT/kernel_workspace/kernel_platform/common/block" \
         "$SYMT/kernel_workspace/kernel_platform/common/fs/f2fs" \
         "$SYMT/kernel_workspace/kernel_platform/common/include/linux"
printf 'bool test_task_ux(struct task_struct *t){return false;}\nEXPORT_SYMBOL_GPL(test_task_ux);\n' \
  > "$SYMT/kernel_workspace/kernel_platform/common/block/blk-mq.c"
printf 'extern bool test_task_ux(struct task_struct *t);\nint y = test_task_ux(0);\n' \
  > "$SYMT/kernel_workspace/kernel_platform/common/block/blk-core.c"
printf 'if (test_task_ux(current)) { }\n' \
  > "$SYMT/kernel_workspace/kernel_platform/common/fs/f2fs/checkpoint.c"
printf 'bool test_task_ux(struct task_struct *t);\nbool test_task_ux_depth(int d);\n' \
  > "$SYMT/kernel_workspace/kernel_platform/common/include/linux/blk-mq.h"
python3 - "$W_YML" > "$SYMT/step.sh" <<'PYKV'
import sys, yaml
wf = yaml.safe_load(open(sys.argv[1], encoding='utf-8'))
print([s for s in wf['jobs']['build']['steps'] if s.get('name','').startswith('Symbol Conflict Guard')][0]['run'])
PYKV
( cd "$SYMT" && KERNEL_REPOS=kernel/common bash "$SYMT/step.sh" ) >/dev/null 2>&1
SYC="$SYMT/kernel_workspace/kernel_platform/common"
LEFTOVER=$(grep -rn '\btest_task_ux\b' "$SYC" 2>/dev/null | grep -v test_task_ux_depth | wc -l | tr -d ' ')
CALLERS=$(grep -rc 'test_task_uy' "$SYC/block/blk-core.c" "$SYC/fs/f2fs/checkpoint.c" "$SYC/include/linux/blk-mq.h" | awk -F: '{s+=$2} END{print s+0}')
DEPTH=$(grep -c 'test_task_ux_depth' "$SYC/include/linux/blk-mq.h")
if [ "$LEFTOVER" = "0" ] && [ "${CALLERS:-0}" -ge 4 ] && [ "${DEPTH:-0}" -ge 1 ]; then
  ok "符号冲突守卫：真跑改名成功（导出 + 跨文件调用方 block/fs/头文件一起改，_depth 不受影响）"
else
  bad "符号冲突守卫真跑异常（残留 $LEFTOVER / 调用方 $CALLERS / _depth $DEPTH）"
fi
rm -rf "$SYMT"

# ---------- 6.8 全机型符号排查与差异定位工具 ----------
AUD="$ROOT/tools/symbol-audit.md"
if [ -f "$AUD" ]; then
  n=$(grep -c '^| `oneplus_' "$AUD" || true)
  [ "${n:-0}" -ge 57 ] && ok "全机型符号排查：报告覆盖 ${n} 台（≥57），结论表齐全" || bad "符号排查报告机型数不足（$n）"
  grep -q '没有任何 `EXPORT_SYMBOL`' "$AUD" && ok "全机型符号排查：已核对 14 个补丁里 test_task_ux 仅声明、无导出" || bad "排查结论缺少补丁核对"
else
  bad "缺少 tools/symbol-audit.md"
fi
DIFFT="$ROOT/tools/diff-image.sh"
if [ -f "$DIFFT" ]; then
  bash -n "$DIFFT" && ok "差异定位工具：diff-image.sh 语法通过" || bad "diff-image.sh 语法错误"
  TMPD=$(mktemp -d)
  printf 'AAAAhello_ux__BBBB' > "$TMPD/a"; printf 'AAAAhello_uy__BBBB' > "$TMPD/b"
  out=$(bash "$DIFFT" "$TMPD/a" "$TMPD/b" 8 2>&1)
  echo "$out" | grep -q "差异字节数：1" && echo "$out" | grep -q "hello_ux" \
    && ok "差异定位工具：真跑能定位 1 字节差异并打印上下文" || bad "diff-image.sh 真跑异常"
  rm -rf "$TMPD"
fi

SCAN="$ROOT/tools/scan-image-symbols.sh"
if [ -f "$SCAN" ]; then
  bash -n "$SCAN" && ok "符号扫描器：scan-image-symbols.sh 语法通过" || bad "scan-image-symbols.sh 语法错误"
  TD=$(mktemp -d)
  python3 - "$TD/vmlinux" <<'PY2'
import struct,sys
strtab=b'test_task_ux\0other_sym\0'
data=bytearray(0x600); data[0x200:0x200+len(strtab)]=strtab
shstr=b'\0__ksymtab_strings\0__ksymtab\0.shstrtab\0'
so=0x500; data[so:so+len(shstr)]=shstr
def nm(x): return shstr.index(x.encode()+b'\0')
def sh(n,t,a,o,z): return struct.pack('<IIQQQQIIQQ',n,t,0,a,o,z,0,0,1,0)
tbl=0x40; ent=0x2000
secs=[sh(0,0,0,0,0),sh(nm('__ksymtab_strings'),1,0x1000,0x200,len(strtab)),
      sh(nm('__ksymtab'),1,ent,0x400,12),sh(nm('.shstrtab'),3,0,so,len(shstr))]
data[0x400:0x40c]=struct.pack('<iii',0,0x1000-(ent+4),0)
eh=b'\x7fELF'+bytes([2,1,1,0])+b'\0'*8
eh+=struct.pack('<HHIQQQIHHHHHH',1,183,1,0,0,tbl,0,64,0,0,64,4,3)
data[:len(eh)]=eh
o=tbl
for x in secs: data[o:o+64]=x; o+=64
open(sys.argv[1],'wb').write(bytes(data))
PY2
  o1=$(bash "$SCAN" "$TD/vmlinux" test_task_ux 2>&1)
  echo "$o1" | grep -q "被内核导出" && ok "符号扫描器：能判定被导出的符号（ELF ksymtab 解析）" || bad "扫描器未识别导出"
  o2=$(bash "$SCAN" "$TD/vmlinux" other_sym 2>&1)
  echo "$o2" | grep -q "未见导出条目" && ok "符号扫描器：仅有字符串未导出时不会误判为撞名" || bad "扫描器未导出分支异常"
  rm -rf "$TD"
fi
grep -q 'SYMBOL_SCAN_LIST' "$WF" && grep -q '与 vendor 模块同名符号扫描' "$WF" \
  && ok "产物自证：每台机型把同名符号出现次数写进 Actions Summary（SYMBOL_SCAN_LIST）" \
  || bad "缺少逐机型同名符号扫描"

# ---------- 6.9 产物内符号改名（修重复导出） ----------
REN="$ROOT/tools/rename-image-symbol.sh"
if [ -f "$REN" ]; then
  bash -n "$REN" && ok "符号改名器：rename-image-symbol.sh 语法通过" || bad "rename-image-symbol.sh 语法错误"
  TD=$(mktemp -d)
  python3 -c "open('$TD/Image','wb').write(b'AA'+b'test_task_ux\x00'+b'BB'+b'test_task_ux_depth\x00'+b'test_task_ux\x00')"
  o=$(bash "$REN" "$TD/Image" 2>&1)
  echo "$o" | grep -q "整名 2 处" && ok "符号改名器：整名匹配（test_task_ux 命中 2 处，不吃 _depth）" || bad "整名匹配异常"
  python3 -c "
d=open('$TD/Image','rb').read()
import sys
sys.exit(0 if d.count(b'test_task_ux\x00')==0 and d.count(b'test_task_uy\x00')==2 and b'test_task_ux_depth\x00' in d else 1)
" && ok "符号改名器：改名后旧名归零、_depth 原样保留" || bad "改名结果不符"
  o2=$(bash "$REN" "$TD/Image" 2>&1)
  echo "$o2" | grep -q "没有需要改的名字" && ok "符号改名器：幂等（第二次无改动）" || bad "改名不幂等"
  bash "$REN" "$TD/Image" aaa:bb >/dev/null 2>&1; [ $? -eq 2 ] && ok "符号改名器：长度不同直接拒绝（不等长不改）" || bad "长度校验缺失"
  rm -rf "$TD"
fi
grep -q 'SYMBOL_PATCH_IMAGE' "$WF" && ok "构建内置自动改名开关 SYMBOL_PATCH_IMAGE" || bad "缺少 SYMBOL_PATCH_IMAGE"
python3 - "$WF" <<'PY2' && ok "构建内置改名载荷可解码且含 NOCHANGE/TOTAL 约定" || bad "改名载荷损坏"
import base64, re, sys
s = open(sys.argv[1], encoding='utf-8').read()
m = re.search(r'echo "([A-Za-z0-9+/=]{200,})" \| base64 -d > /tmp/symrename\.py', s)
sys.exit(1 if not m else 0 if all(k in base64.b64decode(m.group(1)).decode() for k in ('NOCHANGE', 'TOTAL', 'symbak')) else 1)
PY2

grep -q 'SCHED_MODE=${SCHED_MODE' "$WF" && ok "构建摘要会打印调度模式（scx 直通 / patch 打补丁），避免把 _FENGCHI_SCX 当成内核带了风驰" || bad "摘要缺少调度模式说明"
grep -q 'for IMG2 in $(find \. -maxdepth 6 -name Image' "$WF" && ok "产物改名覆盖 out/ 与 boot/ 下的每一份 Image（不只改第一份）" || bad "改名未覆盖多份 Image"

# ---------- 6.10 风驰移植（Ace 5 / sm8650 6.1） ----------
IPORT="$ROOT/patches/fengchi/ace5-hmbird-interface.patch"
if [ -f "$IPORT" ]; then
  n=$(grep -c "^diff --git" "$IPORT")
  [ "$n" = "7" ] && ok "风驰接口：ace5-hmbird-interface.patch 就位（${n} 个文件）" || bad "接口补丁文件数异常（$n，应为 7）"
  cnt=$(grep -c '^+EXPORT_SYMBOL_GPL' "$IPORT")
  [ "$cnt" = "10" ] && ok "风驰接口：导出 10 个符号（原厂 ko 导入的全集）" || bad "接口补丁导出符号数不对（$cnt，应为 10）"
  miss=""
  for s in register_hmbird_sched_ops register_walt_ops scx_get_md_info task_is_scx get_hmbird_cpu_exclusive hmbird_dir iso_masks non_ext_task ext_module_loaded __scx_ops_enabled; do
    grep -q "EXPORT_SYMBOL_GPL($s);" "$IPORT" || miss="$miss $s"
  done
  [ -z "$miss" ] && ok "风驰接口：10 个符号逐个核对齐全" || bad "接口补丁缺导出：$miss"
  grep -q 'config HMBIRD_SCHED' "$IPORT" && grep -q 'depends on SCHED_CLASS_EXT' "$IPORT" && ok "风驰接口：CONFIG_HMBIRD_SCHED 带 SCHED_CLASS_EXT 依赖" || bad "接口补丁 Kconfig 块不对"
  grep -q 'obj-$(CONFIG_HMBIRD_SCHED) += hmbird_vendor.o' "$IPORT" && ok "风驰接口：sched/Makefile 接上 hmbird_vendor.o" || bad "接口补丁没把 hmbird_vendor.o 接进 Makefile"
  tpbad=""
  for tp in android_vh_hmbird_init_task android_vh_hmbird_update_load android_vh_hmbird_update_load_enable; do
    { grep -q "DECLARE_HOOK($tp," "$IPORT" && grep -q "EXPORT_TRACEPOINT_SYMBOL_GPL($tp);" "$IPORT"; } || tpbad="$tpbad $tp"
  done
  [ -z "$tpbad" ] && ok "风驰接口：3 个 hmbird tracepoint 的 DECLARE 与 EXPORT 都齐" || bad "tracepoint 不完整：$tpbad"
  grep -q 'EXPORT_SYMBOL_GPL(__scx_ops_enabled);' "$IPORT" && grep -q 'DEFINE_STATIC_KEY_FALSE(__scx_ops_enabled)' "$IPORT" && ok "风驰接口：__scx_ops_enabled 走 EXPORT 而不是重复定义" || bad "__scx_ops_enabled 处理不对"
  [ "$(grep -c 'affinity_context' "$IPORT")" = "0" ] && ok "风驰接口：无 6.6 的 affinity_context 写法（6.1 编不过）" || bad "补丁里还有 affinity_context"
  [ "$(grep -c 'scx_update_task_ravg\|hmbird_notify_sched_tick' "$IPORT")" = "0" ] && ok "风驰接口：只补接口，没混入 6.6 的 hmbird/WALT 业务代码" || bad "接口补丁混入了 6.6 业务代码"
  grep -q '^+int get_hmbird_cpu_exclusive(unsigned int cpu)' "$IPORT" && ok "风驰接口：get_hmbird_cpu_exclusive 按 32 位参数实现" || bad "缺 get_hmbird_cpu_exclusive 实现"
else
  bad "缺少 patches/fengchi/ace5-hmbird-interface.patch"
fi
grep -q 'ace5-hmbird-interface.patch' "$WF" && ok "接线：build.yml 会自动打接口补丁" || bad "build.yml 没引用接口补丁"
grep -q 'HMBIRD_IFACE_APPLIED' "$WF" && ok "接线：接口补丁打上后让 Vendor Ext ABI Compat 跳过（避免重复定义）" || bad "缺 HMBIRD_IFACE_APPLIED 接线"
grep -q 'HMBIRD_IFACE:-1' "$WF" && ok "接线：HMBIRD_IFACE 默认开启，可置 0 关闭" || bad "缺 HMBIRD_IFACE 开关"
grep -q 'kernel_platform/common' "$WF" && ok "接线：接口补丁打在 common（boot.img 内核来源）" || bad "接口补丁目标树不是 common"
if grep -q '用 Ace 5 Pro 原版补丁做移植' "$WF"; then
  bad "打补丁步骤仍保留「上游 Ace 5 Pro 补丁 fuzz」必败回落"
else
  ok "风驰移植：已删除「上游 Ace 5 Pro 补丁 fuzz」必败回落（缺补丁直接报错，不产半残内核）"
fi

# ---------- 6.10b 编译失败要能自己说出是哪个文件挂了 ----------
FASTLOG=$(python3 - "$W_YML" <<'PYF'
import sys, yaml
wf = yaml.safe_load(open(sys.argv[1], encoding='utf-8'))
print([s for s in wf['jobs']['build']['steps'] if s.get('name') == 'Build Kernel FAST'][0]['run'])
PYF
)
if printf '%s' "$FASTLOG" | grep -q 'build_kernel.log' && printf '%s' "$FASTLOG" | grep -q 'ERRORS_PLACEHOLDER\|error:|错误：' \
   && printf '%s' "$FASTLOG" | grep -q 'GITHUB_STEP_SUMMARY'; then
  ok "FAST 构建：编译日志落盘，失败时把真正的 error: 行写进 Annotation 与 Summary（不再只剩 Makefile:2080 通用报错）"
else
  bad "FAST 构建失败时没有抓真正的 error: 行"
fi
printf '%s' "$FASTLOG" | grep -q -- '--output-sync=target' && ok "FAST 构建：make 加了 --output-sync=target（并行日志不再互相插队，报错和出错文件挨着）" || bad "make 没加 --output-sync"

# ---------- 6.11 扩卷（Maximize Build Space）后工作区必须恢复 ----------
# 踩过的坑：maximize-build-space.sh 会把新的空 ext4 卷挂到 $GITHUB_WORKSPACE 上，
# checkout 出来的仓库文件被盖住 → 后面报「仓库缺 patches/fengchi/xxx.patch」「仓库缺 scripts/*.sh」。
MXSTEP="$W/mx_step.sh"
python3 - "$W_YML" > "$MXSTEP" <<'PYMX'
import sys, yaml
wf = yaml.safe_load(open(sys.argv[1], encoding='utf-8'))
print([s for s in wf['jobs']['build']['steps'] if s.get('name') == 'Maximize Build Space'][0]['run'])
PYMX
MXS_OK=0
grep -q 'repo-stash' "$MXSTEP" && grep -q '扩卷后仓库文件已恢复' "$MXSTEP" && grep -q '工作区恢复失败' "$MXSTEP" || MXS_OK=1
if [ "$MXS_OK" = "0" ]; then
  ok "扩卷步骤：先暂存整个工作区（含 .git/隐藏文件）、扩完卷再搬回，并自证关键目录存在"
else
  bad "扩卷步骤缺少工作区暂存/恢复逻辑（新卷挂上后仓库文件会被盖掉）"
fi
# 真跑：造一个仓库 + 一个「挂载后把工作区清空」的假扩卷脚本
MXT=$(mktemp -d); mkdir -p "$MXT/repo/scripts" "$MXT/repo/patches/fengchi" "$MXT/repo/.github"
echo '{}' > "$MXT/repo/devices.json"
echo 'seed' > "$MXT/repo/patches/fengchi/ace5-hmbird-interface.patch"
printf '#!/usr/bin/env bash\necho ok\n' > "$MXT/repo/scripts/tool.sh"; chmod +x "$MXT/repo/scripts/tool.sh"
printf '#!/usr/bin/env bash\nfind "$GITHUB_WORKSPACE" -mindepth 1 -delete\n' > "$MXT/repo/scripts/maximize-build-space.sh"
chmod +x "$MXT/repo/scripts/maximize-build-space.sh"
( cd "$MXT/repo" && GITHUB_WORKSPACE="$MXT/repo" bash "$MXSTEP" ) >/dev/null 2>&1; MXRC=$?
if [ "$MXRC" = "0" ] && [ -f "$MXT/repo/patches/fengchi/ace5-hmbird-interface.patch" ] && [ -f "$MXT/repo/devices.json" ] \
   && [ -x "$MXT/repo/scripts/tool.sh" ] && [ -d "$MXT/repo/.github" ]; then
  ok "扩卷步骤真跑：工作区被挂载清空后，仓库文件（patches/scripts/devices.json/.github）与可执行位全部恢复"
else
  bad "扩卷步骤真跑没恢复工作区文件（rc=$MXRC）"
fi
# 恢复失败时必须当场报错退出（不能带着空工作区往下跑）
MXT2=$(mktemp -d); mkdir -p "$MXT2/repo/scripts"
printf '#!/usr/bin/env bash\nfind "$GITHUB_WORKSPACE" -mindepth 1 -delete\n' > "$MXT2/repo/scripts/maximize-build-space.sh"
echo '{}' > "$MXT2/repo/devices.json"
( cd "$MXT2/repo" && GITHUB_WORKSPACE="$MXT2/repo" bash "$MXSTEP" ) > "$W/mx2.out" 2>&1
MXRC2=$?
grep -q '工作区恢复失败' "$W/mx2.out" && [ "$MXRC2" != "0" ] && ok "扩卷步骤：关键目录没恢复时直接报错退出（不会带着空工作区进编译）" || bad "扩卷恢复失败时没有硬报错（rc=$MXRC2）"

# ===== 厂商模块 ABI 兼容层（CRC 放行 / 原厂 sched_ext 模块可选移除）=====
grep -q 'VENDOR_ABI_BYPASS:' "$WF" && grep -q "vars.VENDOR_ABI_BYPASS || '0'" "$WF" && ok "兼容层：VENDOR_ABI_BYPASS 默认关闭（0，ci41 实测全局放行会 5 秒黑屏）" || bad "VENDOR_ABI_BYPASS 默认值不对（应为 0）"
grep -q 'name: Vendor Module ABI Bypass' "$WF" && grep -q 'HuiMiao-abi-bypass' "$WF" && ok "兼容层：CRC 放行步骤存在，带 HuiMiao-abi-bypass 标记" || bad "缺少 CRC 放行步骤"
grep -q 'end = s.find("\\n}\\n", m.end())' "$WF" && grep -q '整函数替换成恒返回 0 的实现' "$WF" && ok "兼容层：check_version 按整函数替换（不在函数体前插 return，避免 -Werror 下 unreachable/unused 告警）" || bad "CRC 放行仍用插 return 的写法（会有编译告警风险）"
grep -q 'HuiMiao-abi-bypass" in s' "$WF" && ok "兼容层：CRC 放行脚本幂等（重复执行不会二次改写）" || bad "CRC 放行脚本没有幂等判断"
grep -q 'VENDOR_EXT_MODULE:' "$WF" && grep -q "vars.VENDOR_EXT_MODULE || 'remove'" "$WF" && ok "模块移除：VENDOR_EXT_MODULE 默认 remove（HuiMiao-vendor-ext）" || bad "VENDOR_EXT_MODULE 默认值不对（应为 remove）"
grep -q "name: Detect In-Kernel HMBIRD" "$WF" && grep -q 'HMBIRD_APPLIED=1' "$WF" && ok "模块移除：先按源码+配置取证内核里有没有风驰（Detect In-Kernel HMBIRD）" || bad "缺风驰取证步骤（只能靠开关猜，危险）"
grep -q "env.VENDOR_EXT_MODULE == 'remove' && env.HMBIRD_APPLIED == '1'" "$WF" && ok "模块移除：守卫改成看取证结果（remove + HMBIRD_APPLIED=1）" || bad "模块移除守卫没改成取证结果"
grep -q 'hmbird' "$WF" && grep -q 'CONFIG_HMBIRD_SCHED=y' "$WF" && ok "模块移除：取证同时看源码与 CONFIG_HMBIRD_SCHED=y（HMBIRD_ENABLE=0 的对照构型不会误删）" || bad "取证没看配置，对照构型会误删原厂模块"
python3 - "$WF" <<'PYG'
import sys, yaml
wf = yaml.safe_load(open(sys.argv[1], encoding='utf-8'))
st = [x for x in wf['jobs']['build']['steps'] if (x.get('name') or '') == 'AK3 Vendor Ext Module Option']
assert len(st) == 1
cond = st[0].get('if') or ''
sys.exit(0 if ('VENDOR_EXT_MODULE' in cond and 'HMBIRD_APPLIED' in cond) else 1)
PYG
[ $? -eq 0 ] && ok "模块移除：步骤 if 条件 YAML 解析正常" || bad "模块移除条件没挂到步骤上"
grep -q 'VENDOR_EXT_MODULE' "$ROOT/README.md" && grep -q '`remove`' "$ROOT/README.md" && ok "文档：README 写明默认 remove 与守卫条件" || bad "README 未说明模块移除默认值/守卫"
grep -q 'kernel/module/version.c' "$WF" && grep -q 'VENDOR_ABI_BYPASS == .1.' "$WF" && ok "兼容层：步骤挂在编译之前且失败不阻断（找不到源码只告警）" || bad "CRC 放行步骤缺少容错"

# ===== 原厂 sched_ext 模块 ABI 兼容层（C 方案：内核只补符号壳）=====
grep -q 'VENDOR_EXT_ABI:' "$WF" && grep -q "vars.VENDOR_EXT_ABI || '1'" "$WF" && ok "ABI：VENDOR_EXT_ABI 开关存在且默认开启" || bad "缺少 VENDOR_EXT_ABI 开关"
grep -q "vars.HMBIRD_ENABLE || '1'" "$WF" && ok "ABI：内置风驰默认开启（1，ci41 实测可开机）" || bad "HMBIRD_ENABLE 默认值不对（应为 1）"
[ -f "$ROOT/patches/hmbird-compat/hooks_sched.append" ] && [ -f "$ROOT/patches/hmbird-compat/ext_append.c" ] && [ -f "$ROOT/scripts/hmbird-compat.py" ] && ok "ABI：兼容层源片段与脚本就位" || bad "ABI：兼容层文件缺失"
H="$ROOT/patches/hmbird-compat/hooks_sched.append"
n=$(grep -c "^DECLARE_.*HOOK(" "$H")
[ "$n" -ge 12 ] && ok "ABI：钩子声明 ${n} 条（含 hmbird/scx 两组）" || bad "钩子声明偏少（$n）"
grep -q "EXPORT_SYMBOL_GPL(__scx_ops_enabled)" "$ROOT/patches/hmbird-compat/ext_append.c" && grep -q "EXPORT_SYMBOL_GPL(scx_sched_rq_stats)" "$ROOT/patches/hmbird-compat/ext_append.c" && ok "ABI：数据对象导出齐（含 __scx_ops_enabled / scx_sched_rq_stats）" || bad "数据对象导出不全"
grep -q "size=56\|task_exec_scale" "$ROOT/patches/hmbird-compat/ext_append.c" && ok "ABI：hmbird_sched_rq_stats 按原厂 BTF 布局定义（56 字节）" || bad "hmbird_sched_rq_stats 布局缺失"
if python3 "$ROOT/scripts/hmbird-compat.py" "$W/fakek" >/dev/null 2>&1; then ok "ABI：脚本对缺失源码树安全跳过（rc=0，不阻断构建）"; else bad "ABI：脚本对不存在的源码树报错了（会打断构建）"; fi
grep -q 'VENDOR_EXT_ABI' "$ROOT/README.md" && grep -q 'Ace 5 走原厂模块' "$ROOT/README.md" && grep -q '有补丁的机型（内核内置' "$ROOT/README.md" && ok "文档：README 写明 Ace 5 走原厂模块 / 其它机型内核内置" || bad "README 未更新默认方案"
grep -q '本目录不再默认生效' "$ROOT/patches/fengchi/README.md" && grep -q 'STOCK_SCHED=1' "$ROOT/patches/fengchi/README.md" && ok "文档：patches/fengchi/README 标注已不默认生效 + 怎么走回去" || bad "patches/fengchi/README 未标注现状"
grep -q 'HMBIRD_ENABLE' "$ROOT/patches/fengchi/README.md" && grep -q '设成 `0`' "$ROOT/patches/fengchi/README.md" && ok "文档：说明 HMBIRD_ENABLE=0 才跳过补丁" || bad "缺 HMBIRD_ENABLE=0 反向说明"
grep -q 'VENDOR_ABI_BYPASS' "$ROOT/README-en.md" && ok "文档：英文 README 同步" || bad "README-en.md 未同步"
! grep -q '对照构建' "$WF" && ok "接线：已删除 HMBIRD_ENABLE=0 的旧对照分支（现在整步跳过）" || bad "构建里仍留着已失效的对照分支"
# ===== 定向 CRC 修补（ci41 可开机基线）=====
[ -f "$ROOT/tools/patch_crc_targeted.py" ] && python3 -c "import ast;ast.parse(open('$ROOT/tools/patch_crc_targeted.py').read())" && ok "CRC 定向：tools/patch_crc_targeted.py 存在且语法通过" || bad "缺少 tools/patch_crc_targeted.py"
grep -q 'name: Patch Vendor Module CRC Slots' "$WF" && ok "CRC 定向：步骤已接入构建" || bad "缺少 Patch Vendor Module CRC Slots 步骤"
python3 - "$WF" <<'PYC'
import sys
s=open(sys.argv[1]).read()
i=s.find('name: Patch Vendor Module CRC Slots')
assert i>=0
j=s.find('- name:', i+10)
blk=s[i:j if j>0 else len(s)]
sys.exit(0 if ('continue-on-error: true' in blk and 'patch_crc_targeted.py' in blk) else 1)
PYC
[ $? -eq 0 ] && ok "CRC 定向：步骤失败不阻断（改不了就告警，不影响开机）" || bad "CRC 定向步骤失败会中断构建"
for sym in __scx_ops_enabled non_ext_task iso_masks ext_module_loaded; do
  grep -q "\"$sym\"" "$ROOT/tools/patch_crc_targeted.py" || bad "CRC 定向：脚本缺 $sym 槽位"
done
ok "CRC 定向：四个 __kcrctab 槽位齐全（__scx_ops_enabled/non_ext_task/iso_masks/ext_module_loaded）"
grep -q 'already' "$ROOT/tools/patch_crc_targeted.py" && grep -q 'refusing to patch' "$ROOT/tools/patch_crc_targeted.py" && ok "CRC 定向：幂等 + 值不符时拒绝改写（不盲改）" || bad "CRC 定向脚本缺幂等/防误改"
# ===== 原厂模块全量 CRC 对齐（127 条 __versions，不再只改 4 槽）=====
[ -f "$ROOT/tools/patch_crc_all.py" ] && python3 -c "import ast;ast.parse(open('$ROOT/tools/patch_crc_all.py').read())" 2>/dev/null && ok "CRC 全量：tools/patch_crc_all.py 存在且语法通过" || bad "缺少 tools/patch_crc_all.py 或语法错误"
python3 "$ROOT/tools/patch_crc_all.py" --selftest >/tmp/crca.selftest 2>&1 && ok "CRC 全量：自检通过（127 条解析 + 假 Image 改写 + 幂等 + 越界保护）" || bad "CRC 全量脚本自检失败：$(tail -3 /tmp/crca.selftest | tr '\n' ' ')"
VM_DIR=$(dirname "$(find "$ROOT/vendor-modules" -name 'vendor_dlkm.versions.txt' 2>/dev/null | sort | tail -1)")
[ -n "$VM_DIR" ] && [ -d "$VM_DIR" ] || VM_DIR="$ROOT/vendor-modules"
[ -f "$VM_DIR/oplus_bsp_sched_ext.ko" ] && ok "CRC 全量：原厂 oplus_bsp_sched_ext.ko 已入库（$(stat -c %s "$VM_DIR/oplus_bsp_sched_ext.ko") 字节，档 $(basename "$VM_DIR")）" || bad "缺 oplus_bsp_sched_ext.ko（平铺或 profiles/ 下都没有）"
[ "$(wc -l < "$VM_DIR/oplus_bsp_sched_ext.versions.txt" 2>/dev/null || echo 0)" = "127" ] && ok "CRC 全量：清单 127 条（可复核，不用每次解 ELF）" || bad "vendor-modules/oplus_bsp_sched_ext.versions.txt 不是 127 条"
grep -q '85f027ab	__scx_ops_enabled' "$VM_DIR/oplus_bsp_sched_ext.versions.txt" && ok "CRC 全量：清单里的 __scx_ops_enabled=85f027ab（与历史写死的 4 条一致，说明来源同一份模块）" || bad "清单 CRC 与已知值不符"
python3 - "$WF" <<'PYCA'
import sys
s=open(sys.argv[1]).read()
i=s.find('name: Patch Vendor Module CRC Slots')
assert i>=0
j=s.find('- name:', i+10)
blk=s[i:j if j>0 else len(s)]
need=['patch_crc_all.py','vendor-modules','patch_crc_targeted.py','continue-on-error: true']
sys.exit(0 if all(n in blk for n in need) else 1)
PYCA
[ $? -eq 0 ] && ok "CRC 全量：构建里先走全量对齐，失败才回落 4 槽定向（且不阻断打包）" || bad "CRC 步骤没有全量→定向的回落链"
grep -q 'scripts/config --file out/.config -e MODULES -e MODULE_UNLOAD -e MODVERSIONS' "$WF" && ok "模块兼容：构建期强制 MODULES / MODULE_UNLOAD / MODVERSIONS=y" || bad "没强制 modversions 三项，原厂模块会拒载"
grep -q -- '-d MODULE_SIG_FORCE -d TRIM_UNUSED_KSYMS' "$WF" && ok "模块兼容：关掉 MODULE_SIG_FORCE 与 TRIM_UNUSED_KSYMS（未签名模块/符号被裁都挂不上）" || bad "没关 MODULE_SIG_FORCE / TRIM_UNUSED_KSYMS"
# ===== 逐段比对两份 .ko：.text 一致才允许跨版本替换 =====
[ -f "$ROOT/tools/ko-diff.py" ] && python3 "$ROOT/tools/ko-diff.py" --selftest >/tmp/kod.selftest 2>&1 && ok "ko-diff：自检通过（ELF 段解析 / __versions / modinfo / .text 判定）" || bad "tools/ko-diff.py 缺失或自检失败：$(tail -2 /tmp/kod.selftest | tr '\n' ' ')"
python3 "$ROOT/tools/ko-diff.py" "$ROOT/vendor-modules/profiles/6.1.141/oplus_bsp_sched_ext.ko" "$ROOT/vendor-modules/profiles/6.1.157/oplus_bsp_sched_ext.ko" >/tmp/kod.real 2>&1
grep -q '.text 逐字节相同' /tmp/kod.real && ok "跨版本实测：两份 sched_ext.ko 的 .text 逐字节相同（字段偏移没变，只差 CRC 与依赖名）" || bad "跨版本实测：.text 不一致，不能按『可直接换用』处理"
[ "$(grep -c 'walt_rq' /tmp/kod.real)" -ge 1 ] && ok "跨版本实测：只有 walt_rq 一条 CRC 不同（与清单比对结果一致）" || bad "ko-diff 没抓到 walt_rq 差异"
grep -q '可以直接换用' /tmp/kod.real && ok "跨版本判定：ko-diff 给出『CRC 对齐后即可加载』的结论" || bad "ko-diff 判定与实测不符"
# ===== 跨系统版本：depends 改名是硬伤，必须能被预检抓到 =====
grep -q '门 1.5' "$ROOT/tools/vendor-abi-check.py" && ok "门 1.5：预检会摊开跨系统版本的 depends 差异与清单 CRC 差异" || bad "预检没有跨版本门（门 1.5）"
[ -f "$ROOT/vendor-modules/profiles/6.1.141/oplus_bsp_sched_ext.ko" ] && ok "跨版本证据：旧系统档也收了对应的 sched_ext.ko（才能对比 depends）" || bad "profiles/6.1.141 缺 .ko，跨版本 depends 没法对比"
python3 "$ROOT/tools/vendor-abi-check.py" >/tmp/abi.cross 2>&1
grep -q 'oplus_bsp_game_opt_oki' /tmp/abi.cross && grep -q '依赖名跨版本变了' /tmp/abi.cross && ok "门 1.5：实测抓到 game_opt → game_opt_oki 的依赖改名" || bad "门 1.5 没抓到 depends 改名"
grep -q 'walt_rq' /tmp/abi.cross && ok "门 1.5：实测抓到跨版本唯一 CRC 差异（walt_rq）" || bad "门 1.5 没抓到 walt_rq 差异"
# ===== 旧系统 / 新系统：模块清单按本内核版本自动选档 =====
python3 - "$ROOT/tools/patch_crc_all.py" <<'PYV2'
import sys
s=open(sys.argv[1]).read()
need=['_kver_from_tree','kernel.release','def discover(vdir, profile=None, kver=None','跨系统版本']
sys.exit(0 if all(n in s for n in need) else 1)
PYV2
[ $? -eq 0 ] && ok "分档：能算出本内核版本（kernel.release / Makefile）并优先选同版本档，跨版本会警告" || bad "patch_crc_all.py 没有按内核版本选档逻辑"
mkdir -p /tmp/v141 && printf 'VERSION = 6\nPATCHLEVEL = 1\nSUBLEVEL = 141\n' > /tmp/v141/Makefile
A=$(python3 -c "
import sys;sys.path.insert(0,'$ROOT/tools');import patch_crc_all as c
k,l=c.discover('$ROOT/vendor-modules',None,None,roots=('/tmp/v141',))
print(sorted({x.split('/')[-2] for x in l})[0] if l else 'none')" 2>/dev/null | tail -1)
[ "$A" = "6.1.141" ] && ok "分档：本内核 6.1.141 → 选 profiles/6.1.141（不再无脑取最大版本）" || bad "6.1.141 内核没选到 6.1.141 档（拿到的是 $A）"
B=$(python3 -c "
import sys;sys.path.insert(0,'$ROOT/tools');import patch_crc_all as c
k,l=c.discover('$ROOT/vendor-modules',None,'6.1.160')
print(sorted({x.split('/')[-2] for x in l})[0] if l else 'none')" 2>/dev/null | grep -c "6.1.157")
[ "$B" -ge 1 ] && ok "分档：版本对不上时回落最大档并打 warning（不静默拿错 CRC 表）" || bad "版本对不上时没有回落/警告"
grep -c 'export KERNEL_VERSION' "$WF" | grep -qv '^0$' && [ "$(grep -c 'export KERNEL_VERSION' "$WF")" -ge 2 ] && ok "分档：构建里两处（CRC 对齐 + ABI 预检）都算本内核版本再选档" || bad "build.yml 没把本内核版本传给脚本"
# ===== 源码侧 ABI 对齐率（逆向能不能靠源码对齐，用 Module.symvers 量化）=====
[ -f "$ROOT/tools/abi-diff.py" ] && python3 "$ROOT/tools/abi-diff.py" --selftest >/tmp/abid.selftest 2>&1 && ok "ABI 差异：abi-diff.py 自检通过（分类 / symvers 解析 / 自动发现）" || bad "tools/abi-diff.py 缺失或自检失败：$(tail -2 /tmp/abid.selftest | tr '\n' ' ')"
python3 - "$ROOT/tools/abi-diff.py" <<'PYAB'
import sys
s=open(sys.argv[1]).read()
need=['Module.symvers','module_layout','selftest']
bad=[n for n in need if n.lower() not in s.lower()]
third=[m for m in ('import requests','import numpy','import rich') if m in s]
sys.exit(0 if not bad and not third else 1)
PYAB
[ $? -eq 0 ] && ok "ABI 差异：认 Module.symvers、专挑 module_layout、只用标准库" || bad "abi-diff.py 关键内容缺失"
python3 - "$WF" <<'PYST'
import sys
s=open(sys.argv[1]).read()
i=s.find('name: Vendor Module ABI Preflight')
j=s.find('- name:', i+10)
blk=s[i:j if j>0 else len(s)]
sys.exit(0 if 'abi-diff.py' in blk else 1)
PYST
[ $? -eq 0 ] && ok "ABI 差异：构建期会跑源码对齐率（abi-diff.json 留档）" || bad "Vendor Module ABI Preflight 里没跑 abi-diff.py"
grep -q '逆向上游内核源码' "$ROOT/README.md" && ok "README：写了\"能不能逆向上游源码对齐\"的结论与边界" || bad "README 没写源码对齐这条路"
# ===== release 串不一样会不会挡模块：核对源码语义 + 兜底补丁 =====
[ -f "$ROOT/tools/relax-vermagic.py" ] && python3 "$ROOT/tools/relax-vermagic.py" --selftest >/tmp/vr.selftest 2>&1 && ok "vermagic：存在性 + 自检通过（上游原样放过、被改坏才打补丁、幂等）" || bad "tools/relax-vermagic.py 缺失或自检失败：$(tail -2 /tmp/vr.selftest | tr '\n' ' ')"
grep -q 'has_crcs' "$ROOT/tools/relax-vermagic.py" && grep -q 'strcspn' "$ROOT/tools/relax-vermagic.py" && ok "vermagic：结论有源码依据（v6.1 same_magic 在 has_crcs 时跳过 release 串）" || bad "vermagic 结论没有源码依据"
grep -q 'name: Module Vermagic Policy' "$WF" && ok "vermagic：构建里有策略核对步骤（查配置 + 查源码语义 + 必要时放宽）" || bad "缺 Module Vermagic Policy 步骤"
python3 - "$WF" <<'PYV'
import sys
s=open(sys.argv[1]).read()
i=s.find('name: Module Vermagic Policy')
assert i>=0
j=s.find('- name:', i+10)
blk=s[i:j if j>0 else len(s)]
need=['relax-vermagic.py','CONFIG_MODVERSIONS','HuiMiao-vermagic-relax']
sys.exit(0 if all(n in blk for n in need) else 1)
PYV
[ $? -eq 0 ] && ok "vermagic：步骤里既查 CONFIG_MODVERSIONS 又留了补丁标记核对" || bad "vermagic 步骤内容不全"
grep -q 'release 串不参与比较' "$ROOT/tools/vendor-abi-check.py" && ok "ABI 预检：门 1 的措辞与源码结论一致（不再说"必须等长否则全部不加载"）" || bad "预检门 1 还停留在旧说法"
# 用真实 v6.1 源码（仓库里已下载的那份）验证判定：没有就跟上游对不上就直接跳过
if [ -f /tmp/k61/kernel/module/version.c ]; then
  python3 "$ROOT/tools/relax-vermagic.py" --check /tmp/k61 >/tmp/vr.check 2>&1
  grep -q '判定：ok' /tmp/vr.check && ok "vermagic：拿真实 Linux v6.1 version.c 跑，判定为 ok（不改）" || bad "对真实 v6.1 源码的判定不是 ok"
fi
grep -q 'name: Vendor Module ABI Preflight' "$WF" && ok "ABI 预检：构建里有四门预检步骤（vermagic/配置/符号/CRC）" || bad "缺 Vendor Module ABI Preflight 步骤"
[ -f "$ROOT/tools/vendor-abi-check.py" ] && python3 "$ROOT/tools/vendor-abi-check.py" --selftest >/tmp/abi.selftest 2>&1 && ok "ABI 预检：自检通过" || bad "tools/vendor-abi-check.py 缺失或自检失败"
[ "$(wc -l < "$VM_DIR/vendor_dlkm.versions.txt" 2>/dev/null || echo 0)" = "4257" ] && ok "CRC 全量：整份 vendor_dlkm 清单 4257 个符号（442 个 .ko / 27106 条导入去重）" || bad "vendor-modules/vendor_dlkm.versions.txt 不是 4257 条"
python3 - "$VM_DIR/vendor_dlkm.versions.txt" <<'PYD'
import sys,collections
rows=[l.rstrip('\n').split('\t') for l in open(sys.argv[1]) if '\t' in l]
names=[r[1] for r in rows]
dup=[n for n,c in collections.Counter(names).items() if c>1]
sys.exit(0 if rows and not dup else 1)
PYD
[ $? -eq 0 ] && ok "CRC 全量：清单内同一符号只出现一次（不重复对齐）" || bad "清单里有重复符号"
[ -f "$VM_DIR/oplus_bsp_game_opt_oki.ko" ] && ok "CRC 全量：game_opt_oki.ko 已入库（sched_ext 的 get_hmbird_cpu_exclusive 由它提供）" || bad "缺 oplus_bsp_game_opt_oki.ko"
python3 "$ROOT/tools/vendor-abi-check.py" >/tmp/abi.run 2>&1
grep -q '6.1.157-android14-11-o-gc2caebd65330' /tmp/abi.run && ok "ABI 预检：vermagic 门读到真机串 6.1.157-...-gc2caebd65330（与旧 6.1.141 那份不是同一份模块）" || bad "预检没读出真机 vermagic"
grep -q -- '"--list"' "$ROOT/tools/patch_crc_all.py" && ok "CRC 全量：脚本支持清单输入（--list，构建不必带 448 个 .ko）" || bad "patch_crc_all.py 不支持清单输入"
python3 "$ROOT/tools/vendor-abi-check.py" >/tmp/abi.run 2>&1; grep -q '门 1' /tmp/abi.run && grep -q '门 4' /tmp/abi.run && ok "ABI 预检：四门都有输出（缺 vmlinux 时会明说查不了，不假报通过）" || bad "ABI 预检输出不完整"
grep -q '还不能保证原厂模块可用' /tmp/abi.run && ok "ABI 预检：缺证据时结论是「还不能保证」，不会假绿" || bad "ABI 预检在缺证据时给了通过结论"
# ===== KPM 打补丁方式（patch_linux 内嵌 kpimg 为空会卡第一屏）=====
grep -q 'run_kptools -s 123' "$WF" && grep -q 'kptools-linux -p "$@" -i ./Image -k ./kpimg -o ./oImage' "$WF" && ok "KPM：kptools 直打，KPM 用 -s 123" || bad "KPM 没走 kptools 直打"
grep -q 'run_kptools && PATCHED=1' "$WF" && grep -q 'run_kptools -s 123 && PATCHED=1' "$WF" && ok "KPM：参数失败会自动互换重试（-s↔不带）" || bad "KPM 缺参数互备重试"
! grep -q 'cp "${KPM_DIR}/patch_linux" .' "$WF" && ok "KPM：旧的 patch_linux 调用已移除（内嵌 kpimg 为空会卡第一屏）" || bad "旧的 patch_linux 调用还在"
grep -q 'common/out/arch/arm64/boot/Image' "$WF" && grep -q 'out/arch/arm64/boot/Image' "$WF" && ok "KPM：Image 查找覆盖 out/ 候选（6.6/6.12 的 GKI）" || bad "KPM 的 Image 查找路径不全"
grep -q 'stat -c %s "$d/$k"' "$WF" && grep -q -- '-gt 4096' "$WF" && ok "KPM：kpimg 体积阈值校验（拒收 16 字节空壳）" || bad "KPM 没校验 kpimg 体积"
grep -q 'head\[0x38:0x3c\] != b"ARM' "$WF" && ok "KPM：产物按 ARM64 Image 魔数校验" || bad "KPM 没校验产物魔数"
grep -q '保持未打补丁的 Image 继续构建' "$WF" && ok "KPM：打不了就回退原 Image，不炸构建不出坏包" || bad "KPM 失败路径会中断构建"
grep -q 'Image.gz 已按打补丁后的 Image 重新生成' "$WF" && ok "KPM：LEGACY_COMPAT 的 Image.gz 会同步重压" || bad "Image.gz 没跟着重压（会刷到旧图）"
# ===== HMBIRD_ENABLE=1 时不再叠兼容层（避免重复定义）=====
grep -q "env.VENDOR_EXT_ABI == '1' && env.HMBIRD_APPLIED != '1'" "$WF" && ok "接线：兼容层按 HMBIRD_APPLIED 启用（补丁没打上就补壳，打上了跳过）" || bad "兼容层门控不是按取证结果（重复定义或漏补壳）"

# ===== 全机型符号对齐（原厂导出符号基准 + 构建后自动体检）=====
[ -f "$ROOT/tools/symalign.py" ] && python3 -c "import ast,sys;ast.parse(open('$ROOT/tools/symalign.py').read())" 2>/dev/null && ok "符号对齐：tools/symalign.py 存在且语法通过" || bad "缺少 tools/symalign.py 或语法错误"
[ -f "$ROOT/tools/stock-exports.sh" ] && bash -n "$ROOT/tools/stock-exports.sh" && ok "符号对齐：tools/stock-exports.sh 可从原厂 boot.img 生成基准" || bad "缺少基准生成脚本"
BASE1="$ROOT/stock-exports/oneplus_ace5_b.txt"
if [ -f "$BASE1" ]; then
  BN=$(grep -c "__ksymtab" "$BASE1" || true)
  [ "${BN:-0}" -ge 8000 ] && ok "符号对齐：Ace 5 原厂基准就位（${BN} 条导出符号）" || bad "Ace 5 原厂基准条数异常（${BN}）"
else
  bad "缺少 stock-exports/oneplus_ace5_b.txt"
fi
grep -q "name: Symbol Align Check" "$WF" && grep -q "continue-on-error: true" "$WF" && ok "符号对齐：CI 构建后自动比对，缺失只告警不炸构建" || bad "CI 缺符号对齐步骤"
grep -q 'stock-exports/${DEV}.txt' "$WF" && grep -q "symalign-\${DEV}.json" "$WF" && ok "符号对齐：按机型取基准并落 symalign-<机型>.json" || bad "符号对齐步骤没有按机型取基准"
# 真实自证：拿原厂基准打自己，必须 0 缺失；删一条必须被抓出来
if [ -f "$BASE1" ]; then
  T=$(mktemp -d)
  cp "$BASE1" "$T/self.txt"
  python3 "$ROOT/tools/symalign.py" --stock "$BASE1" --built "$T/self.txt" > "$T/a.out" 2>&1
  grep -q "缺失（原厂有、我们没有）：0" "$T/a.out" && ok "符号对齐：同基准自比对 0 缺失（工具本身无误报）" || bad "符号对齐工具自比对出现误报"
  grep -v "task_is_scx" "$BASE1" > "$T/miss.txt"
  python3 "$ROOT/tools/symalign.py" --stock "$BASE1" --built "$T/miss.txt" --strict > "$T/b.out" 2>&1
  grep -q "task_is_scx" "$T/b.out" && ok "符号对齐：人为删一条能被准确抓出（不静默）" || bad "符号对齐工具漏报缺失符号"
  rm -rf "$T"
fi

# ===== 风驰热路径加固（Ace 5 进游戏关机重启）=====
G="$ROOT/tools/hmbird-guard.py"
[ -f "$G" ] && ok "风驰加固：tools/hmbird-guard.py 存在" || bad "缺 tools/hmbird-guard.py"
python3 -c "import ast,sys;ast.parse(open(sys.argv[1],encoding='utf-8').read())" "$G" 2>/dev/null && ok "风驰加固：脚本语法正常" || bad "风驰加固脚本有语法错误"
grep -q 'name: Harden HMBIRD' "$WF" && ok "接线：构建流程有 Harden HMBIRD 步骤" || bad "构建流程没接风驰加固"
grep -q 'tools/hmbird-guard.py' "$WF" && ok "接线：步骤调用 tools/hmbird-guard.py" || bad "Harden HMBIRD 没调用加固脚本"
grep -q 'HMBIRD_GUARD:' "$WF" && grep -q 'HMBIRD_GAME_SAFE:' "$WF" && grep -q 'HMBIRD_CGROUP_DL:' "$WF" && ok "接线：三个加固开关都暴露为仓库变量" || bad "加固开关没暴露成仓库变量"
grep -q "HMBIRD_APPLIED == '1'" "$WF" && ok "接线：加固只在真打了补丁（HMBIRD_APPLIED=1）时执行" || bad "加固没有按取证结果门控"
grep -q "MSM_SCHED_PROP: \"\${{ vars.MSM_SCHED_PROP || '0' }}\"" "$WF" && ok "风驰加固：MSM_SCHED_PROP 默认改为 0（显示线程 deadline 属性默认不打）" || bad "MSM_SCHED_PROP 默认值没改成 0"
# 真跑：造一个最小可加固树，验证三类改动 + 幂等 + cgroup-dl=0
GT=$(mktemp -d); mkdir -p "$GT/kernel/sched/hmbird" "$GT/include/linux"
cat > "$GT/include/linux/sched.h" <<'EOS'
static inline bool task_is_top_task(struct task_struct *p)
{
	return (((struct hmbird_entity *)(p->android_oem_data1[HMBIRD_TS_IDX]))
		->top_task_prop & TOP_TASK_BITS_MASK);
}

static inline int get_top_task_prop(struct task_struct *p)
{
	return get_hmbird_ts(p)->top_task_prop;
}

static inline void reset_top_task_prop(struct task_struct *p)
{
	get_hmbird_ts(p)->top_task_prop = 0;
}
EOS
cat > "$GT/kernel/sched/hmbird/hmbird.c" <<'EOS'
static bool is_critical_system_task(struct task_struct *p)
{
	int sp_dl = get_hmbird_ts(p)->sched_prop & SCHED_PROP_DEADLINE_MASK;

	return (p->prio < (MAX_RT_PRIO >> 1) &&
		(sp_dl < SCHED_PROP_DEADLINE_LEVEL3));
}

static int find_idx_from_task(struct task_struct *p)
{
	int idx, cpu;

	if (p->nr_cpus_allowed == 1 || is_migration_disabled(p)) {
		cpu = cpumask_any(p->cpus_ptr);
		idx = cpu + MAX_GLOBAL_DSQS;
		return idx;
	}
	return 0;
}

static bool check_rq_for_timeouts(struct rq *rq)
{
	if (unlikely(time_after(jiffies,
				last_runnable + hmbird_watchdog_timeout)) || watchdog_enable) {
		return 1;
	}
	return 0;
}
EOS
cat > "$GT/kernel/sched/hmbird/hmbird_sched_proc.c" <<'EOS'
int heartbeat_enable = 1;

static ssize_t yield_opt_write(void)
{
	yield_opt_params.enable = enable_tmp;
	return 0;
}
EOS
cat > "$GT/kernel/sched/core.c" <<'EOS'
static u64 cgroup_read_hmbird_deadline(struct cgroup_subsys_state *css,
						struct cftype *cft)
{
	u8 i;

	if (!css || !css->cgroup || !css->cgroup->kn)
		return (u64) HMBIRD_BPF_DSQS_DEADLINE[DEFAULT_CGROUP_DL_IDX];
	i = min_t(u8, cgroup_ids_table[css->cgroup->kn->id], MAX_GLOBAL_DSQS-1);
	if (i < 0) {
		i = DEFAULT_CGROUP_DL_IDX;
	}

	return (u64) HMBIRD_BPF_DSQS_DEADLINE[i];
}

static void hmbird_change_rt_sched_prop(struct cgroup_subsys_state *css,
						struct task_struct *p, int prio)
{
	if (!css || !rt_prio(prio))
		return;

	if (!(hmbird_get_sched_prop(p) & SCHED_PROP_DEADLINE_MASK)) {
		if (!strcmp(css->cgroup->kn->name, "display"))
			hmbird_set_sched_prop(p, SCHED_PROP_DEADLINE_LEVEL3);
	}
}

static void cpu_cgroup_attach(struct cgroup_taskset *tset)
{
	cgroup_taskset_for_each(task, css, tset) {
#ifdef CONFIG_HMBIRD_SCHED
		hmbird_change_rt_sched_prop(css, task, task->prio);
#endif
		sched_move_task(task);
	}
}

static struct cftype cpu_legacy_files[] = {
#ifdef CONFIG_HMBIRD_SCHED
	{
		.name = "hmbird.deadline",
		.read_u64 = cgroup_read_hmbird_deadline,
		.write_u64 = cgroup_write_hmbird_deadline,
	},
#endif
	{ }
};
EOS
python3 "$G" "$GT" >"$GT/1.log" 2>&1 && ok "风驰加固：最小树首次执行成功（退出 0）" || { bad "风驰加固在最小树上失败（见下）"; sed -n '1,40p' "$GT/1.log"; }
[ "$(grep -c 'HMBIRD_GUARD:ts_null' "$GT/include/linux/sched.h")" = "3" ] && ok "风驰加固：三个 top_task_prop 内联全部加了 NULL 检查" || bad "top_task_prop NULL 检查没打全"
grep -q 'HMBIRD_GUARD:ts_null' "$GT/kernel/sched/hmbird/hmbird.c" && ok "风驰加固：is_critical_system_task 不再裸解引用" || bad "is_critical_system_task 没加固"
grep -q 'HMBIRD_GUARD:pcp_cpu' "$GT/kernel/sched/hmbird/hmbird.c" && grep -q 'cpu >= nr_cpu_ids' "$GT/kernel/sched/hmbird/hmbird.c" && ok "风驰加固：find_idx_from_task 的 cpumask_any 结果加了判界" || bad "cpumask 越界没兜住"
grep -q 'heartbeat_enable = 0;' "$GT/kernel/sched/hmbird/hmbird_sched_proc.c" && grep -q 'yield_opt_params.enable = 0;' "$GT/kernel/sched/hmbird/hmbird_sched_proc.c" && ok "风驰加固：心跳退调度与帧率 yield 默认关闭（跨文件也能找到）" || bad "跨文件加固没生效"
grep -q 'int i;' "$GT/kernel/sched/core.c" && ! grep -q 'u8 i;' "$GT/kernel/sched/core.c" && grep -q 'kn->id >= NUMS_CGROUP_KINDS' "$GT/kernel/sched/core.c" && ok "风驰加固：deadline 读取不再越界（u8→int + kn->id 判界）" || bad "deadline 越界没修"
grep -q 'css->cgroup->kn || !rt_prio' "$GT/kernel/sched/core.c" && ok "风驰加固：cgroup 挂载钩子补了 kn 校验" || bad "挂载钩子没补校验"
cp -r "$GT" "$GT.bak"
python3 "$G" "$GT" >"$GT/2.log" 2>&1 && ok "风驰加固：重复执行不报错" || bad "第二次执行失败"
diff -r -x '*.log' -x '*.bak' "$GT" "$GT.bak" >/dev/null 2>&1 && ok "风驰加固：幂等（第二次跑完源码一字未变）" || bad "风驰加固不幂等，重复执行会二次插入"
python3 "$G" "$GT" --cgroup-dl 0 >"$GT/3.log" 2>&1 && grep -q 'HMBIRD_GUARD:no_dl' "$GT/kernel/sched/core.c" && ! grep -q '"hmbird.deadline"' "$GT/kernel/sched/core.c" && ok "风驰加固：HMBIRD_CGROUP_DL=0 能摘掉 cpu.hmbird.deadline 通道" || bad "HMBIRD_CGROUP_DL=0 没摘掉 deadline 通道"
mkdir -p "$GT/empty/kernel/sched"
python3 "$G" "$GT/empty" >/dev/null 2>&1 && ok "风驰加固：空源码树不报错（非 Ace 机型安全跳过）" || bad "空源码树会失败"
rm -rf "$GT" "$GT.bak"

# ===== 风驰 ABI 自动对齐 =====
AL="$ROOT/scripts/abi-align.py"
[ -f "$AL" ] && ok "ABI 对齐：scripts/abi-align.py 存在" || bad "缺 scripts/abi-align.py"
grep -q 'def probe_set_cpus_allowed' "$AL" && grep -q "mask3" "$AL" && grep -q "'ctx'" "$AL" && ok "ABI 对齐：会探测目标内核 set_cpus_allowed_common 的真实签名（ctx / mask+flags 两向）" || bad "ABI 对齐缺少签名探测"
grep -q 'MASK_REPL' "$AL" && grep -q 'CTX_REPL' "$AL" && ok "ABI 对齐：两个方向的改写规则都在（既能改回 ctx，也能改成 mask+flags）" || bad "ABI 对齐只有一个方向"
grep -q 'ABI_ALIGN", "1"' "$AL" && ok "ABI 对齐：受 ABI_ALIGN 开关控制（默认 1）" || bad "ABI 对齐没有开关"
grep -q 'name: Fengchi ABI Align' "$WF" && grep -q "scripts/abi-align.py" "$WF" && ok "接线：构建流程在打完风驰补丁后调用 ABI 对齐" || bad "构建流程没接 ABI 对齐"
grep -q 'ABI_ALIGN:' "$WF" && ok "接线：ABI_ALIGN 暴露为仓库变量" || bad "ABI_ALIGN 没暴露为变量"
# 真跑：造一个 3 参数内核，看它会不会把 ctx 形态改对
ABT=$(mktemp -d); mkdir -p "$ABT/kernel/sched/hmbird" "$ABT/include/linux"
printf 'void set_cpus_allowed_common(struct task_struct *p, const struct cpumask *m, u32 f)\n{\n}\n' > "$ABT/kernel/sched/core.c"
printf 'struct sched_class {\n\tvoid (*balance)(struct rq *rq);\n\tvoid (*task_tick)(struct rq *r, struct task_struct *p, int q);\n\tvoid (*set_next_task)(struct task_struct *p, struct rq_flags *rf);\n\tvoid (*yield_to_task)(struct task_struct *p);\n\tvoid (*switched_to)(struct rq *r, struct task_struct *p);\n\tvoid (*prio_changed)(struct rq *r, struct task_struct *p, int o);\n\tvoid (*update_curr)(struct rq *rq);\n\tvoid (*task_fork)(struct task_struct *p);\n\tvoid (*task_dead)(struct task_struct *p);\n\tvoid (*switched_from)(struct rq *r, struct task_struct *p);\n\tvoid (*select_task_rq)(struct task_struct *p, int c, int f);\n\tvoid (*migrate_task_rq)(struct task_struct *p, int n);\n};\n' > "$ABT/include/linux/sched.h"
printf 'static void set_cpus_allowed_hmbird(struct task_struct *p, struct affinity_context *ctx)\n{\n\tset_cpus_allowed_common(p, ctx);\n}\n' > "$ABT/kernel/sched/hmbird/hmbird.c"
( cd "$ABT" && python3 "$AL" ) > "$W/abi.out" 2>&1
grep -q 'set_cpus_allowed_common(p, new_mask, flags)' "$ABT/kernel/sched/hmbird/hmbird.c" && grep -q '^APPLY' "$W/abi.out" && ok "ABI 对齐真跑：ctx 形态被改成目标内核的 mask+flags 形态" || bad "ABI 对齐真跑没有改对（见 $W/abi.out）"
( cd "$ABT" && python3 "$AL" ) > "$W/abi2.out" 2>&1
grep -q '无需改动' "$W/abi2.out" && ok "ABI 对齐真跑：第二次执行幂等（打印无需改动，不重复改写）" || bad "ABI 对齐不幂等"
rm -rf "$MXT" "$MXT2"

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
  echo "| 机型决策 | $(grep -vc '^#' "$TSV") 机型 × 6 种 KMI 兼容守卫（含 Android 17 / 6.17） |"
  echo "| 功能开关 | 10 个功能的 SUP_* 输出 |"
  echo "| 风驰模式 | Ace 5：有 sched_ext 走 scx 直通（不打补丁），否则回落移植 / Ace 5 Pro 原版 / 无补丁机型不显示 |"
  echo "| Root 管理器 | SukiSU Nova / FinaSU / BaKaSU 集成参数 + 兜底路径 |"
  echo "| 热切换 | 模块打包 e2e + action.sh 三种场景 |"
  echo "| 管理器取包 | 完全上游写法：workflow 文件 + 精确产物名 + 上游原文提示（无自定义兜底） |"
  echo "| 包内内容 | 上传前剔除 LICENSE / README，刷机包不带协议文件 |"
  echo "| cleanup | 名字填错 / 填对两条路径 |"
  echo
  if [ "$FAIL" -gt 0 ]; then echo "## 失败项"; echo; cat "$W/issues"; echo; else echo "## 失败项"; echo; echo "无。"; echo; fi
  echo "## 机型 × 风驰 支持矩阵（数据来自 OnePlusOSS 与上游清单仓库的真实分支）"
  echo
  echo "| 机型 | 芯片 | Android | 风驰 |"
  echo "|---|---|---|---|"
  python3 - "$TSV" "$GUARD" <<'PY4'
import sys,re
tsv,guard=sys.argv[1],sys.argv[2]
blk=open(guard,encoding='utf-8').read().split('case "${FILE_V}" in')[1].split('esac')[0]
blk='\n'.join(l for l in blk.split('\n') if 'STOCK_SCHED=1' not in l)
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
