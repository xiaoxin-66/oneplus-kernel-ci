# configs 目录

这里只在需要给某个机型追加 **该源码树里真实存在** 的配置项时使用。

命名规则：`<机型小写>_fragment.config`，例如：

- `oneplusace5pro_fragment.config`

内容就是普通的 kconfig 片段：

```
CONFIG_XXX=y
# CONFIG_YYY is not set
```

注意：

1. 片段里写不存在的符号，kconfig 会打警告并自动丢弃，**不会导致内核无法开机**，但也不会生效。
2. 不要在这里写 `CONFIG_SUSFS` / `CONFIG_KSU` / `CONFIG_KPM` 这类符号——它们由 Root 管理器与 SUSFS 的集成脚本按实际源码状态自动写入，手写只会产生无效配置。
3. 默认不提供任何片段，保持内核配置与官方 defconfig 一致是最稳的开机路径。
