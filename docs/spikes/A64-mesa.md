# A64: Mesa OpenGL ES over DRM/KMS on the arm64 image (2026-12-27)

Test target only, opt-in: without `A64_GFX=1` the build and the image are as before. Proven in the VM (Google's 6.18 GKI,
virtio-gpu, no 3D on the host side); no real GPU was touched.

## Commands
```
docker build -t jbr-a64-gfx -f scripts/a64/gfx/Dockerfile scripts/a64/gfx     # once; takes the NDK out of image jbr-spdf-ndk
# downloads (table below) into artifacts/scratch/a64/gfx/dl/; git clone VROOOM into artifacts/scratch/a64/gfx/vrooom
scripts/a64/gfx/run.sh llvm.sh       # LLVM for llvmpipe, about 15 min
scripts/a64/gfx/run.sh libdrm.sh
scripts/a64/gfx/run.sh mesa.sh       # Mesa, about 10 min
scripts/a64/gfx/run.sh vrooom.sh     # only for Zink, 2 min
VM=-gfx A64_GFX=1 A=/work/gfx/rom OUT_DIR=/work/gfx/rom-out sh scripts/a64/rom/build.sh   # hwui + gralloc; own trees
scripts/a64/gfx/image.sh             # rom-out initramfs + Mesa -> /work/gfx/out
VM=-gfx ADB_PORT=6880 OUT_DIR=/work/gfx/out GKI=17326263/kernel_aarch64 sh scripts/a64/rom/run-rom.sh
VM=-gfx PORT=6900 OUT_DIR=/work/gfx/out GKI=17326263/kernel_aarch64 scripts/a64/corpus.py gfx-full -j 4
scripts/a64/gfx/run.sh glbench.sh    # then adb push out/glbench and run it
# image.sh makes the Zink image by default (needs vrooom.sh); GFX_DRIVER=llvmpipe scripts/a64/gfx/image.sh for llvmpipe
```
Volume `jbr-a64`, directory `gfx/`: LLVM, Mesa and ROM trees (about 3 GB).

## Choices
| question | choice | why |
|---|---|---|
| how Mesa builds against 4.2.2 | NDK r29 sysroot at API 22 (= bionic 5.1), static libc++, distro clang 19 native in an arm64 container | one library set, no NDK libc++ in the image, no Rosetta |
| loader | 4.2.2's own: `/system/lib/egl/lib{EGL,GLESv1_CM,GLESv2}_mesa.so`, `egl.cfg` "0 1 mesa", `libgallium_dri.so` in `/system/lib` | `ro.kernel.qemu.gles=1`, or the loader forces libagl |
| Mesa platform | `android`, `platform-sdk-version=25` (uses the ANativeWindow function table), `android-stub` for linking | no libnativewindow, no AHardwareBuffer needed |
| drivers in one library | llvmpipe softpipe zink v3d vc4 panfrost virgl | |
| software rendering | pure swrast (`mesa.android.no.kms.swrast=true`): llvmpipe mmaps the ordinary ashmem gralloc buffers | no DRM device in app processes, no new gralloc needed |
| buffers for GPUs and Zink | `ro.jbr.gralloc.dmabuf=1`: gralloc.default allocates DRM dumb buffers, hands out dma-buf fds (tested with llvmpipe and Zink) | 40 lines in the existing module instead of minigbm |
| display | the existing DRM path, now 32 bit with `ro.jbr.gfx=1` (copy per frame) | Mesa gives SurfaceFlinger no RGB565 window config |
| hwcomposer | none | SurfaceFlinger composes with GLES |
| GLES versions | SurfaceFlinger uses ES 1.1 (4.2.2), hwui and apps ES 2; llvmpipe offers ES 3.2 | |
| `ro.opengles.version` | 131072 (2.0) | |

## What had to be changed (and why it broke)
| fault | fix |
|---|---|
| bionic 5.1 lacks `open_memstream`, `memfd_create`, pthread barriers, SysV shm | `gfx/compat.h`, `gfx/mesa.patch` |
| `sync_merge` is "API 26" in the headers; 4.2.2's libsync has it | alias in `libsync.h` |
| emulated TLS (API < 29) has one runtime per library: SurfaceFlinger got NULL from `glGetString` | GLES stubs call `_mesa_glapi_get_dispatch()` |
| 4.2.2's Java EGL keeps `EGLConfig` in an int; Mesa's configs are pointers: every hwui context failed with `EGL_SUCCESS` | Mesa hands out the config ID |
| framebuffer buffers share one fd, offset in the gralloc handle | `u_gralloc_fallback.c` reads it, and says "linear" (Zink) |
| hwui's display list stored pointers as ints | `patches/hwui-pointers.patch` |

`image.sh` stops if a Mesa library imports a symbol that the image does not have.

## Sizes
`libgallium_dri.so` 55.0 MB (LLVM inside), EGL 384 KB, GLESv1 28 KB, GLESv2 70 KB; VROOOM 10.2 MB (Zink only).
initramfs 75.3 -> 95.7 MB compressed (llvmpipe), 100.2 MB with Zink. RSS of SurfaceFlinger / SystemUI / launcher with llvmpipe: 56 / 138 / 153 MB.

## llvmpipe against Zink on VROOOM
`glbench` (640x480 pbuffer, 8 blended textured layers, then 20,000 small draws), 4 vCPUs, three runs each, host also busy:

