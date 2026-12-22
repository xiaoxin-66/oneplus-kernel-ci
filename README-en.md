# Kernel Build Action

Automated kernel builds for OnePlus devices · by **HuiMiao (灰渺)**

Repository: `xiaoxin-66/oneplus-kernel-ci`　Workflow: `Kernel Build Action`　License: MIT

No local toolchain needed. Pick a device on the GitHub Actions page, press Run, and download a flashable AnyKernel3 zip with SukiSU Nova / SUSFS support.

---

## Quick start

1. Open the repo's **Actions** tab and select **Kernel Build Action** on the left.
2. Click **Run workflow** (branch `main`).
3. Pick your device in the `配置文件` dropdown (57 options); leave everything else at its default.
4. Run it. A full build takes roughly 40–90 minutes (less with fast build enabled).
5. When it finishes, download the AK3 zip from **Artifacts** at the bottom of the run page. A ZRAM module zip appears as well if ZRAM is enabled.

---

## Inputs (23 total, all optional except the defaults shown)

**Device and version identity**

| Input | Type | Default | Meaning |
|---|---|---|---|
| `FILE` | choice | `oneplus_15` | Device config. 57 options covering Nord / Ace / numbered flagships / Pad |
| `SUFFIX` | string | empty | Custom kernel suffix. Empty = random spoofed-official suffix, `-1` = no suffix |
| `RESUBLEVEL` | string | empty | Kernel SUBLEVEL spoofing |
| `BUILD_TIME` | string | `Wed Jul 15 11:18:49 UTC 2026` | Custom build time. `F` = current UTC, `-1` = disabled |
| `KSU_META` | string | `main/builtin/HuiMiao/` | `branch/builtin-branch/version-tag/rollback-commit`; first two required |

**Root and kernel modules**

| Input | Type | Default | Meaning |
|---|---|---|---|
| `KPM` | choice | `KPM` | `KPM` (patch_linux), `KPN` (kptools + kpimg), `N/A` |
| `SUSFS_CI` | choice | `N/A` | SUSFS module source: `CI`, `Release`, or `N/A` |
| `SUSFS_META` | string | empty | SUSFS rollback (commit hash or count), `-1` disables |
| `SUSFS_DEV` | boolean | off | Pull the SUSFS-DEV branch |

**Patch switches**

| Input | Type | Default | Meaning |
|---|---|---|---|
| `LSM_BBG` | boolean | on | Critical partition write protection (BBG) |
| `NETFILTER` | boolean | on | Network feature extensions |
| `CCM` | boolean | on | Congestion control (BBRv1 + BBRv3 + ECN) |
| `NOMOUNT` | boolean | off | NoMount metamodule |
| `UNICODE_BYPASS` | boolean | off | Unicode invisible code point bypass fix (6.1+ / 6.1- chosen automatically) |
| `SCHED_HMBIRD` | boolean | off | Fengchi (HMBIRD) driver 1.0 |
| `DROID_SPACES` | boolean | off | DroidSpaces lightweight container support |
| `RE_KERNEL` | boolean | off | Re-Kernel |
| `ZRAM` | string | `0/lz4kd/8589934592` | `enable/algorithm/size`; `1/lz4kd/8589934592` = on, lz4kd, 8 GB |
| `LZ4_UPDATE` | boolean | off | Update LZ4 to latest upstream |

**Build and cache**

| Input | Type | Default | Meaning |
|---|---|---|---|
| `FAST_BUILD` | boolean | on | Fast build; falls back to the official script if it fails |
| `DYNAMIC_REPO` | string | `Numbersf` | Manifest repo owner for devices missing from OnePlusOSS |
| `SPACE_NOCLEAN` | boolean | off | Skip workspace cleanup (for debugging) |
| `BUILD_NOCACHE` | boolean | off | Ignore and skip caches for this run |

---

## Artifacts

**AnyKernel3 zip** — `<repo>_AK3_<Device Name>_HuiMiao_<kernel version><suffix>`, e.g. `oneplus-kernel-ci_AK3_OnePlus15_HuiMiao_6.6.118-...`

Text shown in the flash UI (rebranded, interaction logic unchanged):

- `kernel.string`: `OnePlus Kernel by HuiMiao`
- `开始安装一加定制内核 (HuiMiao)...`
- `Powered by GitHub@xiaoxin-66 (HuiMiao / 灰渺)` plus `QQ 频道: HX00000OvO` and `TG 频道: @OnePlusXingQiu`
- Closing banner: `刷 入 完 成`, `制作人: HuiMiao / 灰渺`, first-boot warning, and a reminder to flash stock boot if the device bootloops

**ZRAM module zip** — `<repo>_ZRAM_<Device Name>_HuiMiao_<kernel version>`, only produced when `ZRAM` starts with `1`. Flash it after the main zip.

**Manager version string** — with the default `KSU_META`, the manager shows `v3.0.0-HuiMiao@builtin-new[commit]`.

---

## Layout

```
.github/workflows/build.yml      main workflow (Kernel Build Action)
.github/workflows/cleanup.yml    run and cache cleanup
patches/                         bbrv3, ntsync, susfs, kpm/patch_linux, kpn/, hmbird, unicode bypass, ...
scripts/                         SusfsCompat.kts, SusfsContext.kts, defconfig_utils.sh, maximize-build-space.sh, ...
lib/ccache                       bundled ccache binary
ZRAM.zip                         ZRAM module sources, unpacked and built by the workflow
pic/                             images
```

---

## Notes

- **25 inputs is a hard limit** for `workflow_dispatch`. Exceeding it invalidates the whole workflow. We use 23 — merge new features into existing inputs instead of adding more.
- **Enable write permissions**: Settings → Actions → General → Workflow permissions → Read and write, otherwise artifact upload and releases fail.
- **`ZRAM.zip` must be committed**; a `*.zip` rule in `.gitignore` silently breaks the ZRAM step.
- **`cleanup.yml` matches by display name** — pass `Kernel Build Action` as `workflow_name`.
- **Fast-build failures are expected** on some older kernels; the run automatically retries with the official script (`Fallback to Build Kernel`).
- **Back up your stock `boot` / `init_boot`** before flashing. First boot is slow; flash the stock image to recover from a bootloop.

---

## Credits and disclaimer

A full replica of the MIT-licensed `Numbersf/Action-Build`, rebranded for HuiMiao: workflow renamed to `build.yml`, display name `Kernel Build Action`, flash text and manager tag replaced. Core build logic is unchanged.

Upstream projects involved (names only): SukiSU Nova, SUSFS, KernelSU / KernelSU-Next, AnyKernel3, BBRv3, ntsync, HMBIRD, DroidSpaces, Re-Kernel, NoMount, ZRAM add-on module, KPM / KPN tooling.

Building and flashing kernels carries risk; back up first and proceed at your own risk. Builds are for personal use only.

---

HuiMiao / 灰渺　QQ channel: HX00000OvO　TG channel: @OnePlusXingQiu (proxy required)
