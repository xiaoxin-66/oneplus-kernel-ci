#!/usr/bin/env python3
"""风驰（HMBIRD）上游补丁：对齐 OnePlus 源码里被追加/删改的上下文。

当前只处理一处：kernel/sched/core.c 的 sched_move_task()。
OnePlus 6.6.118 的源码里 `resched_curr(rq);` 和 `task_rq_unlock(rq, tsk, &rf);`
之间没有空行，而上游 fengchi 补丁把这一行当成了上下文，导致 hunk 找不到位置：
  - kernel/sched/core.c hunk #43 FAILED（sched_move_task 整段替换）
  - 接着另一节把 sched_change_group(tsk, group) 改成 sched_change_group(tsk) 也失败
  - 最直接的后果：编译时报 `call to undeclared function 'sched_ext_free'`（fork.c reject 未被修复）

用法：
  fix-fengchi-context.py pre        # 打补丁前运行：只在缺失时补一个空行
  fix-fengchi-context.py post [rej] # 打补丁后运行：把 fork.c 的两个已知 reject 修掉

在 kernel_platform/common（或对应源码根）下运行。
"""
import glob
import os
import sys


def fix_sched_context(verbose=True):
    path = 'kernel/sched/core.c'
    if not os.path.isfile(path):
        if verbose:
            print(f'跳过：{path} 不存在')
        return 0
    src = open(path, encoding='utf-8', errors='replace').read()
    if 'sched_move_task' not in src or 'SCHED_CHANGE_BLOCK(rq, tsk' not in src:
        if verbose:
            print('跳过：sched_move_task 不是 OnePlus/6.6 这套写法')
        return 0

    old = ('\tif (task_current(rq, tsk))\n'
           '\t\tresched_curr(rq);\n'
           '\ttask_rq_unlock(rq, tsk, &rf);\n'
           '}\n')
    new = ('\tif (task_current(rq, tsk))\n'
           '\t\tresched_curr(rq);\n'
           '\n'
           '\ttask_rq_unlock(rq, tsk, &rf);\n'
           '}\n')
    if old not in src:
        if verbose:
            print('sched_move_task 上下文已对齐（无需改动）')
        return 0
    src = src.replace(old, new, 1)
    open(path, 'w', encoding='utf-8').write(src)
    print('已补上 kernel/sched/core.c sched_move_task 缺的空行（对齐风驰补丁上下文）')
    return 0


def fix_fork_rejects():
    rejs = sorted(glob.glob('**/*.rej', recursive=True))
    if rejs != ['kernel/fork.c.rej']:
        print('reject 不止 kernel/fork.c.rej，不自动修复：', rejs)
        return 0

    path = 'kernel/fork.c'
    src = open(path, encoding='utf-8', errors='replace').read()

    old = '\tsched_ext_free(tsk);\n'
    new = '#ifdef CONFIG_HMBIRD_SCHED\n\thmbird_free(tsk);\n#endif\n'
    if old not in src:
        print('未找到 sched_ext_free(tsk);，无法修复 kernel/fork.c')
        return 1
    src = src.replace(old, new, 1)

    lines = src.split('\n')
    out = []
    renamed = False
    for i, line in enumerate(lines):
        if line == 'bad_fork_core_free:' and not renamed:
            out.append('bad_fork_cancel_cgroup:')
            renamed = True
            continue
        if line == 'bad_fork_cancel_cgroup:':
            j = i + 1
            while j < len(lines) and lines[j].strip() == '':
                j += 1
            # 旧标签：下一行是 cgroup_cancel_fork；新标签（重命名后的）下一行是 sched_core_free
            if j < len(lines) and 'cgroup_cancel_fork' in lines[j]:
                continue
        out.append(line)
    if not renamed:
        print('未找到 bad_fork_core_free: 标签，无法修复 kernel/fork.c')
        return 1

    open(path, 'w', encoding='utf-8').write('\n'.join(out))
    os.remove('kernel/fork.c.rej')
    print('已修复 kernel/fork.c 的两个 hunk（sched_ext_free→hmbird_free，bad_fork 标签）')
    return 0


def main():
    mode = sys.argv[1] if len(sys.argv) > 1 else 'post'
    if mode == 'pre':
        return fix_sched_context()
    return fix_fork_rejects()


if __name__ == '__main__':
    sys.exit(main())
