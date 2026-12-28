# Apps and media for the 64-bit images (arm64, x86_64) — 2026-12-28

## Commands
```
scripts/a64/rom/apps-apks.sh           # once: APKs with every screen density + our small browser (15 min)
scripts/a64/rom/build.sh               # as before (A64_GFX=1, arm64 also A64_WEBVIEW=1); image.sh now takes rom/apps.sh
scripts/a64/gfx/image.sh ; scripts/a64/webview/image.sh      # as before (the second adds Browser.apk)
scripts/a64/rom/precompile.sh SERIAL ISA IN OUT              # boot.oat + app code into an image, from a running VM of it
```
Own trees of this round: volume jbr-a64 `/work/apps` and `/work/x64/apps` (`A=/work/apps/rom OUT_DIR=/work/apps/rom-out
M4=m4-slow`), overlay volume `jbr-apps-o32` over jbr-out-art.

## Compared with the phone image r170
| what | 64 bit now |
|---|---|
| Launcher, Settings, SystemUI, Contacts/dialer, Calendar, Clock, Calculator, HTMLViewer, installer, providers | there before; now with pictures for every density |
| added: Gallery, Music, LatinIME, OpenWnn, PinyinIME, Email + Exchange, DocumentsUI, ExternalStorageProvider, Downloads, SoundRecorder, Search, screensavers (BasicDreams, PhotoTable), LiveWallpapersPicker, Provision | built; native code for Gallery, keyboards |
| added: F-Droid, Aurora Store, microG (GmsCore, GsfProxy, FakeStore) | as the phone has them; not the Aurora ARMv7 device profile |
| added: Browser | arm64: our own small one on Cromite's web view (`rom/browser/`); x86_64: none (no web view) |
| added: media stack | mediaserver, stagefright, scanner, sounds, ringtones, FUSE `sdcard` daemon |
| camera | app part is in Gallery2; CameraService finds no HAL, so the launcher entry is switched off by itself |
| not for these targets | Phone (com.android.phone), Mms, VoiceDialer, BCR (no modem support, the J7 included), NFC, Bluetooth, FM, Samsung parts, DrmProvider, VpnDialogs, backup helpers, Development |
| not there, needs native code that 64 bit lacks | live wallpapers (all six use RenderScript: no 64-bit compiler in 4.2.2), HEVC and VP9 decoders (ARM-only sources), Pico TTS (not built), MusicFX (no effect libraries), VideoEditor (not built), Browser of the ROM (WebViewClassic) |
| fonts, permissions | fonts as before (the phone's `emoji18.bin` not added); `image/features.xml` |

Codecs built: AAC, MP3, Vorbis, Opus, AMR-NB/WB, G.711, FLAC encoder, H.264, H.263, MPEG-4, VP8, raw, encoders.
Tried: MP3, AAC, Vorbis (no error; 3 s file), WAV, H.264 + AAC video. Not tried: Opus, AMR, FLAC, H.263, MPEG-4, VP8, recording.

## 64-bit bugs found (all in `rom/hand-native.py`)
| fault | cause |
|---|---|
| H.264 decoder killed mediaserver | `data[-width]`, `above[6-i]` with unsigned width/i |
| AAC decoder looped for ever | 64-bit `LONG` (the library handles x86_64 only) and gcc 4.9 `-O2`; now `-O1 -fno-strict-aliasing -fwrapv` |
| Gallery died on video thumbnails | `MediaMetadataRetriever` JNI put the object's pointer through an `int` (the converter does not see explicit casts) |
| FLAC would crash | its config has 32-bit pointers in `memory.c` |
| Gallery missing from the app drawer | Launcher2 drops it when Gallery disables its camera parts; `image/first.sh` kills the launcher once (`am force-stop` there made AMS start Home in an endless loop on the PC image: black home) |

**Fixed (2026-12-28): `Bitmap.compress(JPEG)` crashed on 64 bit.** libjpeg, not Skia: `external/jpeg/jccolor.c` has a fast
copy for 3-component input with `typedef unsigned long UINT32`, 8 bytes on LP64, so it overran the heap. Skia feeds libjpeg
YCbCr (`WE_CONVERT_TO_YUV`), which takes that path; the earlier host test used RGB, which does not. Fix in
`rom/hand-native.py` (`unsigned int`). Proof in the arm64 VM and on the J7: 43 of 43 compressions (ARGB_8888 and RGB_565,
quality 0/50/100, widths 1 to 1280, a noise picture) decode to the right size and colours
(`artifacts/scratch/a64/dbg/jpeg/t/J.java`); Gallery shows album and grid thumbnails (`dbg/jpeg/gallery.png`,
`gallery-grid.png`). ASan on arm64 with the YCbCr call: overflow before, clean after.

## Web view on x86_64: the choices (nothing downloaded)
Cromite publishes no x86_64 WebView.
1. Android's own prebuilt from `android.googlesource.com/platform/external/chromium-webview` (official, has x86_64): needs
   the linker work of `scripts/a64/webview/build-bionic.sh` for x86_64 and a check of the version's licence and size.
2. Build Cromite's or Chromium's `system_webview_apk` for x64: about 100 GB of disk and several hours on 16 cores (Chromium's
   published needs, not measured here). More than the 40 GB allowed on the test laptop.
3. Cromite's browser app `x64_ChromePublic.apk` (brings its own engine): a browser, but no web view for other apps.

## First start
`precompile.sh` puts boot.oat and the apps' code in the image (VM does the compile; microG interpret-only). arm64 VM:
zygote at 11.5 s instead of 17 s and nothing compiles. The image grows by about 320 MB unpacked; the RAM is the same, since
the same code would lie in `/data` (RAM on the J7). On a kernel without FUSE `/sdcard` is a plain bind mount and apps cannot
read each other's files: build the J7 kernel with `CONFIG_FUSE_FS=y` (x86_64: now in `kernel74-x86_64.fragment`).

## Sizes and memory (arm64 VM, 2 GB, llvmpipe, GKI 6.18, about 30 s after boot)
| image | compressed | MemAvailable | dalvik-cache in `/data` |
|---|---|---|---|
| before (`/work/p16/gfx/out`) | 96 MB | 1357 MB | 50 MB used on /data |
| new apps | 294 MB | 764 MB | 225 MB used on /data |
| new apps + web view + browser | 389 MB | not measured | - |

Where it goes: GmsCore (108 MB apk, 42 MB libraries, 127 MB compiled code if not interpret-only), F-Droid and Aurora code,
the pictures of all densities. On a 2 GB board with the system in RAM this is the price of the set; leaving out microG would
give back the most.

## Corpus
First 40, arm64 with the web view (`corpus/run-a64-apps-40.json`): 35 clean, 1 ABI; the same apps in `run-a64-wv-full`: 35
(none lost). That run had the images before the codec and JPEG-test changes.

## The J7's root file systems (`artifacts/scratch/a64/j7-apps/<variant>/`, made by `mk.sh`, a copy of `devices/mkimage.sh`)
`apps` (precompiled), `apps-web` (web view and browser, compiles at boot), `apps-small` (smallest). Rebuilt 2026-12-28 11:22
with the JPEG fix. `apps-small` runs on the phone (`DEVICES-MAINLINE.md` section 1.0); without a web view, microG crashes
when it opens its Google sign-in page (People and Calendar ask for an account): "Library webcore not found".

## x86_64
Built the same way (`/work/x64/apps`), tested emulated on the Mac only (the KVM machine was unplugged): the test image
boots to the launcher at 1280x800, drawer, FUSE `/sdcard`, mediaserver. Under emulation the watchdog killed system_server
once during the first boot (no `ro.jbr.slow` in the test image). No app-by-app test, no sound, no corpus, no F-Droid there.
**2026-12-28 10:42: image rebuilt with the JPEG fix** (only `libjpeg.so` swapped in the precompiled initramfs, then
`x86-disk.sh`; sha256 `5f39cdd6...`; **not booted**). The previous one is `unimalade-x86_64-apps1.img`. The x86_64 native
output tree `x64/apps/rom-out` in the volume was disturbed by a build started without `A64_SUB=x64`: use a new `OUT_DIR` for
the next x86_64 build.

The image of before, `unimalade-x86_64-apps1.img` (1.0 GB file, 667 MB used; 521 MB EFI part, was about 150 MB; sha256
`ce4782ddfbd994edd308ea1c4e75da1308445da1a4958da8360cf4fe621db7ca`) has boot.oat and the app code; the earlier image is
`unimalade-x86_64-gpu1.img`. As a USB stick under UEFI (emulated, virtio display): home, then the drawer with Gallery and
without the Phone icon (`apps-shots/pc.png`, `pc-drawer.png`). On the firmware framebuffer (`-vga std`) the emulation
showed a black home, but that run still had the `am force-stop` loop: not repeated since. The kernel now has `CONFIG_FUSE_FS=y`.

## Screenshots (`artifacts/scratch/a64/apps/`)
`sheet.png` (15 apps started), `shots/drawer.png`, `shots/video.png`, `shots/keyboard.png`, `shots/music-play.png`,
`shots/photo-open.png`.
