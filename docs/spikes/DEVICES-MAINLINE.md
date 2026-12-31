# Devices: preparation (2026-12-27) and first starts (2026-12-28)

The J7 has run since 2026-12-28 (section 1.0); the other boards were not touched. Order (owner, 2026-12-27): **Galaxy J7 2016 first**, then Redmi Note 8, then
Raspberry Pi 5 (not found at the moment).

## 0. Common parts

- One userspace: the arm64 ROM with 16 KB page support (one image runs on 4 and 16 KB kernels) and Mesa 26.3.3 (llvmpipe software
  drawing; v3d and panfrost built, never run). It lives in RAM only. No script or init file mounts or writes a storage device;
  `/data` is a tmpfs, so everything on it is gone after a restart.
- Start script on each board (`scripts/a64/devices/rootfs/`): picks the DRM card that has a display (`devsetup.sh`), uses the GPU
  driver if one came up and else software drawing and says so, sets up adb over USB (`gadget.sh`: configfs + FunctionFS, or Samsung's
  old `android_usb`), never suspends.
- Phones whose boot partition is too small for the whole system start in **two stages**: a 0.8 MB ramdisk (busybox + adbd) comes up,
  the Mac pushes the system (86 MB) over USB into RAM, stage 1 hands over to it.
- adb serials are our own (`unimalade-j7`, `unimalade-ginkgo`, `unimalade-pi5`): every command names its device.

Rebuild (containers only):
```
VM=-pi A64_SUB=p16 A64_PAGE16=1 A64_GFX=1 A=/work/gfx/rom OUT_DIR=/work/gfx/rom-out sh scripts/a64/rom/build.sh
VM=-pi BASE=/work/p16/gfx/rom-out OUT=/work/p16/gfx/out GFX_DRIVER=llvmpipe scripts/a64/gfx/image.sh
docker build -t jbr-a64-devtools scripts/a64/devices
scripts/a64/devices/mkimage.sh j7 ginkgo pi5           # artifacts/devices/<dev>/{rootfs,stage1}.cpio.gz
scripts/a64/devices/j7-kernel.sh && scripts/a64/devices/j7-boot.sh
scripts/a64/devices/ginkgo-boot.sh
scripts/a64/devices/pi-kernel.sh && scripts/a64/devices/pi5-boot.sh
```
`j7-boot.sh`, `ginkgo-boot.sh` and `pi5-boot.sh` need the clones listed under "Sources" in `artifacts/devices/src/`.

## 1. Galaxy J7 2016 (SM-J710FQ, `j7xelte`)

Owner's facts: TWRP is the recovery, a custom ROM is installed, nothing on the phone matters, SYSTEM, DATA, CACHE and BOOT may be wiped.

### 1.0 On the real phone (2026-12-28): it runs

SM-J710FQ, bootloader J710FQXXU3CSG1. **The phone now starts our system by itself** (3.18.140 ZephyrKernel, system on `SYSTEM`, `/data` on
`USERDATA`): home 88 s after the kernel start, 30 s of that waiting for a host. Owner confirmed panel, touch and keys.

| what | measured |
|---|---|
| stage 1 on adb | 19 s after a reboot from TWRP |
| pushed system, boot image compile / home after zygote | 28 s / 25 s |
| RAM used at home | 0.33 of 1.82 GB; `/data` 10.9 GB free |
| cores | 8 under load, 4 idle (Samsung's hotplug, min/max 4/8), 1.59 GHz |
| heat, software drawing | SoC zone 59 C under 8 busy loops, battery 29 to 30 C |
| battery | charging under our system (37 % to 95 % in about 75 min) |
| corpus, first 40 (`corpus-run-device.py`) | 33 clean (arm64 VM: 31), none worse than in the VM |

**The first start failed for one reason:** stage 1 wrote noise to `/dev/fb0` with `dd`, which hung on DECON, so neither the USB gadget nor
the panel was ever set up (the Mac saw a gadget without a configuration).

**Faults found and fixed** (all in `scripts/a64/devices/`):
- `echo` into Samsung's `android_usb` keeps the newline: the serial was `unimalade-j7\n`. `printf`.
- DECON: the first unblank answers EBUSY ("init state"): power down, then unblank, as TWRP does.
- DECON: after a 32 bpp mode set it scans out red first but reports red at bit 16 (blue shows yellow). `jbrtool fb ... order` asks for
  24 bpp after SurfaceFlinger started, which gives XRGB8888.
- init refused the start script (`console`, and `console=ram` cannot be opened).
- Power key: `system_server` crashed. `libsuspend` 4.2.2 counts itself set up when all back ends fail (here: `/sys/power/*` owned by
  root) and then calls through NULL. `devsetup.sh` chowns the files. **The bug in libsuspend is not patched** (also on other a64 targets).

**The way back, proven on the phone** (`jbrtool`: static, reboots with the reason `recovery`; S-Boot: `INFORM3 = 12345674`, mode 4):
stage 1 returns to TWRP after 90 s without a host and without a stored system, at once on `/tmp/recovery`; the system 20 minutes after the
hand-over unless home is reached; `adb -s unimalade-j7 shell /sbin/jbrtool recovery` from Android (24 s). Stage 1 logs to `CACHE`
(`/cache/stage1.log`).

**A kernel hang is covered too (2026-12-28, later).** The kernel has the watchdog driver (`s3c2410`, DT `watchdog@10170000`) but
nothing starts it. `jbrtool dog 30` (stage 1, j7 only) starts `/dev/watchdog0` and feeds it every 5 s; it ignores `SIGTERM`, so it
lives on into Android. Stage 1 writes `/cache/unimalade-starting`, `test.sh` removes it at home; a start that finds it removes it
and goes to TWRP (once). Proven on the phone: (a) feeder stopped with `kill -STOP` in Android: USB gone after 31 s, back 17 s
later, normal boot, no key (`shots/75-watchdog.txt`; `/proc/reset_reason` RPON before, DPON after); (b) mark present + feeder
stopped: in TWRP 61 s later. In QEMU (`test-qemu.sh stored`): mark cleared at home, a marked start goes to recovery.
Not covered: a hang before stage 1 runs (about 3 s): a new kernel that dies there still loops. Side effect: a start cut off by
hand (power, reboot before home) costs one visit to TWRP.
S-Boot reboots normally after a watchdog reset at this phone's debug level (LOW); no upload-mode screen.

**Install:** TWRP, `start.sh j7 flash 318` (BOOT), then `start.sh j7 install` (SYSTEM). A host that answers within 30 s can still push
another system (`start.sh j7 system`, `/data` then in RAM). The stored system is unpacked into RAM at every start.

**The new app set (`apps-small`, 284 MB stored, 450 MB unpacked; 2026-12-28):** home 91 to 111 s after reboot, 44 packages, 0.97 GB
available at home. Opened: Gallery (album thumbnails of pushed pictures), Music, Settings, Calculator, Clock, Downloads, Sound
recorder, Email, F-Droid, Aurora Store, microG settings (`shots/76-home.png`, `shots/r2-apps/`). People and Calendar open
microG's sign-in, which crashes without a web view.
**Found and fixed: Java shell tools span for ever on a full phone** (`am`, `input` at 100 % of a core, the screen stopped
answering Home): the kernel's default overcommit heuristic refuses ART's large reservation when memory is short, and ART then
walks the space below 4 GB page by page (`art::MemMap::MapAnonymous`). `devsetup.sh` now sets `vm.overcommit_memory=1` and
768 MB of lz4 zram. After it: ten apps in 52 s, no stuck process.
shortcut: ART's loop itself is not fixed; the VM and PC images do not set this yet.

**State left 2026-12-28 about 11:25:** BOOT = `unimalade-j7-318.img` (new stage 1, kernel and DT unchanged; the one before is
`unimalade-j7-318-prev.img`), system `apps-small` on `SYSTEM`, `/data` on `USERDATA`, TWRP untouched. Drivers below are **not**
in the image: they were tried from `/data/local/tmp` and RAM.

### 1.0.1 Drivers on 3.18 (tried on the running phone, not in the image)
Files of <https://github.com/Exynos7870-Revived-Beta>, under `artifacts/devices/src/exynos-vendor/` (git-ignored):
`android_vendor_samsung_universal7870-common` `02108c10c874` (`vendor/lib64/egl/libGLES_mali.so`, 30,808,400 bytes);
`android_vendor_samsung_j7xelte` `db91c5c2558d` (`vendor/etc/wifi/`, about 1.5 MB; `vendor/firmware/*.hcd`, 115 KB);
`android_device_samsung_j7xelte` lineage-19.1 (`configs/audio/mixer_paths_rev03.xml`, 102,569 bytes). Read for the watchdog, from
`android_kernel_samsung_exynos7870` `1445628cbd09` (about 140 KB, `artifacts/devices/src/j7-wdt/`): `s3c2410_wdt.c`, `exynos7870.dtsi`,
`exynos-reboot.c`, `watchdog.c`, `sec_debug.c`, `sec_debug_reset_reason.c`.

| part | state | what is missing |
|---|---|---|
| GPU | **draws off-screen**: `GL_RENDERER Mali-T830`, `OpenGL ES 3.2 v1.r28p0-01rel0`, 720x1280 shaded triangle 2.2 ms/frame, pixel correct (`devices/mali/glprobe.c`, `build.sh`). User r28p0 on kernel r29p0 (the project's pair; it ships no r29 library) | the screen: a gralloc whose buffer handle the blob knows (the blob checks it). The project builds it from `android_hardware_samsung_slsi-linaro_graphics`: port that to our gralloc HAL, then `egl.cfg` |
| Wi-Fi | **scan works**: firmware 7.119.13 loads (chip bcm4343S), `wpa_supplicant` (nl80211, now built for arm64) lists 17 networks, all 2.4 GHz (`shots/78-wifi-scan.txt`). Files: `/vendor/etc/wifi/bcmdhd_sta.bin_3s`, `nvram.txt_3s` | none joined; in the framework: files in the image, `netd`, `dhcpcd`, init services |
| sound | `tinyplay` runs, DMA pointer advances (`shots/79-audio.txt`). The route was **not** set then: this `tinymix` takes numbers only and every name went to control 0 | an audio HAL: the project's source `universal7870-common/audio/` (Android 11 HAL API: needs porting to 4.2.2's) |
| Bluetooth | not tried. Kernel has `rfkill` `bcm43xx` and `ttySAC`; firmware `.hcd` fetched | the project's Bluetooth parts are 32-bit and HIDL: useless here. Build bluedroid and Broadcom `libbt` (AOSP `hardware/broadcom/libbt`) for arm64 |

Bridges the GPU library needed (both in the repository): the web view's newer linker and libc (`webview/build-bionic.sh`: packed
relocations) with one more fix in `patch-bionic-a64.py` (relative relocations used the load address, not the load bias; the blob
starts at 0x26d000), and `devices/mali/shim.c` (a `libnativewindow.so` with five failing `AHardwareBuffer` calls and seven
`__*_chk` functions).

