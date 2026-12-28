# X64: the same system as pure x86_64 on mainline Linux 7.4 (2026-12-27)

Test target like the arm64 one; `aosp-art`, `ref`, `overlay`, `scripts/art` unchanged. `scripts/a64` takes `ARCH=x86_64`; its trees
live in directory `x64/` of volume `jbr-a64` (host files in `artifacts/scratch/x64/`), Mesa in `gfx/` with `-x86_64` directories.

## Commands
```
ARCH=x86_64 MODULES=1 scripts/a64/build-kernel74.sh     # bzImage-7.4 (clang cross build in a native arm64 container, ~10 min)
ARCH=x86_64 scripts/a64/build-userspace.sh && ARCH=x86_64 scripts/a64/build-art.sh && ARCH=x86_64 scripts/a64/make-sysroot.sh
KVM=1 ARCH=x86_64 scripts/a64/run-vm.sh scripts/a64/hello-art.guest.sh 300                    # runtime only
ARCH=x86_64 scripts/a64/rom/build.sh                                                           # native system, initramfs (no Mesa)
ARCH=x86_64 A64_GFX=1 A=/work/gfx/rom OUT_DIR=/work/gfx/rom-out scripts/a64/rom/build.sh       # the tree for Mesa
for s in llvm libdrm mesa vrooom; do ARCH=x86_64 scripts/a64/gfx/run.sh $s.sh; done
ARCH=x86_64 scripts/a64/gfx/image.sh                                                           # /work/x64/gfx/out
KVM=1 ARCH=x86_64 OUT_DIR=/work/gfx/out A64_SUB=x64 scripts/a64/rom/run-rom.sh
ARCH=x86_64 OUT_DIR=/work/gfx/out python3 scripts/a64/corpus.py NAME -j 4                      # VMs on the KVM machine
scripts/a64/x86-bootimage.sh                                                                   # boot.oat once, after every new image (KVM=1 optional)
scripts/a64/x86-disk.sh                                                                        # artifacts/scratch/x64/unimalade-x86_64.img
```
`KVM=1`: `scripts/a64/kvm.sh` runs the VM on the x86_64 Linux machine behind `artifacts/loq.sh` (private, not in the repository),
one niced QEMU per VM under `~/unimalade`, adb and QMP forwarded to localhost; it refuses to start when less than MEM + 2 GB
is free there. Without `KVM=1` the same scripts emulate on the Mac (TCG: usable, boot to launcher about 4 minutes).

## What is shared and what is per CPU
| part | x86_64 | arm64 |
|---|---|---|
| make shim (`mk/`), ART file lists, bionic patches | `ARCH` variable | unchanged |
| 4.2.2 target | `TARGET_linux-x86_64.mk` sets three names and includes the arm64 combo; `device/jbr/qemu_x86_64` | the combo takes variables |
| ART patches | `patch-art.sh` and `patch-art-a64.sh` apply unchanged ([1] literals: all 64-bit; [2] seq_cst loads: a no-op on x86) | - |
| bionic clone fix | not needed: x86_64 `__bionic_clone` moves the stack with its pushes (kernel red zone) | as before |
| ashmem (7.4 has none) in the ART-only test | 4.2.2 `ashmem-dev.c` with the memfd fallback (`art.mk`, `build-art.sh`) | 5.1 file (3.18) |
| pixelflinger | no JIT (C scan lines); unused once Mesa runs | arm64 JIT |
| atomics, TLS, GLES dispatch | `atomic-x86.h` as is; the ARM TLS assembly is now `__arm__` only (`64bit-clean.patch`) | same result |
| seccomp (`net-permission.patch`) | x86_64 + x32 (bit 30 masked) + i386 (incl. `socketcall`); other arches killed | ARM + ARM64 filter unchanged |
| **`String8::appendFormat`** | new `patches/va-copy.patch` (all targets): it read its `va_list` twice; on x86_64 every formatted String8 was garbage, `dumpsys input` killed system_server | worked by accident (by value) |
| small fixes | `libmincrypt` includes `sys/types.h` (`hand-native.py`), libcorkscrew stub (`rom/arm64.patch`) | - |
| converted Java and C++ (jlong handles) | the same files (`artifacts/scratch/a64/m4`) | - |
| Mesa | llvmpipe, softpipe, zink (on VROOOM), virgl | + v3d, vc4, panfrost |
| kernel | `x86_64_defconfig` + `kernel74-x86_64.fragment` | `defconfig` + `kernel74.fragment` |

