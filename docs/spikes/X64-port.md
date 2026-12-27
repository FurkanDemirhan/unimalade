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

## Open
- `-device virtio-tablet-pci`: Android takes it for a touch pad (no `BTN_TOUCH` on clicks) and it steals the mouse buttons. Use a mouse.
- The disk image still runs `test.sh` (the `wintest` window draws once at every boot); write a real init script before anyone
  uses it. boot.oat is precompiled into the image (`x86-bootimage.sh`; booted without a dex2oat run); `x86-disk.sh` says so, or
  warns when the saved one does not match the image's jars and ART.
- `dex2oat` cannot run at build time: under Rosetta and under qemu-user ART aborts in `Thread::InitStackHwm` (it reads the
  emulator's stack from `/proc/self/maps`). The phone and arm64 builds are not affected.

## What a real PC still needs (nothing was tried on hardware)
- Boot: UEFI with Secure Boot off (the image is unsigned).
- Display: works without a driver on the firmware framebuffer (simpledrm, fixed resolution, CPU rendering). GPU drivers: kernel
  `i915`/`amdgpu`/`nouveau` are built as modules but the image carries no modules and no linux-firmware; Mesa has no `iris`,
  `radeonsi` or `nouveau`.
- Network: Ethernet/Wi-Fi modules and firmware, loading them, DHCP (no netd, no wpa_supplicant wiring).
- Sound (no ALSA audio HAL), battery status (shows "!"), suspend/lid/power button, more than one display, touchpad gestures.
- `/data` is a fixed 4 GB partition; nothing grows it on a larger stick. No installer: the image is for a USB stick.
- The image was never written to a real disk; do that with care (`dd` to the whole stick, not a partition).

## Downloads
| what | from | bytes | sha256 |
|---|---|---|---|
| x86_64-linux-android GCC 4.9 | https://android.googlesource.com/platform/prebuilts/gcc/linux-x86/x86/x86_64-linux-android-4.9/+archive/refs/tags/android-5.1.1_r38.tar.gz | 43,393,677 | `8538ec4eaa7311eab6915739414fbe0fb51d2ef63c2adf429f18088202c2dd03` (generated on request) |
| busybox-static 1.37.0-6+b9 amd64 | http://deb.debian.org/debian/pool/main/b/busybox/busybox-static_1.37.0-6%2bb9_amd64.deb | 955,316 | `598a3fd92bdafc34cd81196b2952ad36e910e47a4ecf162f8ce5e8e262598e53` |
| rust-std 1.101.0 x86_64-linux-android (rustup's own download failed twice) | https://static.rust-lang.org/dist/2026-12-24/rust-std-1.101.0-x86_64-linux-android.tar.xz (matches its .sha256) | 30,505,432 | `97d5ff9f85e12f79ba2fd4579940571ca28f563cd83ad639e529ba60b0ab9fca` |

Debian trixie packages in throwaway containers: `systemd-ukify`, `systemd-boot-efi`, `dosfstools`, `mtools`, `fdisk`, `e2fsprogs`.
QEMU on the KVM machine: `nixpkgs#qemu_kvm`.