**Mainline 7.4 (image B) also runs:** home on the panel (seen by the owner) 107 s after the kernel start, stored system, eMMC, simpledrm,
Panfrost probed (mali-t830, 343 MHz) and chosen by `devsetup.sh`; screenshot and logs `artifacts/devices/j7/shots/74-*`.
- **No adb over USB** (gadget bound, the Mac never saw it); probably the missing MUIC driver. **No battery reading** ("!").
- **Not shown that Panfrost drew** (no `GL_RENDERER` line left in the log); SurfaceFlinger logs `failed waiting for fence: -25` all the time.
- **7.4 is not started while nobody can press keys:** its device tree has no watchdog node, a hang would stay.

**Next on 7.4** (superseded by 1.0.3; kernel and `unimalade-j7.img` rebuilt 07:49 with items 1 and 3's driver, **not started**; the pair that ran is
`kernel/Image.ran`, `exynos7870-j7xelte.dtb.ran`, `unimalade-j7-74-ran.img`; battery node never run):
1. Battery: `j7-74-dt.patch` (fuel gauge `0x3b` on `i2c0`, `i2c4` opened) + `BATTERY_S2MU005`; applied by `j7-kernel.sh` to a copy of the dts.
2. USB: 7.4 has the S2MU005 MUIC **binding but no driver** (so no charger driver either). First read the MUIC's registers through
   `/dev/i2c-*` (chip `0x3d`) on 7.4 and on 3.18 and compare; then set the USB path from stage 1 or port the 3.18 `muic-s2mu005`.
3. Wi-Fi: `BRCMFMAC` is in the fragment. Firmware: `bcmdhd_sta.bin` and `nvram.txt` of `Exynos7870-Revived-Beta/android_vendor_samsung_j7xelte`
   (`lineage-19.1`, commit db91c5c2558d5af35c9e2e781d862d0288cbe178, `proprietary/vendor/etc/wifi/`), as `brcm/brcmfmac43430a1-sdio.bin`
   and `.txt`, in stage 1 and the system. Not fetched yet; which variant (`_3s` or not) this board needs is not checked.
4. Panfrost: proof that it draws (`dumpsys SurfaceFlinger` is now saved to CACHE), and the `failed waiting for fence: -25` errors.
5. Before unattended 7.4 starts: a watchdog node in the device tree and a proven return after a hang and after an early panic.
6. Panel: 3.18 drives an `ea8061s` (lcdtype SDC 41 00 42); 7.4 only keeps the boot loader's picture (simpledrm). Not compared.

To port for 7.4, no driver yet: sound, modem, sensors, camera, Bluetooth.
Blobs: never from this phone's `VENDOR` partition (another phone's port), only from the Exynos project; never into the repository.

**Open:** screen off leaves the panel powered (black, not blanked); modem, sensors, camera; suspend (held off by a wake lock); drivers: 1.0.1.

### 1.0.2 The running system (2026-12-28, afternoon)

The J7 now runs from storage, draws with the Mali and shows networks in Settings. Image: the web view set (`/work/apps/wv-out`).

| what | before (RAM, software) | now |
|---|---|---|
| `adb reboot` to home | 108 s (two starts) | **64 s** (30 s of it waits for a host) |
| `MemAvailable`, 60 s after home | 611 MB (small set) | **1158 MB** (web set) |
| `Shmem` / used on `/` | 542 MB / 505 MB | 4 MB / 3 MB |
| home, frame interval while swiping (median / mean) | 49.7 / 56.6 ms | **33.3 / 35.9 ms** |
| Settings scrolling (median / mean) | 49.7 / 66.1 ms | **16.7 / 27.6 ms** |

Frame times: `dumpsys SurfaceFlinger --latency` of the window during 6 swipes (`input swipe`).

**Storage.** `devices/mkext4.sh` turns `rootfs.cpio.gz` + the compiled boot image into an ext4 image (1.38 GB of 3000 MiB);
`scripts/device/j7-install-system.sh system.ext4` writes it to `SYSTEM` from TWRP and reads it back. Stage 1 mounts it read-only,
copies the few files beside `/system` into a tmpfs and bind-mounts `/system`. Ways back, in order: the tree is unusable: the
packed `unimalade/rootfs.cpio.gz` on the same partition is unpacked into RAM, as before; a pushed system still works; the mark on
`CACHE` and the watchdog are unchanged. The boot image is compiled once on a device and copied (`artifacts/devices/j7/bootimg`,
with the checksums of its jars; `mkext4.sh` refuses other jars): a plain container has no ashmem for `dex2oat`.