## Results
| step | result |
|---|---|
| runtime | boot.oat 15 MB (3 jars), `os.arch=x86_64`, checksums equal to arm64; with the full framework boot.oat 68.5 MB, dex2oat 6 s (KVM), 60-95 s (TCG) |
| bench total (ms) | KVM 170/162/162; arm64 under HVF 342/322/307 (different CPUs); TCG on the Mac about 3600 |
| M3 / HOME | `M3 PASS boot.oat mapped executable`, launcher displayed 750 ms after start (KVM), 0 crashes |
| Mesa | SurfaceFlinger `renderer: zink Vulkan 1.4 (VROOOM ... W=64)`, 1280x800, navigation bar (`qemu.hw.mainkeys=0`) |
| input | virtio or USB mouse and keyboard: clicked through the launcher tutorial into the app drawer; typed `7*6` into Calculator, got 42 |
| permission | without INTERNET: every inet/packet/SMC/RxRPC socket `EACCES` from x86_64, i386 (`int 0x80`, `socketcall`), x32, high bits set, `socketpair`, from Java and exec'd binaries; unix and netlink work; with INTERNET unchanged |
| corpus | see below |
| disk image | GPT, ESP with one unified kernel image (`EFI/BOOT/BOOTX64.EFI`), ext4 `unimalade-data`; booted in QEMU/OVMF as a **USB stick** with USB keyboard and mouse on the firmware framebuffer (simpledrm) to the launcher; `/data` written to the partition; no adbd, no network setup |

