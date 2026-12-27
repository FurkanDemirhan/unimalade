# A64: Google's GKI kernels, unmodified, with our userspace (2026-12-27)

Test target only, no device. Google's ready-made arm64 Generic Kernel Images boot the same arm64 image as 3.18 and 7.4. Nothing in
a kernel or module is patched or rebuilt.

## Commands
```
python3 -I scripts/a64/gki/fetch.py BUILD kernel_aarch64 Image system_dlkm_staging_archive.tar.gz   # into artifacts/scratch/a64/gki/
python3 -I scripts/a64/gki/fetch.py BUILD kernel_virt_aarch64 initramfs.img
python3 -I scripts/a64/gki/mkmods.py BUILD kernel_aarch64                                            # -> modules.cpio.gz
GKI=BUILD/kernel_aarch64 VM=-gki ADB_PORT=6821 scripts/a64/rom/run-rom.sh                            # WINTEST, M3, HOME
GKI=BUILD/kernel_aarch64 VM=-gki PORT=6850 MEM=1536 scripts/a64/corpus.py NAME -j 6 [--limit 40]
# 16 KB: BUILD kernel_aarch64_16k and kernel_virt_aarch64_16k; the page-size image (A64_SUB=p16, docs/spikes/A64-page16k.md)
```

## Result
Each row: `uname`, `WINTEST PASS`, `M3 PASS`, `HOME PASS, crashes: 0`, then corpus apps installed and drawn. "Same 40" counts the
clean ones among the first 40 apps, against the same 40 on 7.4 (31).

| branch, build | page | boot tests | corpus: same 40 | added for this kernel |
|---|---|---|---|---|
| android13-5.15, 17258038 | 4 KB | pass | 31 | virtio modules, DRM path |
| android14-6.1, 17284453 | 4 KB | pass | 31 | the same |
| android15-6.6, 17299411 | 4 KB | pass | 31 | the same |
| android15-6.6, 17299411 | 16 KB | pass | 31 | the same + page-size image |
| android16-6.12, 17325591 | 4 KB | pass | 31 | virtio modules, DRM path |
| android16-6.12, 17325591 | 16 KB | pass | 32 (`us.spotco.motionlock`, not examined) | the same + page-size image |
| android17-6.18, 17326263 | 4 KB | pass | 31; **all 375: 292 clean, 5 ABI** | virtio modules, DRM path |
| android17-6.18, 17326263 | 16 KB | pass | 31 | the same + page-size image |

Google's release pages list no 16 KB build for 5.15 and 6.1.

`uname -r` inside the guests: `5.15.223-android13-8-g35c56abf5f13-ab17258038`, `6.1.182-android14-11-gd5fd2bb1ed6e-ab17284453`,
`6.6.143-android15-8-gd97b29898bc6-ab17299411-4k`, `6.12.97-android16-7-gd6ecb37274de-ab17325591-4k`,
`6.18.39-android17-6-gc4324ed6c610-ab17326263-4k`; the 16 KB ones drop `-4k` and report `KernelPageSize: 16 kB`.

Not tested on GKI: touch and other input, sound, suspend, the INTERNET permission test (seccomp is there), more than one reboot,
`/data` other than ext4 on virtio-blk, the DRM path on `simpledrm`, on a second connector or at another resolution than 640x480.

## What had to be added (all in our userspace or harness)
| GKI fact (from the Image's built-in config) | what we did |
|---|---|
| `CONFIG_FB` off on every branch: no `/dev/graphics/fb0` at all | `patches/drm-framebuffer.patch`: gralloc's framebuffer falls back to DRM/KMS (dumb buffer, `SETCRTC` once, per frame RGB565 -> XRGB8888 copy and `DIRTYFB`). Also serves `simpledrm` (boot loader framebuffer of a phone); Mesa will bring its own gralloc |
| DRM has one master; `system_server` started a second SurfaceFlinger (4.2.2 default when the property is unset, also on 3.18/7.4: two compositors on one fb0) | `system_init.startsurfaceflinger=0` in the image, as stock `init.rc` has it |
| virtio drivers are modules (`VIRTIO_MMIO/BLK/NET/GPU`) | `gki/mkmods.py`: the same build's modules (`system_dlkm`, else the virtual device's `initramfs.img`) as a cpio appended to our initramfs; `init.rc` `insmod`s them before ueventd |
| virtio-gpu needs modern virtio-mmio | qemu: `-global virtio-mmio.force-legacy=false -device virtio-gpu-device,xres=640,yres=480` |
| `DEVTMPFS` off | nothing: ueventd makes the nodes |
| no fbdev for screenshots | `rom/shot.py` asks QEMU (QMP `screendump`); `wintest` reads the CRTC's buffer back |
| ashmem present (all five), C binder + binderfs built in (6.12/6.18 also ship Rust binder as a module, not loaded), SELinux compiled in but no policy loaded, no paranoid network, seccomp present, 39-bit VA with 4 KB pages (47 with 16 KB) | nothing: the run-time fallbacks of `A64-kernel74.md` |