**GPU.** `GL_RENDERER Mali-T830`, `OpenGL ES-CM 1.1 v1.r28p0`; SurfaceFlinger, apps (hwui) and the web view. Screen and
framebuffer: `shots/80-mali-screencap.png`, `shots/80-mali-fb0.png` (`jbrtool fb DEV read`: the shown page, red at bit 16).
- `devices/mali/gralloc_exynos.c`: our own small gralloc, not a port of Samsung's: ION buffers, Samsung's `private_handle_t`
  layout (the library checks it), and `post` **copies** the finished frame into fb0 (no dma-buf export on DECON).
  shortcut: one CPU copy a frame; DECON window config would be zero copy (probably the rest of the home screen's 33 ms: not measured).
- `patches/gfx-mali.patch`: libgui answers what the library (Android 11) asks of a window (queries 10 to 13, perform 30);
  libEGL gives out small numbers for its 64-bit `EGLConfig` pointers (Java keeps them in an `int`); SurfaceFlinger takes the
  config with the framebuffer's channel order first. Also: the newer linker, `ro.zygote.disable_gl_preload=true`.
- Switch: `touch /data/jbr-gfx-soft` (or `gfx=soft` in `jbr.conf`), then reboot. By itself: a start with the GPU that shows no
  home screen within 240 s goes on in software in the same start and stays there (`/data/jbr-gfx-trying`; remove it to try
  again; logs `mali-logcat.log` on `CACHE`). Test of that: `touch /data/jbr-gfx-break`.
- `devices/mali/winprobe.c`: logs every call the library makes on a window (how the missing answers were found).
- Not checked: video, camera preview, games (ES 2/3 apps), long runs, heat.

**Wi-Fi.** Settings lists networks (`shots/81-wifi-settings.png`; it shows neighbours' names, stays in `artifacts/`). In the
image: firmware at `/vendor/etc/wifi/` (the driver asks there, not at the kernel config's `/etc/wifi/`), `wpa_supplicant`,
`netd`, `dhcpcd`, their services. **Nothing was joined**, so DHCP, DNS and data are not tested. (Fixed, see 1.0.3:) `netd` had no `iptables`
(external/iptables does not build against the 5.1 headers: `__aligned_u64`, `struct xt_error_target`), so `system_server`
logs "BOOT FAILURE making Network Managment / Connectivity Service ready" and goes on: no firewall, no data-use counting.

**QEMU** (`test-qemu.sh tree j7 <3.18 arm64 Image>`): stage 1 takes the tree, `/system` is ext4 read-only, `/data` on
`USERDATA`, zygote and `system_server` start. **Home is not reached there**: that 3.18 kernel cannot enforce "no INTERNET
permission" and zygote then refuses such apps (`patches/net-permission.patch`); the test's mark steps did not run. On the phone
home is reached.

**Sound.** (Updated in 1.0.3.) MediaServer opens the card through `audio.primary.default` (the PC's tinyalsa HAL, `rom/tree/jbr-a64/audio`, 48 kHz)
and the DMA pointer moves while the Music preview plays (`hw_ptr` 0, 8192 ... 37888). The route comes from
`devices/rootfs/j7-audio.route` (speaker volume 1 of 15), applied by the HAL when it opens the card. **Nobody heard it.** Open:
the route stays on after playback (amplifier powered), no headphone / earpiece / microphone, no jack switching; volume keys act on
the samples only. The earlier "30 controls set" was wrong: this `tinymix` takes numbers only.

**State left (2026-12-28, about 13:30).** `BOOT` = `unimalade-j7-318.img` (stage 1 of this section; the one before:
`unimalade-j7-318-ram.img`), `SYSTEM` = `system.ext4`, `/data` on `USERDATA`, TWRP untouched. Back to TWRP:
`adb -s unimalade-j7 shell /sbin/jbrtool recovery`.

**Rebuild:**
```
scripts/a64/devices/mali/build.sh          # gralloc, shim, linker into artifacts/devices/j7/mali
# libgui, libEGL, libsurfaceflinger, audio HAL: rom/inner-build.sh on the apps tree with A64_GFX=1 (setup.sh applies
# gfx-mali.patch); copied to artifacts/devices/j7/{mali,audio}. Wi-Fi: firmware and wpa_supplicant in artifacts/devices/j7/wifi
BASE=/work/apps/wv-out/initrd-rom.gz scripts/a64/devices/mkimage.sh j7
scripts/a64/devices/mkext4.sh artifacts/devices/j7/{rootfs.cpio.gz,bootimg,system.ext4}
scripts/device/j7-install-system.sh        # TWRP
```
Downloads of this round (git-ignored, `artifacts/devices/src/exynos-graphics/`, branch `lineage-19.1`):
`android_hardware_samsung_slsi-linaro_{graphics (46a2b18, 7.6 MB), exynos (1c210e8, 128 MB), exynos5 (dd2f911, 0.6 MB),
config}` of <https://github.com/Exynos7870-Revived-Beta>; Debian's `e2fsprogs` in the `jbr-a64-devtools` image.


### 1.0.3 Apps, firewall, sound, Bluetooth; 7.4 prepared (2026-12-28, evening)

All of this is in the system on `SYSTEM` now (`BOOT` unchanged: `unimalade-j7-318.img`). Home with the Mali 25 s after zygote.

| what | result | proof / limit |
|---|---|---|
| Java heap | `heapgrowthlimit` 64m → 128m (j7 only): Lexica, movieflix open | `corpus/run-device-j7-x1.json` to `x3`, 6 of 7 clean in each |
| psyjournal | **still OutOfMemory**: a 3826x3383 picture in `drawable/` (= mdpi) is doubled at 320 dpi, 207 MB at once. Android 8+ keeps pixels outside the Java heap, 4.2.2 does not | not fixed |
| kdeconnect, pahoehoe, beacon.locator, bootboi | clean in three runs each on this phone: flaky. kdeconnect's crash is a real race (`NsdManager`), fixed in `aosp-art` (**not built yet**) | `mdnsd` now runs (netd starts it) |
| iptables, ip6tables | build for arm64 (`patches/iptables-a64.patch`); the `bw_`/`fw_` chains exist, no "BOOT FAILURE" lines | no traffic: nothing joined |
| data counting | `/proc/net/xt_qtaguid` owners as AOSP's `init.rc` (`devsetup.sh`) | `setKernelCountSet` errors gone |
| sound | route file has a third field "value when stopped"; `SPK SPK On` 1 while playing, 0 after standby (read with `tinymix`) | **nobody heard it**; headphone, earpiece, microphone still missing |
| Bluetooth | Settings turns it on and off, firmware `4343A0` patch loads, scan starts and stops | paired with nothing; the list of found devices was not checked by name; the address is a generated `22:22:...` one (the factory one is in EFS, not read); audio over Bluetooth not tried; the inquiry did not end by itself within 28 s in one try |

Trap found on the way: `jbr-a64/audio`'s module is `audio.primary.jbrqemu`; the target `audio.primary.default` is AOSP's silent stub
(an image with it shows a running track and a closed sound card).

**Bluetooth parts.** `A64_BT=j7 scripts/a64/rom/inner-build.sh` (apps tree) builds `bluetooth.default.so`, `libbt-hci`, `libbt-utils`,
`libbt-vendor`, `libbluetooth_jni`; also `libpower.so`. `patches/bt-a64.patch`: `UINT32` was `unsigned long` (8 bytes on LP64),
pointers in log arguments and timer parameters, `-Werror`, a board config file, and `libbt` not switching the chip on because
`ro.kernel.qemu=1`. Board files: `rom/tree/jbr-a64/bt/j7/` (UART `ttySAC0`). The app is the 32-bit build's `Bluetooth.apk`.
Firmware `.hcd` must start with the chip's name (`mkimage.sh` drops the `bcm`). Copy into `artifacts/devices/j7/bt/`.
`ro.kernel.qemu` **must stay 1**: without it the start waits for ever for `vold` (cause not looked for). So `SystemServer` now also
starts Bluetooth on `ro.jbr.bluetooth=1`. Until the next framework build the image takes `bt/services.jar` (the old jar with the new
`SystemServer` merged in). `services.jar` is on this image's boot class path, so the boot image was compiled again
(`bootimg/`, `jars.sha256`): delete `bt/services.jar` and compile the boot image again after the next framework build.

**netd parts.** `iptables`, `ip6tables`, `mdnsd` from the apps tree (goals added with `A64_BT`) in `artifacts/devices/j7/net/`.

#### Mainline 7.4, next start (built, **not started**)

`artifacts/devices/j7/unimalade-j7.img` (24.6 MB; the earlier 07:49 build is `unimalade-j7-0749.img`), built with `EXP=1 scripts/a64/devices/j7-boot.sh`:
a test start that saves logs to `CACHE` and returns to TWRP by itself, so it needs no USB and no keys when it goes well.

| in it | tested |
|---|---|
| battery patch, `brcmfmac` | built only |
| watchdog node `10170000` (`j7-74-dt.patch`), driver `s3c2410` | built only: **not known whether it resets this board** |
| Wi-Fi firmware behind stage 1 (`brcmfmac43430a0`/`a1`, the vendor's `bcmdhd_sta.bin_3s` and `nvram.txt_3s`) | built only; `brcmfmac` may refuse the vendor's `bcmdhd` firmware |
| stage 1 writes `muic-regs.txt` (registers of chip `0x3d`, `jbrtool i2c`) and `stage1-dmesg.log` to `CACHE` | built only; 3.18's values for comparison: `artifacts/devices/j7/muic-regs-318.txt` |
| USB gadget with adb (dwc3 + configfs), Panfrost | as before: adb **not seen** on the phone; no MUIC driver |
| system | the same ext4 tree on `SYSTEM` |

QEMU: `test-qemu.sh simplefb j7 kernel/Image` reaches home. `tree j7 kernel/Image` gets to "the system runs from SYSTEM", `/data`
on `USERDATA` and the start of Android, **not home**: this kernel has no virtual framebuffer, so that test has no display.

Start (owner at the phone, charged):
```
adb -s unimalade-j7 shell /sbin/jbrtool recovery              # from the running 3.18 system to TWRP
sh scripts/device/j7-write-boot.sh artifacts/devices/j7/unimalade-j7.img
# in TWRP: Reboot > System. Wait up to 8 minutes; the phone should come back to TWRP by itself.
adb shell 'mount /cache; ls /cache'                           # TWRP; pull system-logcat.log system-dmesg.log screen.png
                                                              # surfaceflinger.txt muic-regs.txt stage1*.log
```
Way back (do this after every 7.4 try; "Reboot > System" would start 7.4 again):
```
sh scripts/device/j7-write-boot.sh artifacts/devices/j7/unimalade-j7-318.img
```
If it does not come back to TWRP: hold Volume Down + Power until dark, then at once Volume Up + Home + Power (TWRP), then the
line above. A kernel that dies before stage 1 is not caught by anything and may loop: the same keys. For a normal start (with adb,
no return to TWRP) build without `EXP=1`.


### 1.0.4 Wi-Fi dialog crash fixed; crash reports; play-testing (2026-12-28, night)

**Crash.** Tapping a network killed Settings (`SIGSEGV`, `0x7f0f0045`). Not Mali, not the dialog: a 64-bit bug in resource
lookup. `utils/Errors.h` wrote `BAD_TYPE` as `0x80000001`, which is positive on LP64, so `ResTable::getEntry()`'s error was
read as an offset (`docs/BUILD-LOG.md`, row of this date; `scripts/a64/rom/hand-native.py`). Proof on the J7 with the new
`libandroidfw.so`: the dialog opened 10 times over 9 networks in one Settings process, dummy text typed and shown, rotated,
Cancel; no crash line. Nothing was joined. One `getEntry failing ... entryIndex 129` warning stays (a split package has fewer
entries; the lookup now goes on, as on 32 bit).

**Crash reports.** `/system/bin/debuggerd` (`scripts/a64/devices/crashd.c`): `/data/tombstones/tombstone_00..09` and tag
`DEBUG` in the log: registers, frame-pointer backtrace with symbols, code addresses on the stack, maps. Libraries on the
image are stripped, so static functions show as offsets (match them in `symbols/` of the build tree).

**Play-testing** (`scripts/phone_ops.py` refuses in code: resets, erasing, Wi-Fi/Bluetooth joining, accounts, calls, texts,
screen lock, USB debugging, date, language, uninstall, any switch or confirming button in Settings; `phone_ops.py selftest`):
```
python3 scripts/play-walk.py --serial unimalade-j7            # random walk, no model: every Settings page and launcher app
scripts/local-llm.sh play "open every menu of the Calendar" 20   # the local model drives (JBR_SERIAL picks the phone)
```
Findings (log, screen text, steps, tombstone): `artifacts/logs/play/` (git-ignored: screen text has neighbours' network names).
It does not see pictures: a wrong or empty drawing is not found.

**Found by the walk** (two runs over 27 Settings pages and the launcher apps, then a 44-step session of the local model: no finding):

| where | what | state on the J7 |
|---|---|---|
| Wi-Fi network tap | `libandroidfw` crash (above) | fixed, proven |
| Settings > Storage | NPE: unmount row missing for a fixed volume; then NPE on a folder that was not measured | fixed, opens |
| Wireless > Mobile networks | `ActivityNotFoundException`: no phone app | fixed: row hidden |
| Settings > Security | `AssertionError: 5`: no `keystore` daemon on arm64 | fixed: built (`keystore`, `keystore.default.so`), service added |
| Language > Add a language | `UnsupportedOperationException` (our `JbrLanguages`) | fixed, list opens (nothing picked) |
| About > Status | `PhoneFactory` without a phone app | fixed, opens |
| Legal > Open source licenses | no web view in a system-uid process (`libwebcore` not there) | no crash now; **the text is still not shown** |
| `am`/`input`/`uiautomator` from the shell | ART dies at start, about 5 of 2000 starts: `InstallImplicitProtection` SIGSEGV, or bionic "No [stack] line" (kernel 3.18) | **open** |

**On the phone now:** `SYSTEM` patched in place (`mount -o remount,rw /system`; it refuses to go back to `ro`, a reboot does):
`libandroidfw.so`, `libkeystore_client.so`, `hw/keystore.default.so`, `bin/keystore`, `bin/debuggerd`, `app/Settings.apk`, two
services in `/init.rc`. Originals: `artifacts/devices/j7/fixlib-orig/`. The same files are in `artifacts/devices/j7/fixlib/`,
which `mkimage.sh` lays over the base image (delete after the next base build). Built in `/work/wififix/out` (symbols for
tombstones) with `M4=m4-wififix`. **Not yet rebuilt:** other libraries that include `Errors.h` (`libandroid_runtime`,
`libbinder`, ...) and `libnbaio`; a full build takes them (new `A` and `OUT_DIR`).

### 1.0.5 Real keys, the missing apps (2026-12-28, later)

**Keys.** `sec_touchkey` (BACK 158, recents 254) has a key layout (`devices/rootfs/j7-touchkey.kl`, both `VIRTUAL`, so the
ROM's own vibration applies), `qemu.hw.mainkeys=1` (no navigation bar), and `ro.jbr.nomenukey=1`: apps keep the overflow
button, holding recents sends Menu, a short press opens SystemUI's recents. Both behaviours are off without the property
(the GT-I8200 is unchanged). Proof with `sendevent` on the real key device: screenshots of Calculator (three dots, its menu
after a long press), `RecentsActivity` after a short press. Key lights: our small `lights.jbrj7` HAL (buttons only); the
framework sets them to 255 on a key press and to 0 after 5 s (`dumpsys power`). `devsetup.sh` gives `system` the light and
the vibrator file. **Nobody saw the light or felt the vibration.** No owner switch for the navigation bar: the ROM has none.

**Apps added:** BackupRestoreConfirmation, SharedStorageBackup, Development (Dev Tools), SpeechRecorder, VpnDialogs,
MusicFX (with the four effect libraries), PicoTts (with `libttspico`, `libttscompat`). APKs from the 32-bit build (mdpi
only) except PicoTts's classes. Opened on the phone without a crash: SpeechRecorder, Dev Tools and seven of its pages,
MusicFX's picker, Text-to-speech settings; VpnDialogs and the backup screens have no way in without a caller and were not
opened. Dev Tools' entry "Google Login Service" crashes (class missing in AOSP's own sources, not fixed). Effects: all
create and answer on the output mix, Equalizer has 5 bands and 10 presets. Pico: 115,712 bytes of speech from one
sentence, three times, then shutdown (into memory: **nothing was played or heard**); "Listen to an example" says nothing
when the phone's language has no Pico voice.

**64-bit faults fixed for this** (`docs/BUILD-LOG.md`): Pico (two memory overwrites, a handle in an `int`), the LVM effect
library (`long` as its "32-bit word", and a `size_t*` over a 4-byte field).

**Left out, with the reason:**
| app | reason |
|---|---|
| Phone, Mms, VoiceDialer, BCR | need a modem (calls, texts, call recording) |
| WAPPushManager, DrmProvider | only receive WAP push messages (DrmProvider: DRM rights sent that way); no `drmserver` either |
| JbrFm | FM radio |
| LiveWallpapers, Galaxy4, HoloSpiral, MagicSmoke, NoiseField, PhaseBeam, VisualizationWallpapers | RenderScript. 4.2.2's LLVM has no AArch64 back end, so `librs`/`libbcc` cannot compile on the phone. It would take LLVM and RenderScript of a later Android (5.x): a project of its own |
| VideoEditor | its JNI keeps a pointer in an `int` and its native libraries were never built for arm64 |
| Camera | the app is in Gallery2; the camera needs Samsung's Android 11 HAL blobs. None here |

**Trap (cost one unplanned visit to TWRP).** `/system` is read-only at a start and the boot image is stored in it. A changed
boot class path jar **must be compiled on the running system** (`artifacts/scratch/a64/j7-apps/jar/put.sh`); else
`test.sh` ends without HOME, and stage 1's 20-minute guard reboots to TWRP and leaves `/cache/unimalade-starting` (remove it
there, then reboot) and `/data/jbr-gfx-trying` (software drawing until removed).

**State left:** `SYSTEM` patched in place (originals in `artifacts/devices/j7/fixlib-orig/`, new files in `fixlib/`, which
`mkimage.sh` lays over the base image; the boot image and `jars.sha256` in `bootimg/` are of these jars). `BOOT` unchanged.
The boot class jars were made from the previous build's classes plus only today's changed ones
(`j7-apps/jar/merge.sh`); **the next full build (`rom/java.sh`, `build.sh`) makes them from `aosp-art`: not done.**

**Open: the last restart was not seen.** After the last jar change (framework and services, tried with a framework restart
only) an `adb reboot` at about 20:57 was meant as the cold-start check. The phone did not appear on USB again in 24 minutes:
not Android, not stage 1 (which shows at about 15 s and is unchanged), not TWRP. Cable out, phone off, or stuck before
stage 1: not known. If it is stuck: Volume Down + Power until dark, then Volume Up + Home + Power (TWRP),
`rm /cache/unimalade-starting`, Reboot > System; if it then ends in TWRP again, read `/cache/stage1.log`.

### 1.0.6 The "failed cold start" of 2026-12-28: charger mode (2026-12-30)

**Cause.** The `adb reboot` at 20:57 was fine: `/data/system/dropbox` has `SYSTEM_BOOT` 17:55 UTC (the Mac just did not see the
phone; why is not known). The mark came from a later start (21:49 local): the phone was **powered off with the cable in**, so
S-Boot started our `BOOT` in charger mode. That kernel log (`stage1.log`) says `sec_bat_is_lpm_check: Low power charging mode: 1`
(the good one does not). `init` then runs only `on charger` (C63), and the J7 image had no such section: no Android, no adb,
mark left on `CACHE` until stage 1's 20-minute guard. The power off itself also killed `system_server`
(`MountService.doUnmountVolume`: NPE because there is no `vold`), fixed in `NativeDaemonConnectorException`.

**Fix.** `devices/rootfs/charger.sh`, added by `mkimage.sh j7` as the `charger` service: stops stage 1's guard, removes the
mark, screen off; Power key restarts into Android, cable out powers off; log `/cache/charger.log`. shortcut: no battery
picture. `BOOT` unchanged. Test without keys: `touch /cache/unimalade-charger-test` (CACHE mounted), `adb reboot -p`.

**Proof** (on the phone, patched in place on `SYSTEM`): `adb reboot` to home 77 s and 76 s; `reboot -p` with the cable in:
charger log "Power key: restart" (the key press sent by `sendevent`), home after 122 s. Not tried: a real finger on the Power
key in charger mode, cable out.

### 1.0.7 One full build again; checks; the `am`/`input` crash (2026-12-30)

**Build** from the current `aosp-art`, nothing patched in place any more:
```
# diags.json holds line numbers: rescan the units changed since m4-slow (syntax.py in jbr-spdf-ndk), merge, then
DIAGS=<merged.json> M4=m4-j7full sh scripts/a64/rom/java.sh
N=o32b J=2 sh scripts/a64/rom/apps-apks.sh             # new overlay: the old upper layer would hide newer 32-bit files
A=/work/j7full/rom OUT_DIR=/work/j7full/rom-out M4=m4-j7full A64_GFX=1 A64_WEBVIEW=1 A64_BT=j7 J=4 sh scripts/a64/rom/build.sh
BASE=/work/j7full/rom-out OUT=/work/j7full/gfx-out GFX_DRIVER=llvmpipe sh scripts/a64/gfx/image.sh
IN=/work/j7full/gfx-out OUT=/work/j7full/wv-out sh scripts/a64/webview/image.sh
# copy libgui/libEGL/libsurfaceflinger, the audio HAL, bluetooth, netd tools and wpa_supplicant of this build into
# artifacts/devices/j7/{mali,audio,bt,net,wifi}
BASE=/work/j7full/wv-out/initrd-rom.gz sh scripts/a64/devices/mkimage.sh j7
sh scripts/a64/devices/start.sh j7 system              # into RAM; compiles the boot image; pull it and jars.sha256 (mkext4.sh)
sh scripts/a64/devices/mkext4.sh artifacts/devices/j7/{rootfs.cpio.gz,bootimg,system.ext4}
sh scripts/device/j7-install-system.sh                 # TWRP
```
`bt/services.jar` is deleted, `fixlib/` moved to `before-full/`. **Way back:** `j7-install-system.sh
artifacts/devices/j7/before-full/system-phone.ext4` (read from the phone before the install, with all hand patches).

**Checked on the phone:** `adb reboot` to home 80 s (first, apps compile), 75 s, 75 s; Mali-T830 draws; `MemAvailable` 991 MiB.
Wi-Fi: connected to the owner's network, list opens, a tap opens the password dialog (cancelled); ping by IP; F-Droid shows its
catalogue. Ringtone: DMA runs, amplifier on while playing and off after (nobody heard it). Bluetooth off, on, off. Cromite opens
its first-run page (not accepted for the owner). `play-walk.py` 30 minutes: see below. Its deny list now has
accept/agree/continue/consent (it must not accept terms).

**After the walk (final image).** 37 targets, four findings, all the same `app_process` crash below (the walk's own `input` /
`uiautomator`); no app crashed. Sound: **the owner heard it** (confirmed by ear). Found afterwards: `netd` spun at the
data-usage alert and flooded the log (`netd` 12 %, log daemon 11 % CPU); fixed (NETLINK-SPIN, docs/04), rebuilt, reinstalled; 10 MB over Wi-Fi then gave
one line, `short QLOG message (168 < 192)`: the kernel's alert is 24 bytes shorter than userspace expects, so **data-usage
alerts are not delivered** (open). Final image: `adb reboot` to home **80 s, 76 s, 75 s**. Stored safely:
`artifacts/devices/j7/good-318/` (`system.ext4`, `unimalade-j7-318.img`, stage 1, boot image, checksums).

**The `am`/`input` crash (cause found, not fixed).** `SIGSEGV` in `art::Thread::InstallImplicitProtection`: it reads every page
of the 8 MB main stack downwards. In the tombstone a `[heap]` mapping ends exactly 1 MB below `[stack]`: the kernel's stack
guard gap, so the stack cannot grow further and the read faults. The 3.18 arm64 kernel randomises `brk` in a 1 GB window above
the program, and on a 39-bit address space that window reaches the stack. So it hits any program that starts ART by itself
(`app_process` tools, `dex2oat`, zygote once at boot), **not apps** (they are forked from zygote and inherit its stack).
Likely the bionic "No [stack] line" abort is related (not shown). Fix candidate: in `Thread::InitStackHwm`, for the main thread
raise `stack_begin` to (end of the mapping below `[stack]`) + 1 MB; needs a libart build.

### 1.0.8 Mainline 7.4, one test with the owner there (2026-12-30): home, and it came back by itself

The image of 12-28 16:42 (`unimalade-j7.img`, `EXP=1`; `stage1.sh` and the layout unchanged since) with the system of 1.0.7 on
`SYSTEM`. QEMU first (`simplefb j7`): home. On the phone: written 19:41:49, TWRP back by itself after 165 s, then `318` written
back and started (home 77 s). Logs: `artifacts/devices/j7/logs/74/`.

| what | result |
|---|---|
| start | stage 1 at 3 s, tree from `SYSTEM`, `/data` on `USERDATA`, **HOME after 75 s of Android** (`screen.png`) |
| display | `simpledrm` on the boot loader's framebuffer: no panel driver, so no brightness, no screen off |
| GPU | **Panfrost draws**: SurfaceFlinger `Mali-T830 MC1 (Panfrost)`, Mesa 26.3.3; no `fence: -25` this time |
| battery | the status bar shows a charging battery (fuel gauge patch); Android finds no `ac/usb online` files |
| touch | `MELFAS MIP4 Touchscreen` found; nobody touched it |
| Wi-Fi | **no**: `pwrseq-mmc1: deferred probe pending: reset control not ready`, so `brcmfmac` never probed. Cause: `CONFIG_RESET_GPIO=m` and nothing loads modules. Set to `=y` in `j7.fragment` (**kernel not rebuilt**) |
| USB / adb | no: the gadget never saw a host (no MUIC driver), as expected |
| watchdog | `jbrtool dog` opened it (30 s); **whether it resets this board is still not known** (nothing hung) |
| MUIC registers | chip `0x3d` is on `i2c-3`; 12 of 256 differ from 3.18 (3.18>7.4): `00:00>10 0d:d2>08 10:12>08 14:13>48 15:21>09 18:0a>06 1a:82>81 2a:08>00 4a:20>04 50:02>04 b2:12>13 b5:24>00` |

**Next, in order:** (1) `j7-kernel.sh` + `j7-boot.sh` with `RESET_GPIO=y`: does `brcmfmac` take the vendor's firmware;
(2) a small S2MU005 MUIC driver (or `i2cset` in stage 1 from the table above) so that USB and adb work, which ends the
blind tests; (3) force a hang with the owner there to prove the watchdog; (4) panel/backlight driver; sound.

### 1.0.9 Mainline 7.4: adb over USB, Wi-Fi scan, watchdog (2026-12-30, evening; four starts)

Logs: `artifacts/devices/j7/logs/109-1` to `109-4` (git-ignored). Each start was an `EXP=1` image; after the last one the
phone runs `unimalade-j7-318.img` again, at home. `SYSTEM` was not written.

| 7.4 on the J7 | result | proof / limit |
|---|---|---|
| adb over USB | **works** (stage 1 about 10 s after the restart, and in the running system) | 109-3, 109-4 (two starts with the fix) |
| watchdog | **resets the board**: feeder killed (`kill -9`), phone gone after 30 s, USB back 10 s later, the start went on to home | `109-3/host-usb-watchdog.log`. This is a stopped feeder, not a real kernel hang |
| Wi-Fi | vendor firmware loads (`BCM43430/0`, 7.119.13), `wlan0`, a scan saw 15 to 16 networks, nothing joined | `exp.txt`. No `clm_blob` (maybe fewer channels), no `regulatory.db`, random MAC. **Android's own Wi-Fi not tried** (its supplicant is switched off in a test start; in 109-1 the framework logged `softap fwreload wlan0 STA` failed) |
| touch | **works** (events from the owner's finger) | `109-1/getevent.txt` |
| display | home, Panfrost draws | home swipe and Settings fling: 33.3 ms per frame (30 per second), two runs |
| the same on 3.18 | Settings 16.7 ms (two of two runs that gave frames), home swipe 16.7 ms once, 33.3 ms twice | `109-3/frames-*` (`dumpsys SurfaceFlinger --latency`); why 7.4 is at 30 was not looked for |
| free memory | `MemAvailable` 1035 to 1042 MiB of 1949 (3.18: 1193 just after the start, 1292 settled, of 1819) | two kernels count differently |
| battery | fuel gauge only: percent and "Charging"; **no `ac`/`usb online`** (no charger driver) | |
| sound | **none**: `CONFIG_SOUND` is off; whether mainline has a driver for this chip was not checked | |
| heat, clock | **no thermal zone, no cpufreq**: the CPU stays at the boot loader's clock, nothing in the kernel slows it when hot | do not leave 7.4 running under load |
| deferred, modules | nothing deferred; no module is loaded | |

**USB, two causes.**
1. The S2MU005 switch (0x3d) leaves D+/D- open without a driver. `jbrtool usbsw` (stage 1, mainline on the J7 only) does
   what 3.18's `s2mu005_muic_reg_init` does: chip says USB or CDP (register 0x4a) -> `0xb5 = 0x24` (bits 1:0 kept). One
   register, no charger register. No driver, so a cable plugged in later is not looked at again (the switch stays as set).
2. Then the Mac showed the device and lost it every second. USB trace (ftrace `gadget`, `dwc3`): after Set Configuration
   the Mac sends Clear Halt on the bulk-out endpoint, `dwc3` gives adbd's waiting read back with `-EPIPE`, adbd 4.2.2 takes
   that for a lost cable and closes the gadget. Fix: `devices/j7-74-ffs.patch` (FunctionFS puts the request back),
   applied and taken out again by `j7-kernel.sh`. **It is not J7-specific:** any `dwc3` device on a mainline kernel needs it,
   or adbd must retry on `EPIPE`.

**Built in** because nothing loads modules (about 490 options stay `=m`; matching the device tree's
`compatible` strings to the drivers' Makefiles, a rough check, found none of them behind an enabled part): `RESET_GPIO` (Wi-Fi), `FUSE_FS`, the iptables set that netd asks for (not tried: whether netd's
chains come up on 7.4). Firmware name added: `brcmfmac43430-sdio` beside `43430a0`.

**A test start** (`EXP=1`) now also runs `rootfs/exp.sh` at home: `exp.txt` and `getevent.txt` on `CACHE`, then 200 s with
adb. To stay longer: `kill` the `test.sh` shell and the `jbrtool guard`, start `jbrtool guard SECONDS - -`.

**Next, in order:** (1) thermal and cpufreq (before 7.4 runs for long); (2) Android's Wi-Fi on 7.4 (the framework, not only the
scan); (3) why 30 frames a second; (4) charger/`online` driver; (5) panel and backlight; (6) move the adbd/`EPIPE` fix to
where every mainline target gets it; (7) sound.

### 1.0.10 Mainline 7.4: heat and clock (2026-12-31, built and boot-tested in QEMU only, **not run on the phone**)

- `j7-74-thermal.patch`: Exynos7870 in `exynos_tmu` (fused calibration, Samsung's sequence). One zone `cpu-thermal`
  (passive 81 and 91 C, critical 111 C) and the hardware trip at 115 C (PMU `PS_HOLD_CONTROL` bit 31), armed only after a
  believable first reading. Forced poweroff 10 s after a critical trip.
- `j7-74-cpufreq.patch`: per cluster the boot loader's clock / 1..4 (first CPU divider). **PLL and voltage are not
  touched**, so no ASV group or voltage table is needed, and nothing runs faster than before. Governor: `performance`.
  Check after changing it: `sh scripts/a64/devices/test/cpufreq-test.sh`.
- A test start logs trips and clocks, times md5 on cpu0/cpu4 at full and lowest clock (stops at 60 C) and fakes
  temperatures through `emul_temp` to see the trips act. Image: `unimalade-j7.img` (`EXP=1`); the one before is
  `unimalade-j7.before-thermal.img`.
- Not covered: the GPU is not slowed (only critical and hardware trip), suspend/resume, Samsung's taking cores offline
  at 96 C.

**Run on the phone 2026-12-31 (logs `110-1`, one start, 380 s, back in TWRP by itself): passes.** 32 C at the start, 34 to 46 C in
use, hardware trip armed (25 C code 324). `DIV_1` drives the cores and policy0 is cpu0-3: 128 MiB md5 1.76 s at 902 MHz, 3.49 s at
451 MHz, the other cluster unchanged (1.83 s). Faked 84 C: both clusters at 451 MHz; faked 70 C: back at 902 MHz. Not tested: real
heat, the shutdown at 111 C, the hardware trip itself.
**The boot loader leaves both clusters at 902 MHz** (PLL `a15b0501`), 3.18 goes up to 1690: 7.4 ran at about half the CPU speed in every
test so far. Next: raise the clock with the voltage of Samsung's table; read the GPU and memory clocks too.

**Android's own Wi-Fi works on 7.4** (seen in the logs of 109-3 and 110-1, checked 2026-12-31): the framework starts the supplicant,
joins a saved WPA2 network, `dhcpcd` gets an address, `ConnectivityService` reports `WIFI: CONNECTED`. 1.0.9 said "not tried"; the test
start's `sed` for `wpa_off` in `stage1.sh` has doubled backslashes and never matched, so Android's supplicant stayed on. `softap fwreload`
fails, harmless (`brcmfmac` loads its firmware itself), `DRIVER SETBAND` too. Left: a random MAC at every start (a new address each time).

**Above 902 MHz (2026-12-31, built, tested off the phone only).** The voltage table, dividers and PLL settings come from
the ECT the boot loader hands Samsung's kernel (`logs/ect-318.txt`; its table 5, group 7 equals the voltages the phone's
3.18 log printed). `j7-74-cpufreq.patch` offers 1014 to 1690 MHz **only** when the fuses say table version 5, group 7
for both clusters; otherwise it only divides as before. BUCK1 (both CPU clusters only) never goes below the boot voltage
and is capped at 1093.75 mV in the DT; `scaling_max_freq` starts at 902. Restart, poweroff, suspend and cluster-off go
back to 902 MHz and the boot voltage. A test start climbs step by step (voltage read back, md5 checked, 60 C limit) and
skips the climb if an earlier one did not finish (`/cache/unimalade-oc`). Trips: 81 (step by step), 91 (at most 1248
MHz), 96 (at most 902), 111 critical. Memory clock unchanged (Samsung raises its minimum with the CPU clock). Image
before this: `unimalade-j7-110.img`.

### 1.0.11 Mainline 7.4: the CPU at 1690 MHz (2026-12-31, second start, logs `111-1`): passes

Voltage table, PLL settings and margins come from the boot loader's own table on this phone (`/sys/kernel/debug/ect/all_dump` on 3.18,
kept in `logs/ect-318.txt`): table version 5, group 7. The driver uses them only when the fuses say the same, never above 1690 MHz (this
phone's maximum on 3.18) and 1093.75 mV. Each step, one cluster alone and then the other: voltage read back equal to Samsung's, checksum right.

| MHz | 902 | 1014 | 1144 | 1248 | 1352 | 1482 | 1586 | 1690 |
|---|---|---|---|---|---|---|---|---|
| md5 of 128 MiB, cpu0 | 1.78 s | 1.67 | 1.51 | 1.38 | 1.32 | 1.13 | 1.07 | **1.02** |

Both clusters together: up to 1586 with load; at 1690 set and read back, the load was not run (the test's own limit of 60 C). The limit
at the start is still 902; full range by default is the next step. Also read: **the GPU runs at 343 MHz**, the lowest level (3.18: up to
1001), BUCK2 at 775 mV, memory clock 902. The 70 interrupts a second of the PMIC bus are the SD slot being polled for a card.

**Daily defaults (2026-12-31, built, not yet run):** CPU up to 1690 MHz with `schedutil`; GPU once to 676 MHz (Samsung's
level for 743.75 mV; `BUCK2` stays at 775 mV, 728 MHz would miss the +25 mV below 15 C), back to 343 MHz at 91 C; SD slot
by its card-detect line `gpa0-1` instead of polling. `unimalade-j7-74.img` is the same image without the test start.

### 1.0.12 Mainline 7.4: full speed by default, heat test, 60 frames a second (2026-12-31, logs `112-1`): passes

`schedutil`, 451 to 1690 MHz; GPU once at the start from 343 to **676 MHz** (BUCK2 stands at 775 mV, enough for that level plus the cold
offset; no voltage written; 728 would need 787.5); SD slot by card-detect line (PMIC bus: 0 interrupts in 10 s, before 700).

| test | result |
|---|---|
| all 8 cores, 90 s, room temperature | 72 to 81 C in 78 s, then **the first trip slowed both clusters** to 1586 (once 1482) and held 77 to 80 C; no wrong checksum in any run |
| fling in Settings, GPU 343 MHz | median 16.7 ms, mean 25.1, slowest tenth from 33.3 |
| the same, GPU 676 MHz | median 16.7 ms, mean 17.6, **slowest tenth from 16.7** (three starts ago: 33.3 median) |
| quiet, screen on | 40 to 42 C |

So the 30 frames a second came from the clocks (CPU 902, GPU 343), not from the display path. SurfaceFlinger still needs about 20 % of a core
in a fling, because gralloc copies each frame and swaps red and blue on the CPU (the PC image has `ro.jbr.fb.bgra`): later, for battery.
Daily image without the way back to TWRP: `unimalade-j7-74.img` (built, not started).

### 1.0.13 The J7's own configuration, r181 (2026-12-31): on the phone with 3.18

Until now the J7 image took name, apps and settings from the emulator product, and `ro.kernel.qemu=1`. New: `scripts/a64/devices/j7-config/`
(`build.prop`, `config.sh`, resource overlay), applied by `mkimage.sh` only for `j7`; it needs `JBR_RELEASE` and a base with `bootanimation`:
```
JBR_RELEASE=r181 DEVDIR=$PWD/artifacts/devices/j7/cfg181/j7 BASE=/work/cfg181/wv-out/initrd-rom.gz sh scripts/a64/devices/mkimage.sh j7
sh scripts/device/j7-install-system.sh artifacts/devices/j7/cfg181/j7/system.ext4     # TWRP; writes SYSTEM only
```
- Identity `samsung SM-J710FQ`, `j7xelte`, no `qemu` property. What the emulator switch hid: no `vold` (own switch `ro.jbr.novold=1`, read by
  MountService only), the shutdown at 0 % battery (works again), the video path (`ro.jbr.video.rgb565=1`).
- No dialer, SMS and mobile entries (no radio), lock screen on, start screen with the boot log, one Wi-Fi address on 7.4 (`/data/misc/wifi/jbr-mac`).
- Left out: Phone, Mms, VoiceDialer, JbrFm, RenderScript wallpapers, VideoEditor, DrmProvider. Not in it: the main stack clamp (needs a new
  arm64 `libart`).
- **On the phone since 11:50** (3.18): home after 79 s, `SM-J710FQ`, r181, no `ro.kernel.qemu`, battery 93 % present, Wi-Fi joined, no crash in the
  log. The launcher's old layout was cleared (copy in `artifacts/device/backup-j7/launcher-r180`), time zone set by hand.
- Owner's check (3.18): sound clean, vibration motor works but needs 70 ms (overlay changed for the next image: 70 ms keys, 100 ms long press), Power
  key works. No lock screen, because the old image had saved `lockscreen.disabled=1` in `/data/system/locksettings.db` (Settings > Security > Slide).
- Listed before the check: sound (normal buffer count now), vibration, video, wallpaper on Mali, Power off/on. Way back:
  `artifacts/devices/j7/good-318/system.ext4`.

**What 7.4 already has for this chip** (looked up 2026-12-31): DECON (`samsung,exynos7870-decon`), DSI (`exynos7870-mipi-dsi`), the PHY, and for the
S2MU005 a charger (`s2m-charger`), flash, RGB LED and a MUIC binding. The J7 2016 lacks only the panel driver (EA8061S, id 41 00 42, 4 lanes; NemoChonk
writes it from `panel-samsung-s6e8aa5x01-ams561ra01.c` and Samsung's `ea8061s_*`: `artifacts/scratch/llm/panel`) and the device tree nodes. The
sister phones J6 (`exynos7870-j6lte.dts`) and J7 Prime (`on7xelte`) are the examples. Next after the panel: charger and MUIC nodes.

### 1.0.14 Mainline 7.4: the real display driver (2026-12-31, logs `113-1`): passes

`j7-74-panel.patch` (EA8061S, first draft by NemoChonk, six faults corrected by Sonnet, values checked against Samsung's source): simpledrm hands over to
DECON/DSI at 1.7 s, the picture is clean (owner), brightness steps work, the panel goes off and on (two blank cycles), page flips instead of a
CPU copy: 119 frames of a fling, median 16.7 ms, mean 17.1. `usb online` is shown (`j7-74-usbpower.patch`, reads only plus the USB switch).
Not tried: wall charger, replugging. Not in the system image yet (r182): brightness from Android, the Power key switching the panel off.

Owner's remarks and their causes:
- "Black after the Linux text": stage 1 waited 30 s for a host at every start. Now only with `androidboot.jbr.wait=1`.
- "No boot animation": the service had `group graphics` instead of `graphics log`, so it could not read the log and ended at once.
- Clock wrong again after a restart: `/data/property` did not exist, so no `persist.*` value was ever saved on the J7. Stage 1 makes it now.
- Brightness "sometimes black": level 26 of 255 is too dark; the slider gets a floor in r182.

### 1.0.15 Mainline 7.4: sound, first start (2026-12-31, logs `114-1`): card there, silent

`j7-74-sound.patch`: I2S0 (`exynos7-i2s1`), audio mixer S1402X, codec COD3026X to the speaker, PL330 at `14890000`, all as modules. Everything probes, the
volume control works, no hang. Silent, because the PL330 reads its configuration as zero ("Num_Peri-0"), so each transfer is refused. Samsung's
device tree gives channels (4), requests (16), a reset (`0x148F1000` bit 3) and a microcode address in SRAM (`0x03002000`): in work.
With stage 1's 30 s wait gone, the whole test start took 207 s instead of 480.

**Second start (logs `115-1`): the speaker plays**, the owner heard the 440 Hz tone. Samsung pulses the audio DMA's reset at the start
(`drivers/amba/bus.c`), mainline only releases it; with the pulse the PL330 reports 4 channels and 4 peripherals, `hw_ptr` 41601 after 1 s, 90
interrupts, codec on and off again. Next: Android's audio HAL on this card, drivers loaded on a normal start.

### 1.0.16 System r182 for the J7 (2026-12-31): on the phone with 3.18

Brightness from Android with a floor (40 of 255), Power key switches the KMS panel off (`gfx-dpms.patch`), start screen (`group graphics log`), no 30 s wait,
saved properties, 70/100 ms vibration, sensor HAL for 3.18 (K2HH, STK3013; first draft by NemoChonk, corrected by Sonnet, not tried with real
sensors). Torch by hand: `J7-torch.md`. Install: `j7-install-system.sh artifacts/devices/j7/cfg182/j7/system.ext4`, then
`j7-write-boot.sh artifacts/devices/j7/cfg182/j7/unimalade-j7-318.img`.

**Installed 13:40.** The first start looped: `system_server` died in `SensorDevice::applyDelayLocked`, because the sensor HAL announced device version 1.0
without a `batch()` function. Now version 0 (source fixed; the file in the image and on the phone corrected at `0x1d40`). QEMU has no sensors, so it could
not show this. After it: home after **47 s** (r181: 79 s), accelerometer (-0.5, 0.4, 9.9) lying on the table, time zone kept, Wi-Fi joined.
Lesson: `test.sh`'s fallback to software drawing and "the last start did not reach home" hide a crash loop: read `/data/tombstones` first.
Next: test image `unimalade-j7.img` (Android's sound on 7.4, Power key), then the daily one `unimalade-j7-74.img`.

### 1.0.17 7.4 is the J7's main system (2026-12-31, 14:27)

Test start `116-1`: start screen, Android's notification sound (owner heard it), codec off when idle: pass. The screen came back slowly: "PLL failed to
stabilize", because `samsung-dsim` counts 3000 register reads and the faster CPU is done before the lock time of 0.8 ms. `udelay(5)` in the loop: five
Power key cycles, no error. **Daily image `unimalade-j7-74.img` (r182) runs on the phone:** home after 78 s, Wi-Fi joined, sound card there, no crash.
Way back: `j7-write-boot.sh artifacts/devices/j7/cfg182/j7/unimalade-j7-318.img`.
Open on 7.4: sensors (NemoChonk), vibration, Bluetooth, microphone, headset, SD card and flash untested; no software limit on charging when the
battery is hot or cold; "charging" shown after unplugging (to check: does it go away after some seconds); no modem, camera, GPS drivers.

### 1.1 Plan
- **RECOVERY keeps TWRP**: the way in, the way back, a root shell over adb.
- **Our kernel goes into BOOT** (32 MB). Nothing else is written. The system stays in RAM (later SYSTEM/DATA).
- **Never written:** EFS, modem and NVRAM partitions, PARAM, bootloader, partition table. The community repartitioner is **not** used
  (it rewrites the partition table).

### 1.2 Two kernels, two images

| | A: 3.18 (start with this) | B: mainline 7.4 |
|---|---|---|
| image | `artifacts/devices/j7/unimalade-j7-318.img`, 20.1 MB | `artifacts/devices/j7/unimalade-j7.img`, 23.3 MB |
| what is in it | the community ZephyrKernel 3.18.140 and its device-tree table, **unchanged**, with our stage-1 ramdisk | uniLoader + our 7.4 kernel + `exynos7870-j7xelte.dtb` + stage 1 |
| proven before | kernel: released for this exact phone; 3.18.140 runs our arm64 userspace in QEMU | QEMU only; S-Boot + uniLoader: upstream board for the sibling J7 Prime |
| picture | Samsung's DECON framebuffer (`/dev/graphics/fb0`), software drawing | boot loader's framebuffer (`simpledrm`), software drawing |
| touch | Melfas MMS438 driver in the kernel | mainline `melfas,mip4_ts`, never run by us |
| adb | legacy `android_usb` gadget (adbd 4.2.2's native transport) | DWC3 + FunctionFS |
| kernel messages on screen | **no** (no framebuffer console) | **yes** |
| risk for picture, touch, adb | lower | higher: loader, device tree, USB PHY, touch are all unproven on this unit |

**Recommendation: A first.** It answers "does our userspace run on this phone" with the least unknowns. Then B, which needs no vendor
files at all and can use Panfrost later. Variant of A with even less risk: keep the kernel of the ROM that is on the phone now
(`python3 -I scripts/a64/devices/j7-repack.py artifacts/device/backup-j7/boot.img artifacts/devices/j7/stage1.cpio.gz artifacts/devices/j7/unimalade-j7-own.img`, after the backup; write it with `j7-write-boot.sh`).

### 1.3 Which drivers need Samsung files

| part | A: 3.18 | B: mainline 7.4 |
|---|---|---|
| picture (software drawing), touch, adb, storage | none | none |
| GPU speed | Mali userspace blob (`libGLES_mali.so` + gralloc; `J7G-graphics-audit.md`) | none: Panfrost (built in) |
| Wi-Fi, Bluetooth | Broadcom firmware files from the ROM | Broadcom firmware from linux-firmware and the board's NVRAM text from the ROM; `brcmfmac` is **not built** yet |
| sound | audio HAL blob (or the community's open HAL) | no driver |
| camera, modem/RIL, GPS, sensors | Samsung blobs (RIL also needs the modem partition) | no drivers |

### 1.4 What S-Boot accepts
Read from the community boot image for this phone (`j7-repack.py --info`), matching U-Boot's Exynos 7870 page and the device tree of
LineageOS 19.1 (`universal7870-common/BoardConfigCommon.mk`):
- Android boot image, header version 0, page 2048, base 0x10000000 (kernel 0x10008000, ramdisk 0x11000000, tags 0x10000100),
  `dt_size` at header offset 40, `SEANDROIDENFORCE` at the end. U-Boot's page says S-Boot ignores the addresses.
- After the ramdisk a Samsung `DTBH` table (version 2). Entries: chip 7870, platform 0x50a6, subtype 0x217584da, board revision range.
  The community image has five: **hw_rev 0, 1, 2, 3 and 4-255** (kernel files `exynos7870-j7xelte_eur_open_00..04.dts`). No file is
  named for the FQ; it uses whichever revision S-Boot reports. Image A keeps all five; image B has one entry for 0-255.
- Image B's kernel field is uniLoader, which carries no arm64 `Image` header (U-Boot's `u-boot-nodtb.bin` in the same place has none
  either). Not tried on this phone.

### 1.5 Backup (before anything is written)
Phone in TWRP, then:
```
sh scripts/device/j7-backup.sh          # or: sh scripts/a64/devices/start.sh j7 backup
```
If TWRP has no `sha256sum` or `blockdev`, the scripts stop without writing. It identifies the phone by `ro.product.device` (and a bootloader version starting `J710`), **reads only**, copies every partition in
`/dev/block/platform/13540000.dwmmc0/by-name` except SYSTEM, USERDATA and CACHE, plus the first 4 MiB of the eMMC (partition table) and
the two eMMC boot areas, compares sha256 computed on the phone with sha256 of the copy, reads the partition a second time to see that it
did not change, and writes `artifacts/device/backup-j7/SHA256SUMS`. The folder is git-ignored. It holds the IMEI data: copy it to a
second place, publish nothing from it.

By hand, per partition (the same commands the script runs; `P=EFS`, then BOOT, RECOVERY, PARAM, RADIO, CPEFS ...):
```
B=/dev/block/platform/13540000.dwmmc0/by-name
adb -s SERIAL shell ls -l $B
adb -s SERIAL shell "dd if=$B/$P 2>/dev/null | sha256sum"
adb -s SERIAL exec-out "dd if=$B/$P 2>/dev/null" > $P.img
shasum -a 256 $P.img                     # must print the same sum
adb -s SERIAL exec-out "dd if=/dev/block/mmcblk0 bs=1048576 count=4 2>/dev/null" > gpt-head.img
```
From a rooted running ROM instead: wrap the phone side in `su -c '...'` (the script does this by itself; EFS can change while mounted,
so TWRP is better). Also copy the ROM's zip file to the Mac if you ever want that ROM back: SYSTEM is not in the backup.

### 1.6 Steps
1. Charge the phone. Keep the Mac's Heimdall working (the fallback). Connect with a data cable.
2. Boot TWRP (Volume Up + Home + Power). Run the backup (1.5) until it says `BACKUP COMPLETE`.
3. `sh scripts/a64/devices/start.sh j7 flash 318` (kernel A) or `... j7 flash` (kernel B). It refuses without a verified backup, writes
   **BOOT only**, reads it back, reboots, waits for adb serial `unimalade-j7` and sends the system.
4. If it does not come up: section 1.8.

### 1.7 What you should see

| stage | A: 3.18 | B: mainline 7.4 | means |
|---|---|---|---|
| power on | Samsung logo, maybe "custom binary" warning | the same | S-Boot |
| loader | - | uniLoader's banner text ("welcome to uniLoader ... samsung-j7xelte") | S-Boot accepted the image |
| kernel | logo stays | kernel messages scroll on the screen | the device tree was accepted |
| stage 1 | `adb devices` shows `unimalade-j7`; should also paint a **band of coloured noise** at the top (only if DECON shows `fb0` as written: no noise does not mean no start) | `UNIMALADE stage 1 ...`; same adb device | ramdisk runs |
| after the push | (nothing for a while) | `UNIMALADE unpacking`, `compiling the boot image` | minutes on a Cortex-A53, at every start |
| Android | home screen with a navigation bar | the same | done |

Status lines of the system go to `adb shell dmesg | grep UNIMALADE`.

### 1.8 When it fails: how to see

| symptom | likely meaning | what to do |
|---|---|---|
| stays on the Samsung logo, no adb, or restarts at once | S-Boot rejected the image or the kernel died early | TWRP (keys below), then `adb shell ls /sys/fs/pstore /proc/last_kmsg` and copy what is there |
| B: uniLoader banner, then frozen | wrong load address or device tree | photo of the screen; try kernel A |
| B: kernel messages, then stop | the last lines name the driver | photo of the screen |
| no `unimalade-j7` in `adb devices` but the screen changed | USB gadget or PHY | B: read the screen. A: try another cable or port; then TWRP and last_kmsg |
| adb there, screen black or garbled | display path | `adb shell logcat -d \| grep -E "gralloc|SurfaceFlinger|MESA"`, `adb shell screencap -p /data/s.png` and pull it: if the picture is right there, only the panel path is wrong |
| colours red/blue swapped (A) | DECON reports another channel order than gralloc assumes (it swaps only for red at bit 16) | cosmetic, one line in gralloc |
| touch dead | B: the mainline driver or interrupt | `adb shell getevent -l` |

- Crash logs: kernel A has Samsung's `/proc/last_kmsg` and pstore. Whether the installed TWRP can show kernel B's messages is unknown:
  B writes ramoops at 0x46e00000, Samsung's kernels keep their log elsewhere. Look, but do not count on it. A warm restart keeps RAM, removing
  power does not.
- Serial console: Samsung phones put UART on the **micro-USB** connector when a resistor is between the ID pin and ground (S-Boot and the
  kernel print there; `CONFIG_UART_SEL=y` in the J7's defconfig). The Replicant wiki lists 619 kOhm for several Samsung phones
  (<https://redmine.replicant.us/projects/replicant/wiki/UART>); the value and voltage for the J7 2016 are **not verified**. Not the audio
  jack. Needs a breakout board; only worth it if the screen shows nothing.

### 1.9 The way back, from every state

| state | way back |
|---|---|
| our system running | hold Volume Down + Power until dark, then at once Volume Up + Home + Power: TWRP. `sh scripts/a64/devices/start.sh j7 restore` |
| black screen, bootloop, hang | the same keys; or remove the battery, then Volume Up + Home + Power |
| TWRP starts but adb does not | restore from TWRP's own menu (Install > Image > BOOT, `boot.img` on an SD card or USB stick) |
| TWRP does not start (we never write it) | Download mode: Volume Down + Home + Power, then Volume Up. `heimdall flash --RECOVERY artifacts/device/backup-j7/recovery.img`, or `heimdall flash --BOOT artifacts/device/backup-j7/boot.img` |
| Download mode, heimdall fails | other cable/port; `heimdall detect`; Samsung's Odin on a Windows PC with the stock firmware for the FQ |
| write script said `BOOT does not read back` | do not reboot; `j7-write-boot.sh restore` while still in TWRP |
| battery empty | charge; the keys work again |

Download mode is in the bootloader, which nothing here writes.

### 1.10 Risks
- **Writes:** only BOOT, by `j7-write-boot.sh` or by you with Heimdall. The kernels then run from BOOT and probe the eMMC, but no filesystem
  is mounted and nothing in our image writes a block device. Kernel A is a community build of Samsung's source: it was made for a normal
  ROM, and what its drivers do on their own (for example to Samsung's debug partitions) was not audited.
- **Charging:** kernel B has no charger or fuel-gauge handling of ours; assume the battery may not charge while our system runs. Do not
  leave it running unattended.
- **Heat:** no thermal policy was checked. Software drawing keeps cores busy.
- adb is open (root, no key) to whoever holds the cable.

## 2. Redmi Note 8 (`ginkgo`, SM6125), faulty panel

| image in `artifacts/devices/ginkgo/` | size | what |
|---|---|---|
| `unimalade-ginkgo.img` | 16.9 MB | mainline 7.4 (`Image-7.4-multi`, gzip) with `sm6125-xiaomi-ginkgo.dtb` appended, header v0, stage 1 |
| `unimalade-ginkgo-v2.img` | 16.9 MB | the same with the device tree in header v2's own field |
| `unimalade-ginkgo-full.img` | 106 MB | v0 with the whole system as ramdisk (no push) |

The device tree was changed in two places: USB fixed to peripheral (no Type-C driver needed), our command line.

- **Is the bootloader unlocked?** Unknown. `fastboot getvar unlocked`. A locked one refuses `fastboot boot`; unlocking erases the phone.
- **Steps:** phone off, Volume Down + Power (FASTBOOT screen; with a dead panel, `fastboot devices` shows it). Then
  `sh scripts/a64/devices/start.sh ginkgo SERIAL` (then `SERIAL v2` if that fails). `fastboot boot` writes nothing.
- **Picture through adb:** `adb -s unimalade-ginkgo shell screencap -p /data/s.png`, then `adb -s unimalade-ginkgo pull /data/s.png`.
  Drawing is software at 1080x2340: slow.
- **Likely first failure: the `dtbo` partition.** The boot loader lays the stock overlays over the device tree it is given. postmarketOS
  erases `dtbo` for this reason (<https://wiki.postmarketos.org/wiki/Xiaomi_Redmi_Note_8_(xiaomi-ginkgo)>, read through a search summary).
  Erasing is a **write** and was not prepared: if `fastboot boot` returns to fastboot or restarts, that is a decision for you, after a
  copy of `dtbo` (needs root or a custom recovery).
- **See a failure:** the DT reserves ramoops at 0x61600000 "matching with recovery values": after a failed start boot a custom recovery and
  read `/sys/fs/pstore/`.
- **Way back:** hold Power about 10 s: the installed system starts again. Nothing was written.
- No GPU (none in the 7.4 device tree), no touch (no node), no Wi-Fi, sound or modem.
- Drivers that are modules in this kernel (so missing): display clocks, Type-C, pon, RTC, thermal; none is needed for a picture and adb
  (`dtcheck.py`). `clk_ignore_unused pd_ignore_unused` keeps the boot loader's picture alive.

## 3. Raspberry Pi 5 (8 GB), on hold: the board is missing

**State:** built, tested in QEMU with the Pi's own kernel, never run on the board. When it turns up, nothing needs to be rebuilt first.

| in `artifacts/devices/pi5/` | what |
|---|---|
| `rpiboot/` | `bootfiles.bin` (1.5 MB), `config.txt`, `boot.img` (160 MB FAT32 image, about 119 MB used; the limit is 180 MB) |
| `rpiboot-soft/` | the same, software drawing |
| `rpiboot-safe/` | without the vc4/v3d overlay: the firmware's own framebuffer (`bcm2708_fb`), software drawing |
| `kernel/` | `Image` (28.5 MB, 6.18.70-unimalade, 16 KB pages), device trees, overlays, config |

- **How it fits:** `rpiboot` sends `bootfiles.bin`'s second stage, `config.txt` with `boot_ramdisk=1`, then `boot.img`, all into RAM
  (documented maximum 180 MB on a Pi 4 and later). Kernel 28.5 MB + initramfs 86 MB fit, so no two-stage start is needed. Unsigned
  images work on a Pi without secure boot (usbboot `mass-storage-gadget64/README.md`). The only firmware file is Raspberry Pi's
  `bootfiles.bin`; the Pi 5 needs no `start.elf` (its firmware is in the EEPROM).
- **Why Raspberry Pi's kernel and not mainline 7.4:** 7.4 has Pi 5 SD, V3D, vc4/HDMI and the USB-C controller (dwc2), but its RP1
  description has **no UART**, so there would be no console on pins 8/10, where your adapter is. The Pi kernel also is what HDMI is
  tested with. 7.4 stays a later experiment (its console is the three-pin debug connector).
- **Steps:** once on the Mac: `brew install libusb pkg-config && make -C artifacts/devices/src/usbboot INSTALL_PREFIX=/usr/local`.
  Card slot empty. Serial adapter: Pi pin 8 (TX) to the ESP32's TX0 pad as in your bench notes, pin 10 (RX), GND; 115200.
  Hold the power button, plug USB-C into the Mac, release, `sh scripts/a64/devices/start.sh pi5` (then `pi5 soft`, `pi5 safe`).
- **HDMI and the capture card:** the kernel command line forces 640x480 at 60 Hz on both ports (`MODE=720x480 pi5-boot.sh` for the
  other), and SurfaceFlinger takes the same mode. The **firmware** may show the display's preferred mode (perhaps 1080p) for the seconds
  before Linux loads its driver: plug the capture card in late, or into a monitor first.
- **Power:** the Mac's port gives much less than the Pi's 27 W supply. `arm_freq=1500`. A weak port shows as resets under load.

| stage | serial (pins 8/10) | HDMI | if it stops here |
|---|---|---|---|
| `rpiboot` on the Mac | prints the files it sends | - | no device: button not held, cable without data, or USB power too weak |
| firmware | `MESS:` / boot log (`uart_2ndstage`, `enable_rp1_uart`) | maybe a diagnostics screen | the log names the file it cannot read |
| kernel | Linux messages | the same text once vc4 is up | **first likely failure:** vc4/HDMI in 640x480; use `safe` |
| start script | `UNIMALADE ... GPU driver v3d` or `software drawing` | the same lines | - |
| adb | `adb over USB ready` | - | no gadget: `dmesg | grep dwc2` on serial |
| Android | `HOME reached` | home screen | graphics broken with V3D: `pi5 soft` |

**Risks.** Nothing is written: `boot.img` is loaded into RAM, no `recovery.bin` or `pieeprom` file is in these folders (those are what
`rpiboot -d recovery5` uses to flash the EEPROM; do not point at that folder), the card slot is empty and nothing mounts storage. An NVMe
or USB drive left connected would be probed by the kernel but not mounted: unplug it anyway.

**Not proven:** V3D (never ran anywhere), vc4 mode setting, RP1, USB-C gadget on the real controller, `bcm2708_fb` in the safe folder.


## 4. What QEMU proved

`scripts/a64/devices/test-qemu.sh` (HVF on the Mac, its own VM and port). All passed with the images of this state.

| test | what ran | proven |
|---|---|---|
| `simplefb j7 <J7 kernel>` | J7 kernel 7.4, J7 stage 1 and system, only a `simple-framebuffer` in RAM, 720x1280 | two-stage start over adb, hand-over, fallback to `simpledrm` with software drawing, home screen with navigation bar, 21 s from stage 1 to home |
| `simplefb ginkgo <Image-7.4-multi>` | the Redmi Note 8's kernel and system, 1080x2340 | the same two-stage fallback at that size (not the ginkgo boot image itself: it needs the phone) |
| `fbdev j7 <3.18 Image>` | Linux 3.18.140 (our QEMU build, not Samsung's), virtual framebuffer, 720x1280 | the old-kernel path: no DRM, `/dev/graphics/fb0` through the shadow buffer, home screen |
| `cards` | **Pi 5 kernel (16 KB pages)** and Pi 5 image; `vgem` as card0, virtio-gpu as card1; `dummy_hcd` | the card without a display is skipped; adb over configfs + FunctionFS with our adbd; adbd stopped: gadget unbinds, and binds again when it returns |
| `usb2stage` | the same kernel; stage 1 and the hand-over **over the dummy USB cable** | 96 MB pushed over USB, `switch_root`, the new adbd answers over USB |
| `rom/run-rom.sh` with the graphics image (Zink, shared buffers, GKI 6.18, virtio-gpu) | the VM setup that existed before, with the new gralloc | window test, Java, home, no crash (the 375-app corpus was not repeated) |
| `scripts/device/test-j7.sh` | backup and write scripts against a fake adb over files | refuses without a J7, without a backup, with a damaged copy or outside TWRP; writes BOOT only; restore; no serial printed |
| `check-elf.py` on the system image | 92 ELF files | all can live on 16 KB pages |

Also: all 76 enabled J7 device-tree nodes but three have a built-in driver (IOMMU, vibrator, Wi-Fi): `dtcheck.py`.

**Faults the tests found (fixed):** picture skewed at widths that are not a multiple of 32 (720: would have hit the J7); crash loop
on a framebuffer device (Mesa cannot import `fb0`, and an 8-bit one); "home reached" never reported; no Back key on the J7 with
mainline; stage 1's USB watcher surviving the hand-over; `adb shell` without `devpts`.

**Not tested:** anything on hardware; S-Boot, uniLoader and the Samsung `dt` table; the legacy `android_usb` path (our 3.18 QEMU kernel
has no such gadget); DECON; any GPU; vc4 and the Pi's USB controller; touch and keys; the ginkgo images themselves (`fastboot boot`);
suspend, charging, heat; long runs.


## 5. Sources and downloads

Clones in `artifacts/devices/src/` (git-ignored):

| source | commit | used for | licence |
|---|---|---|---|
| <https://github.com/raspberrypi/usbboot> | `7def881b7caa` | source read; `firmware/bootfiles.bin` shipped in `rpiboot*/` | Apache-2.0; firmware: LICENSE.firmware (only for Raspberry Pi devices) |
| <https://github.com/raspberrypi/documentation> | `691dd2728542` | boot, UART, config.txt | CC BY-SA 4.0 |
| <https://github.com/ivoszbg/uniLoader> | `ebfce2a040b1` | J7 loader; our board file in `scripts/a64/devices/j7-uniloader/` | GPL-2.0 |
| <https://github.com/u-boot/u-boot> | `af98660d5964` | `doc/board/samsung/exynos-mobile/`, S-Boot's DT properties | GPL-2.0 |
| <https://github.com/dsankouski/dtbtool-exynos> | `ccfd4c628818` | builds the DTBH table | see repository |
| <https://github.com/osm0sis/mkbootimg> | `17cea80bd5af` | boot images | Apache-2.0 |
| <https://github.com/Exynos7870-Revived-Beta/android_device_samsung_universal7870-common> | `3ce6db72695a` | partition sizes, image layout | Apache-2.0 |
| <https://github.com/Exynos7870-Revived-Beta/android_device_samsung_j7xelte> | `3f6b32c22ce9` | read | Apache-2.0 |
| <https://github.com/Exynos7870-Revived-Beta/android_kernel_samsung_exynos7870> | `1445628cbd09` | branch lineage-24.0, a few files read: defconfig, device trees, USB and display driver | GPL-2.0 |
| <https://github.com/Exynos7870-Revived-Beta/Exynos7870-Repartitioner> | `474f5bbbb8ed` | read only, **not used** | see repository |
| <https://github.com/TeamWin/android_device_xiaomi_ginkgo> | `362c5581fb55` | image offsets | see repository |

Files:

- `bootfiles.bin` (usbboot `firmware/`): 1,536,000 bytes, sha256 `77bb80cbd6b11909c32cf8ca7d890a02052c6681e01e3380dbc48997429c3b06`.
- ZephyrKernel v1.1 `j7xelte` VANILLA (community build of Samsung's GPL kernel), <https://github.com/Exynos7870-Revived-Beta/android_kernel_samsung_exynos7870/releases/tag/v1.1>: 20,770,832 bytes, sha256 `94b413f3d60d418bd8ef3f30597d1724cb5fe1bfa761f13a7f19bec8767492ad`. Its kernel is inside `unimalade-j7-318.img`; never committed.
- Raspberry Pi kernel: <https://github.com/raspberrypi/linux> branch `rpi-6.18.y`, commit `ba32401d1a42`, cloned into volume `jbr-a64` `/work/rpi/linux` (2.0 GB).
- Mainline 7.4 and Mesa 26.3.3: as recorded in `scripts/a64/build-kernel74.sh` and `A64-mesa.md`.
- Web: <https://docs.u-boot.org/en/latest/board/samsung/exynos-mobile/exynos7870.html>, <https://redmine.replicant.us/projects/replicant/wiki/UART>, postmarketOS wiki pages (only through search summaries: the site blocks automated readers).

No Samsung or Xiaomi firmware file was downloaded.