`WINTEST` (the fbdev pixel test) does not mean anything here: the plain image shows swapped red and blue on virtio-gpu's emulated
32-bit fbdev (the Mesa image's gralloc handles that), and the Mesa image draws through DRM, which the test does not read.

## Screenshots (`artifacts/scratch/x64/`)
`kvm-home.png` (KVM, navigation bar), `k3.png` (app drawer opened by mouse), `k4.png` (Calculator, typed), `disk-home.png`
(disk image booted as a USB stick), `corpus-x/artifacts/shots/` (corpus).

## Corpus (Mesa image, KVM, 4 VMs of 2 CPUs and 1.5 GB; `corpus/run-x64-gfx-full.json`)
**293 of 375 clean**, 13 `ABI` (no x86_64 code), 105 minutes. arm64 (`run-a64-gfx-zink-full.json`): 305. First 40: 34 against 33.
Gained 3 (`us.spotco.motionlock`, `pl.suve.colorful.android`, `com.hexcorp.futoshiki`). Clean on arm64 and not here (15):
| n | what | apps |
|---|---|---|
| 6 | no x86_64 libraries | meteoweathergr, androidudpbus, gemwallet, pocketbroomball, gravel, adiresy |
| 2 | `adb install` over the SSH-forwarded port took more than 240 s | me.lucky.silence, app.organicmaps |
| 7 | install and start, then an exception or no foreground window | droidpad, candle, stochapop, playnotepad, recorder, bikerouteplanner, readbear |

Of the 7, droidpad, candle and playnotepad failed again when run alone (organicmaps timed out again); the other four were not
repeated. Causes not examined. The arm64 run had a 640x480 screen and this one 1280x800, so some may be layout, not CPU.
Per app: median 33 s here against 7 s on arm64; the VMs were nearly idle, and adb over the LAN and SSH is slow (a 68 MB pull
ran at about 3 MB a minute during one test), so this says nothing about speed.

## WebView on x86_64 (2026-12-28)
Cromite publishes **no x86_64 WebView**: the latest releases (v153.0.8010.37, v148) carry `arm64_SystemWebView.apk` only; for
x64 there is only the browser `x64_ChromePublic.apk` (https://github.com/uazo/cromite/releases). Nothing was downloaded. A
build of our own would be needed (not done). The corpus apps that need a WebView fail here as before.

## The PC image (2026-12-28)

`scripts/a64/x86-disk.sh` now builds a system for use, not the test harness: `scripts/a64/pc/` (`stage1.sh` = `/init`, `pc.rc`,
`start.sh`, `hotplug.sh`). The test image (`test.sh`, `run-rom.sh`, corpus) is unchanged.

| part | how |
|---|---|
| start | stage1: drivers by modalias (`busybox modprobe`), data partition found by a PARTUUID that is random per image, grown to the end of the stick (`sfdisk`, `partx`, `e2fsck`, `resize2fs` from Debian, with their glibc, in `/pc`), then Android's init |
| services | servicemanager, surfaceflinger, zygote, netd, installd, audioserver are restarted when they die; no timed power-off |
| power | ACPI button and a keyboard's Power key open the power menu (Power off, Reboot); `/proc/sysrq-trigger` for `system` so that file systems are remounted read-only first |
| errors | serial console shell; if Android is not up after 5 minutes, a root shell on the screen with the last errors; logs in `logs/` on the EFI partition (every 10 minutes) |
| first start | `device_provisioned` and `user_setup_complete` are set (the image has no setup wizard; without them Home, Alt+Tab and the window keys do nothing) |
| Ethernet | 4.2.2's own path: EthernetDataTracker (network "ethernet" added when `ro.jbr.pc=1`), netd (`patches/netd-bionic51.patch`), dhcpcd, DNS through netd, NTP |
| Wi-Fi | 4.2.2's wpa_supplicant with nl80211 and libnl_2; `system.../etc/wifi/wpa_supplicant.conf` has `ctrl_interface=wlan0` |
| sound | `jbr-a64/audio`: `audio.primary.jbrqemu` over tinyalsa and `jbr-audioserver` (AudioFlinger + policy). No mediaserver: no MediaPlayer, no MP3, SoundPool cannot decode |
| windows | `persist.sys.jbr_windows=1` for this target (also the test image): title bars, split screen, taskbar |
| GPU | see "Graphics and slow PCs". `NOMODS`: without `FIRMWARE=` the image leaves out amdgpu and nouveau (they would take the screen from the firmware framebuffer and then fail) |
| Mesa for real GPUs | `iris` (Intel) and `nouveau` (older NVIDIA) built with the software drivers; `radeonsi` not: it needs a libelf for the target. stage1 picks hardware GL only after a test (`pc/gpu.sh`, "Graphics and slow PCs") |

```
ARCH=x86_64 MODULES=1 scripts/a64/build-kernel74.sh          # kernel and modules together: modules of another build fail at random
sh scripts/a64/pc/java32.sh                                  # qemu_arm Java parts of today's aosp-art, over jbr-out-art (read)
OUT32=jbr-x64-o32 M4=m4-pc DIAGS=... sh scripts/a64/rom/java.sh
OUT32=jbr-x64-o32 M4=m4-pc ARCH=x86_64 A64_GFX=1 A=/work/pc/rom OUT_DIR=/work/pc/rom-out sh scripts/a64/rom/build.sh
ARCH=x86_64 BASE=/work/x64/pc/rom-out OUT=/work/x64/pc/out sh scripts/a64/gfx/image.sh
KVM=1 OUT_DIR=/work/pc/out sh scripts/a64/x86-bootimage.sh
sh scripts/a64/x86-disk.sh /work/x64/pc/out/initrd-rom.gz    # -> artifacts/scratch/x64/unimalade-x86_64.img
sh scripts/a64/pc/vm.sh                                      # that image as a USB stick in a UEFI VM, plus an internal disk
python3 scripts/a64/pc/qmp.py 127.0.0.1:6680 pc shot=x.png   # keys, mouse, power button, screenshots
```
The image of 2026-12-28 was built with `M4=m4-slow` (`m4-pc` plus a new `services.jar` for the time limits,
`artifacts/scratch/x64/slow/java-inc.sh`; a full `java.sh` does the same through `hand-all.py`), with
`artifacts/scratch/a64/gfx/out/glbench-x86_64` from `ARCH=x86_64 scripts/a64/gfx/run.sh glbench.sh` for the GPU test.

`DIAGS`: after C++ changes, `syntax.py` over the changed units merged into the old file (`docs/CROMITE.md` section 0).
A converted source that stops being converted keeps its old object in an old `OUT_DIR`: touch it, or use a new one.

### Proven in the VM (USB stick under UEFI, 2026-12-28; pictures in `artifacts/scratch/x64/pc/shots/`)
| what | result |
|---|---|
| first start | partition and file system grown from 0.7 to 4 GB stick size; `/data` mounted; home with taskbar |
| restart of services | `kill -9` of system_server and of surfaceflinger: home comes back (`step1-after-restarts.png`) |
| power | ACPI button: menu; "Reboot": emergency remount read-only, restart, data there; shutdown: file system clean, `e2fsck -fn` without findings |
| Ethernet | DHCP on e1000e and virtio; `ConnectivityManager`: ETHERNET CONNECTED; name lookup and `https://example.com` HTTP 200 from an app process; clock set from NTP although the VM's clock said 2020 |
| Wi-Fi | `mac80211_hwsim` with a WPA2 access point on the second radio: Settings shows "Connected", lease from dhcpcd (`wifi.png`) |
| sound | emulated HDA card: a ToneGenerator tone and a WAV file through AudioTrack, recorded by QEMU: the frequencies are there |
| windows | three windows, taskbar, Alt+Tab, snap by Meta+Left and by dragging, mouse wheel, pointer over an edge (stays an arrow: 4.2 has one pointer picture); Ten look with windows |
| other disk | internal NVMe disk: read-only, same sha256 after every run |

| corpus, first 100 | 81 of 100 (first image), 83 of the first 102 (sound fixed): no app lost against 2026-12-27 (`run-x64-pc2-100.json`) |
| corpus, all | 326 of 375 run (time ran out): 258 clean; the same apps had 256 on 2026-12-27; none lost, 2 gained (`run-x64-pc-full.json`) |
| arm64 | a fresh tree with these scripts builds and boots on 7.4: `HOME PASS, crashes: 0` |

The error console was proven with an image without `app_process`: after 5 minutes the screen shows the last errors (netd's
`iptables` complaints are noise: the image has no iptables) and a shell that takes the keyboard.

Not proven: r8169 and every other network chip.

## Try it on a real PC

Nothing below was done on real hardware. The image was only started in virtual machines.

**You need:** a PC with UEFI firmware (about 2012 or newer), a USB stick of 8 GB or more (USB 3 is much nicer), an Ethernet
cable, and the file `artifacts/scratch/x64/unimalade-x86_64.img`. Everything on the stick is erased.

On the Mac, `scripts/a64/devices/write-stick.sh diskN "MEDIA NAME" BYTES artifacts/scratch/x64/unimalade-x86_64.img` does these
checks and reads the stick back. By hand:

**1. Find the stick, and check that it is the stick.** Writing to the wrong disk destroys it. Run the list command once
without the stick and once with it: the disk that appears is the stick. Its size must be the stick's size.

macOS:
```
diskutil list external physical          # note the number, for example /dev/disk4
diskutil info /dev/disk4                 # must say: Protocol: USB, Device Location: External, and the size of your stick
diskutil unmountDisk /dev/disk4
sudo dd if=unimalade-x86_64.img of=/dev/rdisk4 bs=4m
diskutil eject /dev/disk4
```
Linux:
```
lsblk -o NAME,SIZE,MODEL,TRAN,RM,MOUNTPOINTS     # the stick: TRAN = usb, your size; for example sdb (never sdb1, never nvme...)
sudo umount /dev/sdX?*                            # only if one of its partitions is mounted
sudo dd if=unimalade-x86_64.img of=/dev/sdX bs=4M conv=fsync status=progress
```
Replace `disk4` or `sdX` in every line. If in doubt, stop.

**2. Firmware settings (UEFI).** Secure Boot **off** (the image is not signed). Start from USB: use the boot menu key
(often F12, F11, F8 or Esc) and choose the stick's "UEFI" entry. No other setting is changed.

**3. What to expect.** A short black screen with text, then the home screen; the first start also grows the data partition to
the size of the stick. Mouse and keyboard over USB (laptop keyboard and touchpad may work; gestures will not). The Ethernet
cable gets an address by itself. The Power button opens a menu with "Power off" and "Reboot". Do not pull the stick while it
runs. Which GPUs draw is in "Graphics and slow PCs"; else the CPU draws: usable, not fast.

**4. Logs.** The stick's first partition (EFI, named UNIMALADE) is a normal FAT partition. After a run it has a folder `logs/`
with `kernel.txt`, `android.txt` and `state.txt`. Read it on any computer (macOS: `diskutil mount diskNs1`). If Android does
not come up within 5 minutes you get a text screen with the errors. If nothing at all appears, note the last lines on screen.
The logs can contain names of networks and apps: look before you send them.

**5. The PC's own disks are not touched.** Before anything is mounted, every disk other than the stick is set read-only
(`stage1.sh`); disks plugged in later too (`hotplug.sh`). Nothing mounts them (no vold), there is no swap, the kernel is built
without software RAID and does not write crash data to the firmware. Tested in the VM with an internal NVMe disk that carried
a partition label like ours: it was read-only and byte for byte the same after the runs. Not protected against: the PC's own
firmware.

### Which hardware
| part | state |
|---|---|
| Intel graphics (`i915`) | Gen4 to Gen11, Tiger Lake, Rocket Lake, Alder Lake S: drawing by the GPU expected with the default image (`crocus`/`iris`); newer ones only with `FIRMWARE=` (GuC). See "Graphics and slow PCs". Black screen: put `jbr.gl=soft` into `jbr.txt` |
| NVIDIA 50 series (GB20x) | Default image: no `nouveau`, so the firmware framebuffer: a picture at the firmware's resolution, drawn by the CPU. With firmware: Linux 7.4 `nouveau` knows GB202 to GB207 (needs GSP firmware) and should give the native resolution; drawing stays on the CPU (Mesa drives these chips through NVK, which is not built). Untested |
| AMD graphics | Default image: firmware framebuffer. With firmware: `amdgpu` gives the display; drawing stays on the CPU (`radeonsi` not built). Untested |
| Ethernet | e1000e and virtio proven in the VM; r8169, igc, igb, alx, atl1c, tg3, USB adapters are in the image, untested; some need firmware (`rtl_nic`, `tigon`, `bnx2`) |
| Wi-Fi | every Wi-Fi chip needs firmware, so **no Wi-Fi with the default image**; with firmware untested on hardware |
| sound | HDA (proven with QEMU's card), USB audio. Laptops that need SOF firmware (many Intel ones from 12th generation on with digital microphones) will have no sound: SOF is not built |
| not there | suspend, lid, brightness keys, battery level of a laptop, more than one screen, Bluetooth, camera |

**Small Celeron laptops (N4020, 2 cores, 4 GB, no AVX):** the same image starts and opens apps in a VM with `-cpu Denverton-v3` (same family, no AVX), 2 CPUs and 3.9 GB (2026-12-28, `artifacts/scratch/x64/n4020-c.png`). On a real N4020 the first image was far too slow (Zink): see "Graphics and slow PCs".

### Firmware
Not in the repository and not in the image. `FIRMWARE=/path/to/linux-firmware scripts/a64/x86-disk.sh ...` copies the files
the included modules ask for. Source: https://gitlab.com/kernel-firmware/linux-firmware (or your distribution's
`linux-firmware`); licence of each file: its `WHENCE` file. All of these are redistributable but not free software:

| driver | folder | licence file |
|---|---|---|
| i915 | `i915/` | LICENSE.i915 |
| amdgpu | `amdgpu/` | LICENSE.amdgpu |
| nouveau | `nvidia/` | LICENCE.nvidia |
| iwlwifi | `iwlwifi-*` | LICENCE.iwlwifi-firmware |
| rtw88, rtw89 | `rtw88/`, `rtw89/` | LICENCE.rtlwifi-firmware.txt |
| mt7921e, mt7925e | `mediatek/` | LICENCE.mediatek |
| ath10k, ath11k, ath12k | `ath10k/` ... | LICENSE.QualcommAtheros-ath10k and others |
| brcmfmac | `brcm/` | LICENCE.broadcom-bcm43xx |
| r8169, r8152 | `rtl_nic/` | LICENSE.r8169, LICENCE.rtlwifi-firmware.txt |
| tg3, bnx2 | `tigon/`, `bnx2/` | LICENCE.tigon, LICENCE.bnx2 |

## Graphics and slow PCs (2026-12-28, after the first real PC)

### The first real PC (N4020, Gemini Lake, UHD 600 `8086:3185`, 1920x1080, image `unimalade-x86_64-cpu.img`)
Logs: `artifacts/scratch/x64/n4020-real/`. `i915` bound without firmware (only the DMC file missing: runtime power management
off); userspace forced Zink on VROOOM. One thread `vrooom-w0` in SurfaceFlinger took 98 % of a core; `dex2oat` of Calendar had
the other. What "components restarting" was: the **foreground broadcast limit (10 s)**: SystemUI did not answer
`JBR_TASKBAR` for 21.9 s -> `ANR in com.android.systemui` -> `Killing ... background ANR` (SystemUI, its status bar and
navigation bar, is started again).

### Who draws
| case | driver |
|---|---|
| Intel Gen8 and later that needs no firmware, or whose firmware is in the image | `iris` |
| Intel Gen4 to Gen7 | `crocus` |
| GPU test fails, hangs (30 s) or gives a software renderer; other drivers (amdgpu, nouveau, virtio-gpu) | `llvmpipe` |

`pc/stage1.sh` sources `pc/gpu.sh` before Android's init: it runs `jbr-gltest` (`gfx/glbench.c`: ES 2 context, shaders, draws,
reads the pixel back) on the DRM driver of the card with a connected screen, under a 30 s limit. Two starts in a row that used
the GPU and never finished booting switch to software (`/data/jbr/gpu-tries`). Switches (kernel command line or `jbr.txt` on the
EFI partition of the stick): `jbr.gl=soft|hw`, `jbr.slow=N`, `jbr.res=WxH`, `jbr.flip=1` (VM test). Decisions tested by
`pc/test-gpu.sh`. Logs on the stick: `logs/gpu.txt` (driver, test output, reason, i915 lines, frame times), `logs/slow.txt`
(ANRs, kills, load, traces).

Which Intel chips draw without any firmware (Linux 7.4, `drivers/gpu/drm/i915`):
- `gt/uc/intel_uc.c`, `uc_expand_default_options`: graphics version below 12 -> `enable_guc = 0` (no GuC, no HuC): **Gen4 to
  Gen11, Gemini Lake included**. Tiger Lake and Rocket Lake: 0 too. Alder Lake S (not Raptor Lake S): HuC only (optional).
- Every other Gen12+ (Alder Lake P/N, Raptor Lake, DG1/DG2, Meteor Lake ...) wants GuC submission; without the file
  `__uc_init_hw` returns `-EIO` ("We want to keep KMS alive"): the screen works, the GPU is wedged, the test fails, llvmpipe.
  `FIRMWARE=` builds bring the file. (`i915.enable_guc=0` might make ADL/RPL work without it: not tried, not set.)
- DMC (`display/intel_dmc.c`, `intel_dmc_init`) is optional: without it runtime power management stays off.

### Display
- `gralloc` (`patches/gfx-flip.patch`): the framebuffer is BGRA (= KMS `XRGB8888`; `mesa.patch` offers that config), its
  buffers are page aligned dumb buffers. GPU drawing: `ADDFB2` per buffer and `PAGE_FLIP` with its event (vsync, no copy,
  linear). CPU drawing: `memcpy` into a second dumb buffer as before (no colour swap any more). `gralloc_lock/unlock` call
  `DMA_BUF_IOCTL_SYNC` (Atoms do not snoop). Two cards: gralloc takes the one with a connected screen, Mesa only that driver
  (`drm.gpu.vendor_name`).
- Mesa hides `EGL_ANDROID_native_fence_sync`: 4.2.2's libsync waits with the old Android ioctls, which a mainline `sync_file`
  does not have (by reading the source, a GPU's fence would have failed every layer update). Implicit fences order the buffers.

### Slow PCs
`ro.jbr.slow` (1 to 8, from the core count, a 128 MiB md5, and x2 for CPU drawing; unset = 1) multiplies: process start,
foreground and background broadcast, service, input, activity launch/idle and watchdog limits (`hand-all.py`,
`slow_machine_limits`; only `services.jar`). An N4020: 3 or 4 with the GPU, 6 to 8 without. The 5 minute error console waits
up to 15 minutes. Not done: first-start `dex2oat` still runs when an app is first needed; no animation or 16 bit switch.

CPU drawing, the slow VM (`SLOW=1 scripts/a64/pc/vm.sh`: Denverton without AVX, 2 CPUs on 2 efficiency cores of an i7-13650HX
limited together to 75 % of one (about PassMark 1600, the N4020's), 1920x1080, stick 30/8 MB/s and 80 write IOPS; the limit is
`cpulimit` on the QEMU process):

| | Zink on VROOOM | llvmpipe | softpipe |
|---|---|---|---|
| `jbr-gltest`, 8 blended 640x480 layers | 9.7 fps | **25.7 fps** | 3.4 fps |
| process memory of that | 241 MB | 70 MB | 97 MB |
| Settings cold start (`am start -W`, 3 runs) | 2.5 to 3.7 s | **0.8 to 1.1 s** | - |
| MemAvailable after | 1.21 GB | 1.65 GB | - |

The real N4020 is much slower than this VM (package scan 12 s against 1.4 s): the ANR did not repeat in the VM.

### iris on real Intel hardware
The image's own `jbr-gltest` and Mesa, in an unprivileged `bwrap` box on the KVM machine with only its Intel render node
(13th generation, firmware loaded by the host's kernel): `GL_RENDERER Mesa Intel(R) Graphics (RPL-S)`, ES 3.2, PASS, 1070 fps
(llvmpipe there: 583). Without the render node Mesa answered `llvmpipe` (the fallback's case). **Gemini Lake itself, and the
window/page-flip path with a real GPU, are not proven.**

### What was run with the new image (2026-12-28, slow VM, USB stick under UEFI)
| what | result |
|---|---|
| default start | home at 1920x1080, `llvmpipe`, `ro.jbr.slow=6`, no ANR, no kill; logs `gpu.txt` and `slow.txt` on the stick |
| the GPU test in the real stage1 (`jbr.txt`: `jbr.gl=test`) | virtio-gpu without 3D: Mesa answered llvmpipe -> software |
| failing, hanging, software-only test; two failed starts; other driver | `pc/test-gpu.sh`, 8 of 8 (fake `/sys` and test program) |
| page flip on virtio-gpu (`jbr.flip=1` with llvmpipe; `jbr.gl=hw`, then Zink) | two BGRA framebuffers, colours right, no kernel error |
| 24 app windows opened and closed | SurfaceFlinger: 49 -> 48 files, 15 -> 14 buffers, memory unchanged |
| arm64 with the new `gralloc` and Mesa | `WINTEST PASS`, `HOME PASS, crashes: 0` (only these two parts swapped into the arm64 test image) |

Not proven: Gemini Lake; `iris` with window surfaces, imported buffers and page flip under SurfaceFlinger; `crocus`; two
graphics cards; a `FIRMWARE=` image; corpus. Test images (`gfx/image.sh`) keep Zink; BGRA and the test program are the PC
image's.

## Open
- `-device virtio-tablet-pci`: Android takes it for a touch pad (no `BTN_TOUCH` on clicks) and it steals the mouse buttons. Use a mouse.
- boot.oat is precompiled into the image (`x86-bootimage.sh`; booted without a dex2oat run); `x86-disk.sh` says so, or
  warns when the saved one does not match the image's jars and ART.
- `dex2oat` cannot run at build time: under Rosetta and under qemu-user ART aborts in `Thread::InitStackHwm` (it reads the
  emulator's stack from `/proc/self/maps`). The phone and arm64 builds are not affected.

## Downloads
| what | from | bytes | sha256 |
|---|---|---|---|
| x86_64-linux-android GCC 4.9 | https://android.googlesource.com/platform/prebuilts/gcc/linux-x86/x86/x86_64-linux-android-4.9/+archive/refs/tags/android-5.1.1_r38.tar.gz | 43,393,677 | `8538ec4eaa7311eab6915739414fbe0fb51d2ef63c2adf429f18088202c2dd03` (generated on request) |
| busybox-static 1.37.0-6+b9 amd64 | http://deb.debian.org/debian/pool/main/b/busybox/busybox-static_1.37.0-6%2bb9_amd64.deb | 955,316 | `598a3fd92bdafc34cd81196b2952ad36e910e47a4ecf162f8ce5e8e262598e53` |
| rust-std 1.101.0 x86_64-linux-android (rustup's own download failed twice) | https://static.rust-lang.org/dist/2026-12-24/rust-std-1.101.0-x86_64-linux-android.tar.xz (matches its .sha256) | 30,505,432 | `97d5ff9f85e12f79ba2fd4579940571ca28f563cd83ad639e529ba60b0ab9fca` |

Debian trixie packages in throwaway containers: `systemd-ukify`, `systemd-boot-efi`, `dosfstools`, `mtools`, `fdisk`, `e2fsprogs`.
QEMU on the KVM machine: `nixpkgs#qemu_kvm`.
