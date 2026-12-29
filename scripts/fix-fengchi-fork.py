#!/usr/bin/env python3
"""修复风驰（HMBIRD）上游补丁在 OnePlus 源码上的已知 reject。

上游 SCHED_PATCH 的 fengchi_<机型>.patch 是按没有 OnePlus 追加代码的源码生成的。
在 OnePlus 6.6 源码上会失败的 hunk 有两类：

  1) kernel/fork.c（所有走原版路径的 OnePlus 6.6 机型）：
     a. __put_task_struct 里 sched_ext_free(tsk) → hmbird_free(tsk)
        （OnePlus 在此后多了 trace_android_vh_put_task / put_dmabuf_info 等行）
     b. copy_process 尾部 bad_fork_core_free / bad_fork_cancel_cgroup 两个标签
        （OnePlus 在二者之间多了 bad_fork_cleanup_dmabuf 等清理标签）
  2) kernel/sched/core.c（ace5_ultra_b 这类 sched_move_task 已改用
     SCHED_CHANGE_BLOCK 宏的 6.1 源码）：
     补丁要把宏写法改回显式流程，但它给的上下文在 resched_curr(rq); 与
     task_rq_unlock() 之间还要求一个空行，而 OnePlus 源码里没有这个空行，
     于是 hunk #43 失败；补丁第二段里 sched_change_group(tsk, group) →
     sched_change_group(tsk) 也因为没有 group 变量而跟着失败。

补丁其它 hunk 都已成功应用；这里只补这几处，保留 OnePlus 自己的 trace/dmabuf 代码。
脚本在当前目录（kernel_platform/common）运行，只处理上述 reject 组合；
其它 reject 或上下文对不上时直接报错退出，让 check_rejects 继续报错。
"""
import glob
import os
import re
import sys


def fix_fork() -> int:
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


NEW_SCHED_MOVE_BLOCK = (
    '\trunning = task_current(rq, tsk);\n'
    '\tqueued = task_on_rq_queued(tsk);\n'
    '\n'
    '\tif (queued)\n'
    '\t\tdequeue_task(rq, tsk, queue_flags);\n'
    '\tif (running)\n'
    '\t\tput_prev_task(rq, tsk);\n'
    '\n'
    '\tsched_change_group(tsk);\n'
    '\n'
    '\tif (queued)\n'
    '\t\tenqueue_task(rq, tsk, queue_flags);\n'
    '\tif (running) {\n'
    '\t\tset_next_task(rq, tsk);\n'
    '\t\t/*\n'
    '\t\t * After changing group, the running task may have joined a\n'
    '\t\t * throttled one but it\'s still the running task. Trigger a\n'
    '\t\t * resched to make sure that task can still run.\n'
    '\t\t */\n'
    '\t\tresched_curr(rq);\n'
    '\t}\n'
)

SCHED_CHANGE_BLOCK_RE = re.compile(
    r'\tSCHED_CHANGE_BLOCK\(rq, tsk,\n'
    r'\t\t\t   DEQUEUE_SAVE \| DEQUEUE_MOVE \| DEQUEUE_NOCLOCK\) \{\n'
    r'\t\tsched_change_group\(tsk\);\n'
    r'\t\}\n'
)
RESCHED_RE = re.compile(
    r'\tif \(task_current\(rq, tsk\)\)\n'
    r'\t\tresched_curr\(rq\);\n'
)


def fix_core() -> int:
    path = 'kernel/sched/core.c'
    src = open(path, encoding='utf-8', errors='replace').read()

    func_start = src.find('void sched_move_task(struct task_struct *tsk)')
    if func_start < 0:
        print('未找到 sched_move_task()，无法修复 kernel/sched/core.c')
        return 1
    func_end = src.find('\n}\n', func_start)
    if func_end < 0:
        print('sched_move_task() 函数结尾不完整，无法修复 kernel/sched/core.c')
        return 1
    body = src[func_start:func_end]

    m = SCHED_CHANGE_BLOCK_RE.search(body)
    if not m:
        print('sched_move_task() 里未找到期望的 SCHED_CHANGE_BLOCK 段，无法修复 kernel/sched/core.c')
        return 1
    r = RESCHED_RE.search(body, m.end())
    if not r:
        print('sched_move_task() 里未找到期望的 task_current/resched_curr 段，无法修复 kernel/sched/core.c')
        return 1

    new_body = body[:m.start()] + NEW_SCHED_MOVE_BLOCK + body[r.end():]

    # hunk #42 已插入 queued/running/queue_flags 声明、第二段 hunk 已删掉 group 声明；
    # 若因源码版本不同没插上，这里兜底补上。
    if 'int queued, running' not in new_body:
        brace = new_body.find('\n{\n')
        if brace < 0:
            print('sched_move_task() 函数体开头异常，无法修复 kernel/sched/core.c')
            return 1
        decl = ('\n{\n'
                '\tint queued, running, queue_flags =\n'
                '\t\tDEQUEUE_SAVE | DEQUEUE_MOVE | DEQUEUE_NOCLOCK;\n')
        new_body = new_body[:brace] + decl + new_body[brace + 3:]

    src = src[:func_start] + new_body + src[func_end:]
    open(path, 'w', encoding='utf-8').write(src)
    os.remove('kernel/sched/core.c.rej')
    print('已修复 kernel/sched/core.c 的 sched_move_task 已知 reject（显式 dequeue/enqueue 流程）')
    return 0


def main() -> int:
    rejs = sorted(p.replace(os.sep, '/') for p in glob.glob('**/*.rej', recursive=True))
    if rejs == ['kernel/fork.c.rej']:
        return fix_fork()
    if rejs == ['kernel/fork.c.rej', 'kernel/sched/core.c.rej']:
        rc = fix_fork()
        if rc != 0:
            return rc
        return fix_core()
    print('reject 不在自动修复范围（只处理 kernel/fork.c.rej 及其与 kernel/sched/core.c.rej 的组合）：', rejs)
    return 0


if __name__ == '__main__':
    sys.exit(main())