## Corpus
Full corpus on 6.18: 292 of 375 clean (7.4: 292, 3.18: 291), 1018 s with 7 VMs; 362 apps with a non-black screen. Against the 7.4
run only the two flaky apps differ (`org.solovyev.android.calculator` lost, `com.amaze.filemanager` gained). The most frequent
failures are the known missing WebView. Results: `corpus/run-a64-gki*.json`, screenshots in `artifacts/scratch/a64/corpus-gki*/`.

## Downloads
ci.android.com, `https://ci.android.com/builds/submitted/<build>/<target>/latest/<file>` (`gki/fetch.py` follows the signed link).
Builds are the newest certified releases listed on https://source.android.com/docs/core/architecture/kernel/gki-release-builds
on 2026-12-27. The `dl.google.com` certified `boot.img` zips were not downloaded (licence click-through) and the `Image` files were
not compared with their content; no signature was checked.

| build | target/file | bytes | sha256 |
|---|---|---|---|
| 17258038 | kernel_aarch64/Image | 47847936 | `cafc64ec0456a1e99e0480fb5d0c8edb53f2789c59892c40ba0ee0307fb60c1a` |
| 17258038 | kernel_aarch64/system_dlkm_staging_archive.tar.gz | 61406 | `248d1ea5ae5cdda79df35b4279a066f4e8ef87805efb2d7c5bce8b26bb289713` |
| 17258038 | kernel_virt_aarch64/initramfs.img | 2950897 | `aa4fe4c3d037b9015039637895600348055cf397c2abb07ef0509d51dacd79da` |
| 17284453 | kernel_aarch64/Image | 35912192 | `2d15e56f02b6d122a213d5b829c2389b9c2c319d19b44aac0077151278252df4` |
| 17284453 | kernel_aarch64/system_dlkm_staging_archive.tar.gz | 12446196 | `0a36b356a16bdd294e1b29c53805af96089608fe7fd0585f01798d17bb2ed721` |
| 17284453 | kernel_virt_aarch64/initramfs.img | 38204196 | `260f748e89e991a5ec431b4c01700bc11175bf2d0b348a5a420487d687508ffd` |
| 17299411 | kernel_aarch64/Image | 37001728 | `9bb6b122a52a83e57fd7be2f0c4390a6c81c116069e71c5d046d2a53d190c376` |
| 17299411 | kernel_aarch64/system_dlkm_staging_archive.tar.gz | 12671729 | `3d84f9a07045b1671a0bc02b9612dc2373813f19dd7aedaf611a85d783f17143` |
| 17299411 | kernel_virt_aarch64/initramfs.img | 9191090 | `74a01158df1dce633e65749a9508b51dd54eb0e558d678008c8e984a6ceaa117` |
| 17299411 | kernel_aarch64_16k/Image | 37456384 | `06c8182963c3b5226185afa8c41f2d5edff1eff6c292f602236ad5b2caf9a920` |
| 17299411 | kernel_aarch64_16k/system_dlkm_staging_archive.tar.gz | 12728798 | `3e135d2062dbc3a2390aab0a5a0bc52239fbc30ab6af5b981e8842460bdfc14c` |
| 17299411 | kernel_virt_aarch64_16k/initramfs.img | 9268003 | `aac289c4a974cbbfac93c4bc9aaa50f3aaaf971bf19d0aa88131bc54a1a2f422` |
| 17325591 | kernel_aarch64/Image | 43252224 | `cc76539ec5a81addba9f55f1edb128e5b400aa91ca8d7bd5e8b6f9ba85a56f31` |
| 17325591 | kernel_aarch64/system_dlkm_staging_archive.tar.gz | 14625321 | `de08d11b10ce42092d90ba7245c55a4e40839ffb1b70f4ed8bf29f21fc62a3df` |
| 17325591 | kernel_virt_aarch64/initramfs.img | 10710151 | `796558ec9ea3a61c9ab31ed1a08a685a83ec12959407cadb6b88fb0dc2416c8e` |
| 17325591 | kernel_aarch64_16k/Image | 43043328 | `60e792f1d6d404c2d1b737789507226725a7750f6803059a739f65b735350a3f` |
| 17325591 | kernel_aarch64_16k/system_dlkm_staging_archive.tar.gz | 14606808 | `1f38c294fdec719dd015be8a7e0b72926ab78e012d43832ba41b1505279772db` |
| 17325591 | kernel_virt_aarch64_16k/initramfs.img | 10715393 | `c0decaabca552d211e01ede2925ea2bce12eab13f0f0bc340687deb7b9eeb450` |
| 17326263 | kernel_aarch64/Image | 44005888 | `988c9e2e157e4ad3474c38ab2bb9ad27dd7348c11dddf15cb66f198402ac1be0` |
| 17326263 | kernel_aarch64/system_dlkm_staging_archive.tar.gz | 15285161 | `ca99b75d57c0359a38f6bbc8f0d8f3e7023027d286d8dc4341b9acac671b286b` |
| 17326263 | kernel_virt_aarch64/initramfs.img | 11091641 | `88131dc18ce12f5d67ebf05dd6ab553d725ef3520288ec3ca0661edd80b2f5b7` |
| 17326263 | kernel_aarch64_16k/Image | 43076096 | `0d9c90346786510421bdbcb6d7a4b022926bc2249156330d20ac4200fa0b8af4` |
| 17326263 | kernel_aarch64_16k/system_dlkm_staging_archive.tar.gz | 15278594 | `390420b6250ad9d8bbb59d2abb066444be0b9e86f0564ced3b3acf21f9e20db0` |
| 17326263 | kernel_virt_aarch64_16k/initramfs.img | 11091835 | `89880260443a5dd9b0ffe515a23322c512d184911d47db9861227efe4a16f95d` |

