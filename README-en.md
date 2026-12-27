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
| `KPM` | choice | `N/A` | `KPM` (patch_linux), `KPN` (kptools + kpimg), `N/A` |
| `SUSFS_CI` | choice | `N/A` | SUSFS module source: `CI`, `Release`, or `N/A` |
| `SUSFS_META` | string | empty | SUSFS rollback (commit hash or count), `-1` disables |
| `SUSFS_DEV` | boolean | off | Pull the SUSFS-DEV branch |

**Patch switches**

| Input | Type | Default | Meaning |
|---|---|---|---|
| `LSM_BBG` | boolean | off | Critical partition write protection (BBG) |
| `NETFILTER` | boolean | on | Network feature extensions |
| `CCM` | boolean | on | Congestion control (BBRv1 + BBRv3 + ECN) |
| `NOMOUNT` | boolean | off | NoMount metamodule |
| `UNICODE_BYPASS` | boolean | off | Unicode invisible code point bypass fix (6.1+ / 6.1- chosen automatically) |
| `SCHED_HMBIRD` | boolean | off | Fengchi (HMBIRD) driver 1.0 |
| `VENDOR_ABI_BYPASS` | repo var | `0` | Global `__versions` CRC bypass (`check_version()` returns 0). **Measured: enabling it black-screens after ~5s**, because mismatched vendor modules get loaded too. Off by default; CRC slots are patched surgically instead |
| `VENDOR_EXT_ABI` | repo var | `1` | Add the kernel-side ABI shell the stock `oplus_bsp_sched_ext.ko` asks for (data objects + 12 vendor hooks) |
| `VENDOR_EXT_MODULE` | repo var | `remove` | Deletes the stock sched_ext module after flashing so it cannot register a second scheduler. Guarded: only runs when `SCHED_HMBIRD` is checked **and** `HMBIRD_ENABLE=1`; set `keep` for an A/B comparison |
| `DROID_SPACES` | boolean | off | DroidSpaces lightweight container support |
| `RE_KERNEL` | boolean | off | Re-Kernel |
| `ZRAM` | string | `0/lz4kd/8589934592` | `enable/algorithm/size`; `1/lz4kd/8589934592` = on, lz4kd, 8 GB |
| `LZ4_UPDATE` | boolean | off | Update LZ4 to latest upstream |

**Build and cache**

| Input | Type | Default | Meaning |
|---|---|---|---|
| `FAST_BUILD` | boolean | on | Fast build; falls back to the official script if it fails |
| `DYNAMIC_REPO` | string | `auto` | Manifest repo owner (`auto` follows the appendix repo owner) |
| `SPACE_NOCLEAN` | boolean | off | Skip workspace cleanup (for debugging) |
| `BUILD_NOCACHE` | boolean | off | Ignore and skip caches for this run |

**Extras (added by this fork)**

| Input | Type | Default | Meaning |
|---|---|---|---|
| `HOT_SWITCH` | choice | `on` | Also build a manager-side hot-switch module: install it, tap **Action**, and the embedded kernel replaces the one in the current `boot` slot. No re-flash, no recovery, no PC |
| `AEC5_FENGCHI` | choice | `off` | Fengchi driver: `off`, `pro` (Ace 5 Pro, upstream `sm8750` patch) or `ace5` (Ace 5 non-Pro, ported from the Pro patch) |

---

## Artifacts

**AnyKernel3 zip** — `<repo>_AK3_<Device Name>_HuiMiao_<kernel version><suffix>`, e.g. `oneplus-kernel-ci_AK3_OnePlus15_HuiMiao_6.6.118-...`

Text shown in the flash UI (rebranded, interaction logic unchanged):

- Right at the start of the flash, the name is drawn in a 7-line `#` pixel font, one line at a time (0.2 s per line, ~1.4 s total), then the banner follows. It is pure ASCII on purpose: recovery and manager fonts are monospaced, so it never skews the way `█` blocks can when a CJK font renders them double-width
- `kernel.string`: `OnePlus Kernel by HuiMiao`
- Everything is boxed with one 48-cell rule; device and version are filled in from the real build (version is read straight out of the packaged `Image` `Linux version` string)
- Upstream `=============` / `-----------------` ASCII separators are rewritten into the same box style, opening and closing paired
- Closing banner: `√ 刷 入 完 成`, `制作人 HuiMiao / 灰渺`, first-boot warning, and a reminder to flash stock boot if the device bootloops
- The banner is spliced in right after the `properties` block, so it also appears on the plain osm0sis template (no dependency on any upstream line of copy)

**ZRAM module zip** — `<repo>_ZRAM_<Device Name>_HuiMiao_<kernel version>`, only produced when `ZRAM` starts with `1`. Flash it after the main zip.

**Hot-switch module** — `<repo>_SWITCH_<Device Name>_HuiMiao_<version><suffix>`, produced when `HOT_SWITCH=on`. Flash our AK3 zip once first (that handles AVB), then install this module, open the module page in your manager and tap **Action**: it dumps the current `boot`, swaps in the bundled `kernel` with `magiskboot`, repacks, size-checks and writes it back to the active slot. The first run backs the original up to `/data/local/tmp/hui_hot_switch/boot-orig.img`; any failure aborts before writing. Only works when the kernel lives in `boot` — if no `kernel` is found after unpacking, it exits without writing.

