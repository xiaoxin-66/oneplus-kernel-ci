
/* ===== HuiMiao-compat: 原厂 sched_ext / hmbird 模块的内核侧 ABI =====
 * 数据对象布局取自原厂内核 BTF（见 fengchi-abi-stock.h），字节级一致。
 * 本内核不使用这些对象，只提供符号让原厂 oplus_bsp_sched_ext.ko 能加载。
 */
#include <linux/proc_fs.h>
#include <linux/jump_label.h>
#include <linux/sched/task.h>

/* 原厂 hmbird_sched_rq_stats，size=56（字段布局取自 BTF） */
struct hmbird_sched_rq_stats {
	u64	window_start;
	u64	latest_clock;
	u32	prev_window_size;
	u64	task_exec_scale;
	u64	prev_runnable_sum;
	u64	curr_runnable_sum;
	int	*sched_ravg_window_ptr;
};

/* 声明成 8 字节对齐的大对象，模块按 1/4/8 字节读写都不会越界踩到邻居 */
unsigned long ext_module_loaded;
unsigned long scx_irq_work_lastq_ws;
struct hmbird_sched_rq_stats scx_sched_rq_stats;
struct proc_dir_entry *hmbird_dir;
struct task_struct *non_ext_task;

EXPORT_SYMBOL_GPL(ext_module_loaded);
EXPORT_SYMBOL_GPL(scx_irq_work_lastq_ws);
EXPORT_SYMBOL_GPL(scx_sched_rq_stats);
EXPORT_SYMBOL_GPL(hmbird_dir);
EXPORT_SYMBOL_GPL(non_ext_task);
EXPORT_SYMBOL_GPL(__scx_ops_enabled);

bool task_is_scx(struct task_struct *p)
{
	return p->sched_class == &ext_sched_class;
}
EXPORT_SYMBOL_GPL(task_is_scx);

void scx_get_md_info(unsigned long *vaddr, unsigned long *size)
{
	if (vaddr)
		*vaddr = 0UL;
	if (size)
		*size = 0UL;
}
EXPORT_SYMBOL_GPL(scx_get_md_info);

static int __init hmbird_abi_init(void)
{
	/* 原厂模块会把调度条目挂在 hmbird_dir 下面，给个真实的 proc 目录 */
	hmbird_dir = proc_mkdir("hmbird", NULL);
	non_ext_task = &init_task;
	return 0;
}
device_initcall(hmbird_abi_init);