| | llvmpipe | Zink on VROOOM |
|---|---|---|
| version | ES 3.2 | ES 3.1, warns `VK_EXT_depth_clip_enable` missing ("incorrect rendering will happen") |
| layers, fps | 108 to 138 | 126 to 130 |
| CPU ms per frame | 30 to 33 | 23 to 24 |
| small draws/s | 250,000 | 540,000 |
| process memory | 68 MB | 244 MB |
| first frame after `eglGetDisplay` | 84 to 106 ms | 57 ms |

Composed UI, both on dmabuf gralloc, `am start -W`, 7 cold starts, median, nothing else of ours running (the 32-bit corpus
of another session was):

| | llvmpipe | Zink |
|---|---|---|
| Settings | 341 ms | 179 ms |
| Calculator | 291 ms | 189 ms |
| guest CPU ticks, 7 starts (Settings / Calculator) | 754 / 599 | 1578 / 1310 |
| MemAvailable afterwards | 1349 MB | 1010 MB |

Both wait for the frame to be finished in `eglSwapBuffers` (Mesa's drisw path), so the times compare.
**VM default: Zink on VROOOM** (`image.sh`, `GFX_DRIVER=llvmpipe` for the other one). Equal frame rate, the same corpus,
and apps start 1.5 to 1.9 times sooner. The price: about twice the CPU time, about 340 MB more memory in use, ES 3.1
instead of 3.2, and the warning above about depth clipping. Where memory or CPU counts, use llvmpipe.

Vulkan for apps: not done. It needs Android's loader and `VK_KHR_android_surface`; the `libvulkan.so` shim here only
carries Zink, and is left out of the default image so that apps do not find a Vulkan without windows.

## Corpus
llvmpipe, 4 VMs (`corpus/run-a64-gfx-full.json`, 1346 s): **304 of 375 clean**, 5 ABI, against 292 in
`run-a64-gki618-full.json` (same kernel, libagl). First 40: 33 against 31 (`run-a64-gfx-40.json`).
Gained 13: water_me, wassword, githo, hebrewcalendar, pocketbroomball, simplytranslate, meteoweathergr, fahrraddiebstahl,
sudoku, marswallpaper, dima.defense, radioromania podcasts, tldr. Lost 1: `pl.suve.colorful.android`, an SDL game whose
thread now gets `SIGFPE` (code 6) after it starts; with libagl its screen was nearly black (4 % not black) and counted as
clean. Cause not found. The failures that stay are the ones listed in `A64-corpus.md`, mostly the missing WebView.
Zink on VROOOM, same setup (`run-a64-gfx-zink-full.json`, 1353 s): **305 of 375**; the one difference is the known flaky
`org.solovyev.android.calculator`.
Screenshots: `artifacts/scratch/a64/corpus-gfx/artifacts/shots/`; home and apps: `artifacts/scratch/a64/gfx/{home,a2050,zink,dmabuf}.png`.

## Raspberry Pi 5 and Galaxy J7 2016: what is missing (nothing tried on hardware)
| | Pi 5 | J7 2016 (`j7xelte`, Mali-T830) |
|---|---|---|
| Mesa driver | `v3d` (render node); display is `vc4` KMS | `panfrost`; display `simpledrm` |
| kernel | `DRM_V3D`, `DRM_VC4`, CMA (arm64 `defconfig` + phones fragment; make them `=y`) | `DRM_PANFROST=y`, `DRM_SIMPLEDRM` (`kernel74-phones.fragment` has both) |
| firmware | Pi boot firmware and `bcm2712` DTB; none for V3D | none for Midgard |
| image | `ro.jbr.gralloc.dmabuf=1`, not `mesa.android.no.kms.swrast`, `ro.kernel.qemu` handling for a device | the same |
| code | gralloc and framebuffer open `/dev/dri/card0`: on the Pi the KMS card may be `card1`; pick the card with a CRTC | check that panfrost imports `simpledrm` dumb buffers |

Also for both: scan-out of the GPU's own buffer instead of the CPU copy (page flip), vsync, and ES/EGL fences.

## Downloads (all from the projects' own sites)
| file | bytes | sha256 |
|---|---|---|
| https://archive.mesa3d.org/mesa-26.3.3.tar.xz (sum matches the release notes) | 91813132 | `36d5dd6f96244ceb3ab27e93cd20da63c8c57800151d032955d4d7adc81df025` |
| https://dri.freedesktop.org/libdrm/libdrm-2.4.134.tar.xz | 437244 | `ac5e74d157830eb8bee44c6a6bf3ad49774ef0dd2a72bdad74a8f20308b52a95` |
| https://github.com/llvm/llvm-project/releases/download/llvmorg-19.1.7/llvm-project-19.1.7.src.tar.xz (signature not checked) | 141249332 | `82401fea7b79d0078043f7598b835284d6650a75b93e64b6f761ea7b63097501` |
| https://static.rust-lang.org/rustup/dist/aarch64-unknown-linux-gnu/rustup-init (matches its .sha256); installs rustc 1.101.0 | 20172352 | `62688ed6e38d7331725d3d7d6029811188350be85d74f07f6edf22929a8a9125` |
| https://github.com/google/vrooom, commit `41fdded160a543cc1851887b689d83022b54d8cd`; crates by `Cargo.lock` | | |

NDK r29 (clang 21) comes from the local image `jbr-spdf-ndk`; Debian trixie packages as in `gfx/Dockerfile`.

## Not tested
Checked: without `A64_GFX` a fresh build of this tree boots on 6.18 with `HOME PASS, crashes: 0`.
32-bit builds of the two new ROM patches;
3.18 and 7.4 kernels with this image (3.18 has no DRM device in the VM); rotation, touch, video, YUV buffers; 16 KB pages;
v3d, vc4, panfrost and virgl beyond compiling and linking; long runs and memory growth.
