# AK3 内置开机画面

## 机型对比

`oneplus-kernel-ci` 当前支持 59 个机型；共有 **32 个机型文件（对应 33 个仓库机型选项）** 带专属开机画面：14 个来自 `oplus-realme-splash-kits` v1.0.0 套件，18 个用 OnePlus 原厂 splash 镜像改作（一加数字系列 / 一加 Ace 2–6 系列 / 一加平板系列 / Turbo 6 系列）。

> 2026-12-30：31 个素材整体提升清晰度——角色图改用用户提升画质后的 2× 超清图（1368×4096）再缩放（输出仍按各机型原分辨率），文字/图形改为 2× 超采样后 LANCZOS 缩小；文件名与分辨率不变，哈希已全部更新。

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
| `oneplus_10_pro_b` | OnePlus 10 Pro | `oneplus10pro_huimiao.splash.img` | 1080×2412 | 1080×2400 |
| `oneplus_ace2_b` | OnePlus Ace 2 | `oneplusace2_huimiao.splash.img` | 1240×2772 | 1240×2772 |
| `oneplus_ace2_pro_b` | OnePlus Ace 2 Pro | `oneplusace2pro_huimiao.splash.img` | 1240×2772 | 1240×2772 |
| `oneplus_ace_2v_b` | OnePlus Ace 2V | `oneplusace2v_huimiao.splash.img` | 1240×2772 | — |
| `oneplus_ace_3v_b` | OnePlus Ace 3V | `oneplusace3v_huimiao.splash.img` | 1240×2772 | 1240×2772 |
| `oneplus_ace5_ultra_b` | OnePlus Ace 5 至尊版 | `oneplusace5ultra_huimiao.splash.img` | 1272×2800 | — |
| `oneplus_ace5_race_b` | OnePlus Ace 5 竞速版 | `oneplusace5race_huimiao.splash.img` | 1080×2392 | — |
| `oneplus_ace6_ultra` | OnePlus Ace 6 至尊版 | `oneplusace6ultra_huimiao.splash.img` | 1272×2772 | — |
| `oneplus_pad_mt6983_b` | OnePlus Pad (MT6983) | `onepluspad_huimiao.splash.img` | 2800×2000 | — |
| `oneplus_pad2_b` | OnePlus Pad 2 | `onepluspad2_huimiao.splash.img` | 3000×2120 | — |
| `oneplus_pad2_mt6991_b` | OnePlus Pad 2（天玑版） | `onepluspad2_huimiao.splash.img` | 3000×2120 | — |
| `oneplus_pad_2_pro_b` | OnePlus Pad 2 Pro | `onepluspad2pro_huimiao.splash.img` | 3392×2400 | 1080×288 |
| `oneplus_pad_3_pro` | OnePlus Pad 3 Pro | `onepluspad3pro_huimiao.splash.img` | 3392×2400 | 1080×288 |
| `oneplus_pad_3_b` | OnePlus Pad 3 | `onepluspad3_huimiao.splash.img` | 3392×2400 | 1080×288 |
| `oneplus_pad_4` | OnePlus Pad 4 | `onepluspad4_huimiao.splash.img` | 3392×2400 | 1080×288 |
| `oneplus_pad_pro_b` | OnePlus Pad Pro | `onepluspadpro_huimiao.splash.img` | 3000×2120 | 1080×288 |
| `oneplus_turbo_6v` | OnePlus Turbo 6V | `oneplusturbo6v_huimiao.splash.img` | 1272×2772 | 1272×2772 |
| `oneplus_turbo_6x_b` | OnePlus Turbo 6X | `oneplusturbo6x_huimiao.splash.img` | 1080×2400 | — |

原套件中有、但仓库没有对应机型的 6 个（OPPO Find X7 Ultra / Find X8 Ultra、Realme GT7 Pro / GT8 Pro / GT8 / Neo8）未收录。

其余 26 个仓库机型没有对应开机画面，AK3 包不会带 `splash.img`。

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

如果不想用 AK3 自动刷，仍可使用 `oneplus_splash_girl`（20 机型套件）和 `oneplus_splash_girl_repo`（本次新增 15 机型）成品包里的同名镜像手动 `dd` / `fastboot`，方法见该成品包的 README。

## 更新素材

1. 替换 Release `splash-girl-v1` 中的对应附件（或换新 tag 并同步 `AK3_SPLASH_RELEASE_TAG`）。
2. 更新 `scripts/ak3-splash-map.sh` 中的文件名与 SHA-256。
3. 重新构建目标机型，确认 AK3 包根目录有 `splash.img`，并确认安装日志出现「开机画面」段落。

## 说明

- 原始 splash 套件：`matsuzaka-yuki/oplus-realme-splash-kits` v1.0.0，作者松坂有希。
- 新增的 15 个机型由用户提供的 OnePlus 原厂 splash 镜像改作（原厂镜像版权归 OPPO / 一加所有）。
- 人物图由 HuiMiao 提供；仅供个人玩机交流使用，禁止商用或二次售卖。
