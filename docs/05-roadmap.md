# 05 — Roadmap

## Plan from 2026-12-27 (current; the phases below are history)

Name: Unimalade (D-044). Three targets share one source: the phone (32-bit, kernel 3.4), arm64 on any kernel from 3.18 to mainline, later x86_64.
Rules for every step: at most 2 subagents (Sonnet 5.6, effort high); I repeat the proof myself; a phone release needs self-test, media-check and the
32-bit corpus at 323 or better; one risky change per phone release, so that a fault has one suspect.

| # | step | done when | size | needs |
|---|---|---|---|---|
| 1 | **Close the kernel work**: repeat the binder 7/8 and INTERNET tests by hand; fix the arm64 zygote crash after many forks | both kernels pass by hand; 50,000 forks | S to M | - |
| 2 | **r158: the name Unimalade** in Settings, About, installer, recovery, README; GitHub repository renamed | no visible "JB-Reborn"; old link forwards | S | - |
| 3 | **Phone gets the shared base**, one release each: r159 `64bit-clean` + `servicemanager-wait`, r160 `binder-both`, r161 `mainline-kernel` + `net-permission` | self-test, corpus, and the phone checks in `spikes/A64-kernel74.md` (alarm with screen off, logcat, date, contacts) | M | 1 |
| 4 | **GKI kernels** 5.15, 6.1, 6.6, 6.12 (4 and 16 KB), Google's files unchanged | home and the 40-app corpus on each | M | 1 |
| 5 | **Modern WebView** (needed now: LibreTube cannot pass YouTube's check without a JavaScript engine of today): (a) AC239 on the phone, off by default; (b) AwDrawFn (Chromium 153 draws only through it), read from a hollow Chromium clone; (c) proof on arm64 with Cromite's ready WebView package; (d) then only the ARMv7 build from a shallow checkout (no history, no symbols; Mac disk has about 230 GB), one night, with qemu-i386 for the 32-bit x86 helpers | (a) corpus with it off, test page on the phone; (c) Cromite draws a page on arm64; (d) the same on the phone, memory measured | L | - |
| 6 | **Phone speed**: the best verified candidates of `spikes/PERF-4.3-TO-17.md` | before and after numbers in `OPTIMIZATION-LOG.md` | S each | list verified |
| 6b | **Small behaviour changes 4.3 to 17** that crash modern apps (owner's idea after LibreTube, AC244). Source: `docs/behaviour-tracker/` (`scripts/behaviour-diff.py`: 18,006 methods compared, 6,350 raw hits, 60 read). First: `ListView.addHeaderView` and `addFooterView` after `setAdapter`, `Fragment.setRetainInstance` in nested fragments (both throw here, not in Android 10; checked). Then a Sonnet subagent reads the rest, only two kinds: null checks we lack, exceptions only we throw | each fix with a test that fails before; both corpora not worse | M, many small ones | - |
| 7 | **Free graphics on arm64**: Mesa's EGL and GLES with gralloc and hwcomposer over DRM/KMS. In the VM two ways: **Zink on VROOOM** inside the guest (owner's idea; google/vrooom, Apache 2.0, a software Vulkan driver that needs a 64-bit CPU, so it runs at full speed under HVF now; it was 4 to 5 times slower than llvmpipe on the 32-bit simulator, `spikes/G2-gl-in-qemu.md`: measure again) and llvmpipe as the comparison; VROOOM also gives apps real Vulkan in the VM. On devices: V3D (Pi 5), Panfrost (J7, Mali-T830) | launcher and a GLES 2 app drawn by Mesa; hwui on; corpus gains the apps that fail for lack of GLES 2 | L to XL | 1 |
| 8a | **Raspberry Pi 5** from RAM over one USB-C cable, card slot empty; then touch, sound, Wi-Fi. Pi Zero 2 W with the ILI9341 after that | home on HDMI (480p), adb over the cable, 40-app corpus | L | 7 for speed; a first picture works without |
| 8b | **Galaxy J7 2016 (SM-J710FQ, `j7xelte`), two routes.** (B, first) unmodified mainline 7.4: `exynos7870-j7xelte.dts` is in the kernel (framebuffer, GPU, touch, power chip), no vendor files. (A, then) **Exynos7870-Revived-Beta** (owner's pointer, active, last push 2026-12-26): kernel **3.18.140, the version our arm64 target runs on**, device and vendor trees for `j7xelte` (lineage-19.1), a repartitioner for a vendor partition; the owner says everything works there. Route A uses the HAL bridge of 8d and can bring camera, sound and calls | B: home on its screen, touch, adb. A: drawn by its GPU driver, sound, Wi-Fi, a call | B: L, A: XL | EFS and boot backup first; compare the FQ device tree; A needs 3 and the bridge of 8d; Samsung files are never published |
| 8c | **Redmi Note 8 (`ginkgo`, SM6125)**: also in mainline 7.4 (`sm6125-xiaomi-ginkgo.dts`, simple framebuffer; **no GPU entry for this chip**). Its faulty panel does not matter: adb and framebuffer pictures over USB. The spare phone for risky boot tests and for the first GSI | home seen through adb; then a GSI with its vendor drivers | M to L | 4; owner: bootloader unlocked? which system is on it? |
| 8d | **Unimalade as a GSI** (generic system image for phones with Treble), arm64: first Redmi Note 8 or J7 (Treble custom ROM), last the **Pixel 7a**. Needs our init as second stage, SELinux with the vendor's policy, hwbinder, bridges from the 4.2.2 HAL calls to HIDL and AIDL (composer, gralloc, the vendor's GLES driver through linker namespaces) | home drawn by the phone's own GPU | XL | 1, 3, 4 |
| 9 | **Windows (Android 7 way): split screen, free windows, taskbar: works in the simulator, merged, off by default (AC243, AC251)** | seen on the phone and in the PC version; picture-in-picture for apps that ask for it; the full corpus with it on | M left | - |
| 10 | **Desktop mode (Android 15 to 17)**, 48 features in the second tracker; built the Android 7 to 10 way: caption bars, taskbar, resizing without restart, keyboard, mouse, several screens | usable on the Pi 5 with mouse and keyboard | XL | 8a, 9 |
| 11 | **x86_64 on Linux 7.4: DONE in VMs (2026-12-27)**: home at 1280x800, Mesa (Zink on VROOOM), mouse and keyboard, corpus 293 of 375, a UEFI disk image that starts like a USB stick (`docs/spikes/X64-port.md`). 2026-12-28: own init, network, sound, `/data` that grows, windows, iris built, in VMs; next a real PC from a USB stick (GPU and Wi-Fi need firmware); 32-bit x86 and the ARM translator later (12 of 375 apps need one) | a real PC shows the home screen, with network | M for the first PC | owner: a PC that may be started from a USB stick |
| 11b | **Desktop login and workflow of Android 17 QPR2, with the real parts (owner, D-047)**: study login screen, several users, session start, desks, taskbar, app handling, lock, sign-out and power menu in `ref/android-17`; the result is the full list of the parts we lack (SurfaceControl transactions, task organizers, shell transitions, WM Shell, multi-user pieces, Kotlin and Compose runtime ...) with sizes and order. Then bring these parts over, lowest layer first, instead of writing look-alikes; our own small version only where the real part would need most of Android 17. Runs on arm64 and x86_64, off on the phone | the map; then layer by layer, each proven in the VM; at the end Android 17's own desktop code runs: log in, desktop, windows, log out | research M, build XL to XXL | 9, 10, 11 |

**J7 2016 (owner, 2026-12-27): TWRP is installed, nothing on it is important, it may be wiped (SYSTEM, DATA, CACHE, BOOT).** Not covered: EFS, modem, NVRAM, PARAM, bootloader and partition table are never written, and the backup of all small partitions comes before the first write. TWRP stays in RECOVERY.
**Order of devices (owner, 2026-12-27): the J7 2016 first; the Pi 5 cannot be found at the moment.** Never two phones on USB during S3 Mini work.

Steps 5, 6 and 9 do not depend on the kernel line, so one subagent can work there while the other one works on 1 to 4, 7 and 8.
**Always open beside it:** rare GCDaemon crash (about 1 in 1,000 starts of one app, old), `Parcel::setDataSize(0)` double free, sleeping features waiting for hardware.
**Trackers:** Android 10 stays the main one (README); 11 to 17 is `feature-tracker/features-11-17.csv`, shown separately once verified. `maxminsdk` stays 29 (D-046).
**Waiting for the owner:** SIM test, compass and GPS outside, Bluetooth device, OTG adapter with USB meter, ESP32 board with USB port?, micro-HDMI adapter, a PC for x86 later. **Pixel 7a** (Tensor G2, not in mainline): a phone in daily use. Always last, only with a system that is gone after a restart (DSU), after the same image ran on a spare phone, with a fresh backup and a yes for that very step; its partitions are never written. The owner says Android 2 and 3 GSIs exist: how they bridge the graphics is what we need.


Effort is relative (S ≈ days, M ≈ 1–2 weeks, L ≈ several weeks, XL ≈ months), not a promise. Phases 2 and 4 hold most of the uncertainty.

| Phase | Name | Effort | Exit criteria |
|-------|------|--------|---------------|
| **0** | Host toolchain & spikes ✅ | S | Colima+Rosetta works; spikes S0.1–S0.7 recorded with results; D-004/D-005 settled |
| **1** | Builder image & sources ✅ | S–M | `docker/Dockerfile` builds; `aosp-4.2.2/` and trimmed `ref/android-10/` synced and sized; disk numbers recorded; `scripts/dsh` works |
| **2** | 64-bit host port → baseline build ✅ (system.img, 2026-12-02) | L (risk: high) | rungs R1–R5 of [02](02-host-64bit-port.md) green; `system.img` produced; zero 32-bit host binaries (audit script clean or each exception justified); patches exported & re-applicable on a fresh sync |
| **3** | Boot & test harness 🟡 (boots to Home, baseline recorded; smoke suite + reproducibility pending) | M | an image boots in some emulation (see below); smoke suite automated; **footprint baseline frozen** (size/RAM/boot) |
| **4** | Interim compat + corpus 🟡 (corpus, gap-scan, corpus-run tooling done; baseline run in progress) | M–L | corpus (API 17–29) + gap-scan; AC1 (minSdk), AC5/AC6 (certs/TLS/tz) done on Dalvik; baseline pass-rates recorded |
| **5** | **ART / runtime port** (ladder) | XL (risk: very high) | spikes A1–A4 done, generation ladder chosen; each rung boots in the harness with no corpus regression; native multi-dex works; then dex 037–039 + Java 8+ library coverage |
| **6** | Framework API 18→29 surface + features | XL (ongoing) | AC3 backlog worked down level by level; `SDK_INT` raised only when a level is complete; SAF, security lib refresh, **GLES 3→2 translation layer (G1, D-018)**, microG hook, WebView, opt-in gesture nav/dark theme |
| **7** | Device bring-up: Galaxy S3 Mini VE (Marvell SoC) | XL (risk: very high) | see [07](07-device-notes.md); kernel (+ patch series, D-015) + vendor blobs + HALs; the kernel-feature check (spike A2) starts **earlier**, during Phase 4–5 |

## Phase 3 detail: how do we run it without a device?

Apple M1 cannot execute 32-bit ARM natively, so *any* test of an ARMv7 image needs emulation (this is test-time only,
unrelated to the "no QEMU for building" goal). Options to evaluate in Phase 3 (spike P3.1):

1. **x86 generic target** (`aosp_x86`) built from the same tree, booted in QEMU x86_64 (TCG on M1) with AOSP's
   prebuilt goldfish/x86 kernel from `prebuilts/qemu-kernel` or Android-x86's 4.2 kernel — exercises *framework* work
   (all our Java/Dalvik/libcore changes) even though the real device is ARM. Needs the host 64-bit port to cover the x86 target too.
2. **ARM goldfish image in QEMU (TCG ARMv7)** — closest to the final device; kernel/board support is the hard part.
3. **Real device** — the ultimate test, but Phase 7.

Recommended start: option 1, add 2 if cheap. Native-code ARM-only paths (NEON etc.) are verified on the device later.

## First two weeks (concrete)

1. Get go-ahead → `brew install colima docker …`; run S0.1–S0.7; write results into `docs/BUILD-LOG.md`.
2. Write `docker/Dockerfile`, build image, run `scripts/dsh`.
3. `repo sync` 4.2.2 (depth 1); measure size; sync A10 trimmed list; measure.
4. Run `scripts/audit-prebuilts`; produce the "32-bit things we must replace" list; pick toolchain (H5) and JDK (H6).
5. Reach rung R2 (host tools build as 64-bit).

## Dependencies / order rules

- Phase 2 gates everything. No backport work before a baseline build exists.
- Tier A compat items (Phase 4) before Tier B/C features.
- Device work (Phase 7) starts only with: ROM v1 success criteria met (see [00](00-vision-and-scope.md)).

## Root for apps (owner's question, 2026-12-30)
| Way | S3 Mini (32-bit ARM, 3.4) | J7 2016 (arm64, 3.18) | Mainline 7.4, PC |
|---|---|---|---|
| APatch | no: arm64 only | possible: supports 3.18 to 6.12; needs `CONFIG_KALLSYMS`; Samsung support "planned" | no (up to 6.12) |
| KernelSU-Next | no: its manager is built for arm64, x86_64, riscv64 only | 3.x only experimental, kernel must be built from source | documented up to 6.6 |
| Own `su` (small daemon + question on the screen, off by default) | yes | yes | yes |

Both projects expect Android 8+ (manager minSdk 26) and SELinux; our system has none, so their userspace needs changes. Suggested: the own `su`
first, one way for all devices, then APatch on the J7 as an experiment. Sources: READMEs of `bmax121/APatch`, `KernelSU-Next/KernelSU-Next`.

**The owner's requirements (2026-12-30): modules of Magisk / KernelSU, and banking apps must not break.** Design:
1. `su` daemon with a question per app; no `su` file that all apps see: only the mount namespace of an allowed app gets it (an app without root sees a system without root). Off by default.
2. Modules: `module.prop`, `customize.sh`, `system/` by bind mounts ("magic mount": 3.4 has no overlayfs), `post-fs-data.sh`, `service.sh`, `system.prop`, `uninstall.sh`; a safe mode after a failed start (we have the boot counter). Mounts also only where wanted (per-app list).
3. Not possible or not planned: Zygisk/LSPosed modules (hook newer ART), `sepolicy.rule` (no SELinux), kernel modules of KernelSU/APatch; modules made for Android 8+ system files.
4. Banking apps: root itself is invisible to them by (1). What stays: this ROM is a test-key build without Google's certification, so apps that ask Play Integrity refuse with or without root. No forged attestation.
Order: (1) + test app, (2) with two or three simple modules, then APatch on the J7.

## Linux programs: a small Alpine beside Android (owner's idea, 2026-12-31; not started)

Alpine's C library (musl) has a low minimum kernel, so the same idea fits 3.4 and 7.4 (single programs may need newer system calls: test).
- **What it is:** Alpine's minimal root file system as one folder or image on `/data`, downloaded by the user on request, not in the ROM.
- **Kernels** (read 2026-12-31): S3 Mini 3.4 shows `ipc net uts` in `/proc/self/ns`, no user namespaces: a `chroot` with mounts of
  its own, no real container. J7 3.18: PID, UTS, NET namespaces, seccomp, overlayfs, no user namespaces. J7 7.4: all, with user
  namespaces: a real container.
- **Safety:** the programs run as an unprivileged user with all capabilities dropped; nobody gets Android's root through it. The
  small helper that needs root (mounts, chroot) belongs into the `su` daemon's permission question, not into a second way to root.
  Only one shared folder on the SD card is visible, not `/data` or `/system`.
- **Order:** 1. by hand over adb on both phones (`apk add`, network, DNS, what fails on 3.4); 2. a terminal app; 3. start, stop and delete in
  Settings, own network permission group; 4. windows: an X server app or a small Wayland one, with the desktop mode, J7 and PC first.
- **Costs to measure:** storage, RAM of an idle shell, start time. No service may run when no Linux program does.

**Owner's wishes of 2026-12-31 (afternoon):** ARMv7 is the minimum. Linux windows are Android windows: each has its own entry in the app switcher, Android's
window manager moves and closes them; no Linux desktop.
- **Repository: Alpine's own** (`main`, `community`; armv7, aarch64, x86_64). Nura (postmarketOS until 2026-09) is built on Alpine and adds packages for
  phones as an operating system; it removed armhf in 2026-06. Alpine still lists armhf (ARMv6); we do not need it.
- **Second base for the PC: Debian**, for programs made for glibc only. Android Studio for Linux is one of them, x86_64 only: PC build, not J7 or S3 Mini.
- **Windows:** a small Wayland compositor inside an Android app; each `xdg_toplevel` opens one activity in a task of its own (title and icon through
  `setTaskDescription`; close and resize go back as Wayland events; free windows through AC243). X11 programs through `xwayland-satellite` or
  rootless Xwayland. To read first: `Xtr126/wlroots-android-bridge` (labwc, one activity per window, GPU buffers; licence, Android version and
  recents behaviour not checked). Input, clipboard, keyboard, sound (PipeWire or Pulse to AudioTrack) come after the first window.
- **Buffers:** shared memory first (works on 3.4 with a copy), dma-buf where kernel and gralloc allow it (7.4, PC).
- **Order:** shell on all three devices; one Wayland window on the PC build; app switcher; X11; then the phones.

**J7: 7.4 is the main system from 2026-12-31 on (owner), 3.18 only the way back.** Closed Samsung files: owner's idea is `DatanoiseTV/revenant` (Apache-2.0, a
language model over radare2/Ghidra). Use it only where no source exists (first candidate: the modem's user space protocol, after a look at free
work for Exynos modems), as notes for our own code; never publish translated code; nothing electrical from it without a second source.
