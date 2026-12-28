**JB-Reborn is now called Unimalade** (universal + marmalade). Android 4.2.2 with the ART runtime that runs many apps made for Android 5 to 10.

This is a **source release**: no ready images, and no files from Samsung. How to build: `docs/BUILD-ART-IMAGE.md`; other devices: `docs/PORTING.md`.

### New since 2026-12-18
**Phone (Samsung GT-I8200, 1 GB RAM)**
- **Windows** (off by default): split screen with a divider, free windows with a title bar, a taskbar for large screens.
- **A web engine of today** (Cromite 153) for the apps you choose, beside the WebKit of 2012. Optional; it needs 30 to 50 MB more memory per app and has no sandbox for web pages.
- **"Ten"**, a second look beside Holo: the design of Android 10, light and dark.
- **Apps stay open:** 12 instead of 4 in our test. Going back to Aurora Store takes 0.4 s instead of 2.7 s, and it uses 55 MB in the background instead of 91 MB.
- Current video players work better: changing the video surface (full screen), and decoding to a surface.
- More than 25 small differences to Android 10 that crashed apps are fixed.
- Security: sizes of graphics buffers from other processes are checked (CVE-2015-1474, CVE-2015-1528); forged certificate chains are refused ("Fake ID").

**64-bit and PC (experimental)**
- arm64 and x86_64 builds on kernels 3.18, Linux 7.4 and Google's GKI 5.15 to 6.18, with 4 and 16 KB pages, and free Mesa graphics.
- An image that starts a PC from a USB stick. It reached the home screen on a first real laptop (Intel N4020), but **very slowly**: that image draws everything with the processor. Graphics drivers are the next step.

### State (source commit @SHA@)
- Image r170 on the phone: 10,831 self-test checks pass. One check stopped because of a mistake in the test itself; it is fixed.
- 322 of 375 open-source apps start cleanly in the emulator (r169).
- The sources already hold 8 more fixes (AC255) that have only been tested in the emulator.

### Files
- `jbr-patches-*.tar.gz`: our commits for every AOSP project, the overlay and the kernel patches
- `aosp-art.diff.xz`: the ART tree as a diff against the patched AOSP 4.2.2
- `jbr-default-manifest.xml`, `jbr-local-manifest.xml`: manifests for `repo`

This is a hobby project for old devices. Back up your phone, EFS included, before you flash anything.