**Fengchi (HMBIRD) — default: built into the kernel.** On Ace 5 the Fengchi scheduler ships as a loadable
module (`oplus_bsp_sched_ext.ko`, built from `vendor/oplus/kernel/cpu/sched_ext/hmbird/`), not as kernel code.
With `VENDOR_EXT_ABI=1` (default) the build adds the exported objects and vendor hooks that module asks for, and
`HMBIRD_ENABLE=1` (default) applies the port patch so the kernel carries Fengchi itself. `VENDOR_ABI_BYPASS=0` (default) keeps the
global CRC check off; instead `tools/patch_crc_targeted.py` rewrites the four `__kcrctab` slots
(`__scx_ops_enabled` / `non_ext_task` / `iso_masks` / `ext_module_loaded`) that the stock module expects. `HMBIRD_ENABLE=0` skips the Fengchi port
patch entirely, so the kernel stays close to stock and the stock module does the scheduling.
Set `HMBIRD_ENABLE=1` plus `SCHED_HMBIRD` to build Fengchi into the kernel instead (the port-patch path below).

**AEC5 Fengchi** — `pro` requires `oneplus_ace5_pro_b` and applies the upstream `sm8750` patch; `ace5` requires `oneplus_ace5_b` and ports the Pro patch (repo-local `patches/fengchi/oneplus_ace5_b.patch` wins, otherwise fuzz-port; any `.rej` aborts the build). With `AEC5_FENGCHI=on`, `FILE` must be `oneplus_ace5_pro_b` (otherwise the run stops with exit 31), the Fengchi driver patch is always applied, and artifacts get `_FENGCHI` / `_AEC5Fengchi`.

**Manager version string** — with the default `KSU_META`, the manager shows `v3.0.0-HuiMiao@builtin-new[commit]`.

---

## Layout

```
.github/workflows/build.yml      main workflow (Kernel Build Action)
.github/workflows/cleanup.yml    run and cache cleanup
patches/                         bbrv3, ntsync, susfs, kpm/patch_linux, kpn/, hmbird, unicode bypass, ...
scripts/                         SusfsCompat.kts, SusfsContext.kts, defconfig_utils.sh, maximize-build-space.sh, ...
hotswitch/                       hot-switch module template (action.sh, customize.sh, module.prop.tpl)
lib/ccache                       bundled ccache binary
ZRAM.zip                         ZRAM module sources, unpacked and built by the workflow
```

---

## Notes

- **25 inputs is a hard limit** for `workflow_dispatch`. Exceeding it invalidates the whole workflow. We are at exactly 25 — merge any new feature into existing inputs instead of adding more.
- **Enable write permissions**: Settings → Actions → General → Workflow permissions → Read and write, otherwise artifact upload and releases fail.
- **`ZRAM.zip` must be committed**; a `*.zip` rule in `.gitignore` silently breaks the ZRAM step.
- **`cleanup.yml` matches by display name** — pass `Kernel Build Action` as `workflow_name`.
- **Fast-build failures are expected** on some older kernels; the run automatically retries with the official script (`Fallback to Build Kernel`).
- **Back up your stock `boot` / `init_boot`** before flashing. First boot is slow; flash the stock image to recover from a bootloop.

---

## Legacy kernels (5.10 / 5.15)

Kernels older than 6.1 automatically get a compatibility profile:

- **No version-string change** — the random pseudo-official suffix step is skipped, so `setlocalversion` stays untouched. On 5.10/5.15 the vendor modules in `vendor_dlkm` carry a fixed vermagic; changing the release string makes them refuse to load and the device hangs on boot. This is the most common cause of "flashes fine, never boots".
- **`LZ4_UPDATE` disabled** — upstream LZ4 relies on newer kernel APIs.
- **`Image` delivered as `Image.gz`** — smaller footprint, matching stock boot layout; a warning is raised if it is still over 32 MB.

If you set `SUFFIX` yourself it is still honoured, but a warning is emitted. Kernels 6.1+ are unaffected.

**Debug order when a legacy build does not boot:** run the minimal build first (`KPM=N/A`, `SUSFS_CI=N/A`, all patch switches off, `ZRAM=0/...`, `SUFFIX` empty), then add `KPM`, then `SUSFS_CI`, then BBG / NETFILTER / CCM one at a time. The step where it stops booting is the incompatible one. Logs: `adb shell cat /proc/last_kmsg` or `/sys/fs/pstore/console-ramoops`; recovery via fastboot flashing the stock `boot`.

This profile lowers the risk; it cannot guarantee a boot on every device.

## Supported features per device

The `Run workflow` form is static — GitHub cannot hide inputs per device. The filtering happens at build time instead: unsupported features never run, never show up in the log, and are omitted from the Job Summary, which lists only what this device actually supports.

- **5.10 / 5.15**: BBRv3 (`CCM`), ZRAM module, Unicode bypass, DroidSpaces, Re-Kernel, BBG, NoMount, KPM / KPN, hot switch
- **6.1**: all of the above plus LZ4 update (`LZ4_UPDATE`)
- **6.6**: all of the above plus the Fengchi driver (`SCHED_HMBIRD`; `AEC5_FENGCHI` preset for Ace 5 Pro)
- **6.12**: Unicode bypass, DroidSpaces, Re-Kernel, LZ4 update, BBG, NoMount, KPM / KPN, hot switch, Fengchi driver (limited to sm8750 / mt6991 platforms)

The Fengchi driver only exists for **`sm8750` (Snapdragon 8 Elite, incl. Ace 5 Pro), `mt6991` (Dimensity 9400) and `sm8735`** — it is hidden everywhere else.

---

HuiMiao / 灰渺　QQ channel: HX00000OvO　TG channel: @OnePlusXingQiu (proxy required)
