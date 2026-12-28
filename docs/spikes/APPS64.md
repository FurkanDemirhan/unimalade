# Apps and media for the 64-bit images (arm64, x86_64)

Working notes (2026-12-28). Own trees: volume jbr-a64 `/work/apps` (arm64, A=/work/apps/rom, OUT_DIR=/work/apps/rom-out,
A64_GFX=1 A64_WEBVIEW=1 M4=m4-slow), overlay volume `jbr-apps-o32` over jbr-out-art (APKs with every density).

## State (05:57 UTC)
- arm64 images built and working: all apps, photo, MP3/AAC/Vorbis/WAV, H.264+AAC video, FUSE /sdcard, F-Droid/Aurora/microG,
  web view + browser; corpus 40: 35 clean, same as before. Images: volume `/work/apps/out`, `/work/apps/wv-out`.
- Running: x86_64 native build (`artifacts/scratch/x64/apps-build.log`, volume x64/apps). The KVM machine is not used.
- Next: keyboard/Gallery check, memory, J7 rootfs in artifacts/scratch/a64/j7-apps, x86 image under emulation, docs.
