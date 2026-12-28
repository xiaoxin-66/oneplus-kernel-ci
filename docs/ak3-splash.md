# AK3 内置开机画面

## 机型对比

`oneplus-kernel-ci` 当前支持 59 个机型；`oplus-realme-splash-kits` v1.0.0 提供 20 个机型的开机画面。两者交集为 **14 个套件机型（对应 15 个仓库机型选项）**：

| 仓库机型 | 显示名 | 开机画面素材 | boot | fastboot |
| --- | --- | --- | --- | --- |
| `oneplus_11_b` | OnePlus 11 | `oneplus11_huimiao.splash.img` | 1080×2412 | 1080×2400 |
| `oneplus_12_b` | OnePlus 12 | `oneplus12_huimiao.splash.img` | 1440×3168 | 1440×3120 |
| `oneplus_13_b` | OnePlus 13 | `oneplus13_huimiao.splash.img` | 1440×3168 | 1440×3120 |
| `oneplus_13t_b` | OnePlus 13T | `oneplus13t_huimiao.splash.img` | 1216×2640 | 1216×2640 |
| `oneplus_15` | OnePlus 15 | `oneplus15_huimiao.splash.img` | 1272×2772 | 1240×2772 |
| `oneplus_15t` | OnePlus 15T | `oneplus15t_huimiao.splash.img` | 1216×2640 | 1216×2640 |
| `oneplus_ace3_b` | OnePlus Ace 3 | `oneplusace3_huimiao.splash.img` | 1264×2780 | 1264×2780 |
| `oneplus_ace3_pro_b` | OnePlus Ace 3 Pro | `oneplusace3pro_huimiao.splash.img` | 1264×2780 | 1264×2780 |
| `oneplus_ace5_b` | OnePlus Ace 5 | `oneplusace5_huimiao.splash.img` | 1264×2780 | 1264×2780 |
| `oneplus_ace5_pro_b` | OnePlus Ace 5 Pro | `oneplusace5pro_huimiao.splash.img` | 1264×2780 | 1264×2780 |
| `oneplus_ace_6` | OnePlus Ace 6 | `oneplusace6_huimiao.splash.img` | 1272×2800 | 1272×2800 |
| `oneplus_ace_6t` | OnePlus Ace 6T | `oneplusace6t_huimiao.splash.img` | 1272×2800 | 1272×2800 |
| `oneplus_turbo_6` | OnePlus Turbo 6 | `oneplusturbo6_huimiao.splash.img` | 1272×2772 | 1240×2772 |
| `oneplus_16` | OnePlus 16 | `oneplus16_huimiao.splash.img` | 1272×2772 | 1240×2772 |
| `oneplus_16_aosp` | OnePlus 16 AOSP | `oneplus16_huimiao.splash.img` | 1272×2772 | 1240×2772 |

套件中有、但仓库没有对应机型的 6 个：OPPO Find X7 Ultra、OPPO Find X8 Ultra、Realme GT7 Pro、Realme GT8 Pro、Realme GT8、Realme Neo8。

其余 44 个仓库机型没有对应开机画面，AK3 包不会带 `splash.img`。

## 构建流程

1. `scripts/ak3-splash-map.sh` 维护仓库机型 → 素材文件名 + SHA-256。
2. `build.yml` 的 **AK3 Splash Image** 步骤从本仓库 Release [`splash-girl-v1`](https://github.com/xiaoxin-66/oneplus-kernel-ci/releases/tag/splash-girl-v1) 下载对应素材，校验 SHA-256 后放到 `AnyKernel3/splash.img`。
3. `scripts/ak3-splash.sh` 由 `Rebrand Flash Text` 步骤追加到 `anykernel.sh`；包内有 `splash.img` 时才会生效。
4. 最终 AK3 包根目录会多一个 `splash.img`，其余文件不变。

## 刷入行为

- 优先写 `splash_a` / `splash_b`；两个分区都存在时都写，只有一个时写存在的那个。
- 没有 A/B 槽时写 `splash`。
- 不会写 `splash_odm`。
- 写入前尝试备份原分区到 `/sdcard/<分区>_backup_<时间>.img`；`/sdcard` 不可写时跳过并在刷入界面提示。
- 镜像大于分区时跳过该分区并提示，不会截断写入。
- 刷入顺序：内核 → SUSFS 模块询问 → 开机画面 → 随包模块询问。

## 手动刷入

如果不想用 AK3 自动刷，仍可使用 20 机型成品包里的同名镜像手动 `dd` / `fastboot`，方法见该成品包的 README。AK3 只带上述 15 个仓库机型选项（14 个套件机型）的素材。

## 更新素材

1. 替换 Release `splash-girl-v1` 中的对应附件（或换新 tag 并同步 `AK3_SPLASH_RELEASE_TAG`）。
2. 更新 `scripts/ak3-splash-map.sh` 中的文件名与 SHA-256。
3. 重新构建目标机型，确认 AK3 包根目录有 `splash.img`，并确认安装日志出现「开机画面」段落。

## 说明

- 原始 splash 套件：`matsuzaka-yuki/oplus-realme-splash-kits` v1.0.0，作者松坂有希。
- 人物图由 HuiMiao 提供；仅供个人玩机交流使用，禁止商用或二次售卖。