## What a real GKI phone (Pixel 7a) still needs beyond the kernel
No device was touched; facts from the linked pages, the consequences are our reading.

| need | fact | what it means for us |
|---|---|---|
| vendor modules | Pixel 7a: `android-gs-lynx-6.1-android16` on GKI `android14-6.1`; kernel and modules live in `boot`, `dtbo`, `vendor_kernel_boot`, `vendor_dlkm`, `system_dlkm` ([Pixel kernels](https://source.android.com/docs/setup/build/building-pixel-kernels), [vendor boot](https://source.android.com/docs/core/architecture/partitions/vendor-boot-partitions), [modules](https://source.android.com/docs/core/architecture/kernel/loadable-kernel-modules)) | the GKI Image alone has no display, storage or USB driver of the Tensor G2. A GSI-style install keeps the phone's own boot chain and modules: our init must work as second stage after the device's first stage |
| HAL bridges | vendor HALs are HIDL or AIDL services ([HIDL](https://source.android.com/docs/core/architecture/hidl), [AIDL HALs](https://source.android.com/docs/core/architecture/aidl/aidl-hals), [VINTF](https://source.android.com/docs/core/architecture/vintf), [linker namespaces](https://source.android.com/docs/core/architecture/vndk/linker-namespace)) | 4.2.2 loads `libhardware` modules in process. Needed: hwbinder, composer and gralloc bridges first (the DRM path above shows a picture only where a DRM driver accepts dumb buffers and no vendor composer holds the master: not to be expected), then the vendor's GLES through its own linker namespace, then audio, RIL, input, power |
| SELinux | enforcing policy split between platform and vendor ([SELinux](https://source.android.com/docs/security/features/selinux)) | our image loads no policy. Vendor services expect their domains: a platform policy that the vendor policy accepts is a work item of its own |
| verified boot | [AVB](https://source.android.com/docs/security/features/verifiedboot/avb); GSI flashing disables verification of `vbmeta` on an unlocked bootloader ([GSI](https://source.android.com/docs/core/tests/vts/gsi)) | the owner's bootloader is unlocked. Prefer [DSU](https://source.android.com/docs/core/ota/dynamic-system-updates) (temporary system, gone after a restart); whether it works on the installed Evolution X is not checked |
| word size | Tensor G2 system images are 64-bit only | fits this image (arm64 only) |

The Galaxy J7 2016 shipped with Android 6, before Treble: a GSI there needs a community Treble vendor layer (not checked). The
mainline path below does not need one.

## Mainline 7.4 on the two spare phones: one kernel image?
7.4 has `exynos7870-j7xelte.dts` (J7 2016) and `sm6125-xiaomi-ginkgo.dts` (Redmi Note 8). Both describe the boot loader's picture
as `simple-framebuffer`; all SoCs concerned are ARMv8 with 4 KB pages, and arm64 `defconfig` already has Exynos, Qualcomm and
Broadcom support. `scripts/a64/kernel74-phones.fragment` adds what was missing (`PHONES=1 scripts/a64/build-kernel74.sh`):

| | J7 2016 | Redmi Note 8 | missing before |
|---|---|---|---|
| display | simple-framebuffer -> `simpledrm` -> gralloc's DRM path | same (the owner's panel is faulty: not checked what it shows) | `DRM_SIMPLEDRM`, `DRM=y` |
| GPU | Mali-T830 node, Panfrost | none in the device tree | `DRM_PANFROST` was a module |
| storage | `dw_mmc-exynos` (built in) | `sdhci-msm` (built in) | - |
| USB gadget (adb) | DWC3 + Exynos USB PHY | DWC3 + QUSB2 PHY | PHYs and configfs were modules |
| touch | Melfas MIP4 | **no touchscreen node** in 7.4 | `TOUCHSCREEN_MELFAS_MIP4` |
| console | ramoops | ramoops | `PSTORE_*` |

One image for QEMU, Pi 5, J7 and ginkgo: `Image-7.4-multi` (44.9 MB) and three DTBs in
`artifacts/scratch/a64/out/dtbs74/` build, all options of the fragment `=y`; in QEMU it passes `WINTEST`, `M3`, `HOME`.
The J7's PMIC regulator (S2MPU05) is in the built-in `s2mps11` driver. Booted only in QEMU. Not checked: that the Samsung and Xiaomi boot loaders accept it
(boot.img, DTB packing), panels staying lit, battery and charging, Wi-Fi firmware, Pi 5 HDMI (`vc4` is a module; either `DRM_VC4=y`
or the firmware's simple-framebuffer) and its USB-C gadget.
