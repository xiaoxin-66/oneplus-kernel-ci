#!/usr/bin/env python3
"""修复风驰（HMBIRD）上游补丁在 OnePlus 6.6 源码 kernel/fork.c 上的两个 reject。

上游 SCHED_PATCH 的 fengchi_<机型>.patch 是按没有 OnePlus 追加代码的 6.6 源码生成的，
而 OnePlus 6.6 源码在 __put_task_struct / copy_process 里多了
trace_android_vh_put_task、put_dmabuf_info、bad_fork_cleanup_dmabuf 等行，
所以这两个 hunk 会失败：

  1) __put_task_struct 里 sched_ext_free(tsk) → hmbird_free(tsk)
  2) copy_process 尾部 bad_fork_core_free / bad_fork_cancel_cgroup 两个标签

补丁的其它 hunk 都已成功应用；这里只补这两处，保留 OnePlus 自己的 trace/dmabuf 代码。
脚本在当前目录（kernel_platform/common）运行，只处理 kernel/fork.c.rej；
如果 reject 不止这一份，或上下文对不上，就直接退出，让 check_rejects 继续报错。
"""
import glob
import os
import sys


def main() -> int:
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


if __name__ == '__main__':
    sys.exit(main())
