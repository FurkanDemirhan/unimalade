# Cromite as browser and WebView

Decision (user, 2026-12-22): Cromite replaces both, instead of the Rust engine ([BROWSER-PLAN.md](BROWSER-PLAN.md)).
Cromite is a GPL-3.0 Chromium fork. Phone: GT-I8200, ART image of 2026-12-22, 4.2.2 / kernel 3.4.5, ARMv7.

**State of the browser app: installed, does not start** (the WebView is another matter: section 0). No page has been loaded, so rendering, memory in use and process survival are unmeasured.

## 0c. Default for all apps (AC272, 2026-12-31)

The owner: on by default, and on a low-RAM phone nothing until an app asks. This replaces "The switch" of 0a: the
global choice is now Modern / Old for all apps, the per-app switches turn an app **off**
(`Settings.Global jbr_webview_off_apps`; `jbr_webview_apps` is no longer read). Row AC272 in
`docs/04-backport-and-app-compat.md` has the load points, the two-failed-starts fallback and the costs. Not run yet:
the phone numbers below are from the per-app time; the r182 corpus and self-test judge it.

## 0a. Per app, part of the image, updates (AC253, `artifacts/stage-sAC253/`)

**The switch.** Settings > Unimalade > Apps and compatibility > **Web view**: "Old for all apps" (default), "Modern for
chosen apps", "Modern for all apps", a note on cost and sandbox, and one switch per installed (not system) app. Which
apps make a WebView can only be found by searching every APK's code, so all of them are listed. A changed app is
force-stopped; a changed global choice counts from the next start of an app.
- Store: `persist.sys.jbr_webview` (unset/`0`, `apps`, `true`) and `Settings.Global jbr_webview_apps` (comma list of
  packages). Only the system can write either; an app cannot switch itself or others. Not one property per app: the
  property area holds 247 and the phone already uses 202.
- `WebViewFactory` reads them only when an app makes its first WebView. `com.android.browser` always keeps the old
  engine (it casts to `WebViewClassic`).
- The provider's dex is compiled at boot when the choice is not "old", and in the background when Settings turns it on.

**In the image.** `device/samsung/goldenve3g/webview/Android.mk`: if `prebuilt/webview.apk` exists, the APK goes to
`/system/app` (byte for byte) and the two libraries to `/system/lib`; otherwise nothing changes and the page says that
no modern web view is installed. `scripts/dsh` mounts `artifacts/cromite-webview/phone` there, so the normal chain
(`scripts/cycle/chain.sh`) picks it up: run `scripts/webview/package.sh` once before. `NOTICE` beside it puts the GPL-3.0
text and the source offer into the ROM's licence page.

**A new version.** Put the new APK in `artifacts/cromite-webview/dl/`, change the sha256 in `package.sh` (and `NOTICE`:
version and source tag), run `package.sh`, then: check that `WebViewFactory.jbrProviderSwitches` still finds the
command-line method, run `tests/webviewtest` on the phone, check the linker needs (section 1).

**Update without a flash.** `package.sh` also writes `webview-update.apk` (same key, ARMv7 libraries inside). It installs
as a normal app update over the image's provider (`adb install -r`); uninstalling it returns to the image's copy. An
APK signed with any other key is refused (`INSTALL_FAILED_UPDATE_INCOMPATIBLE`).

**Tested on the phone (r169 + bind mounts, 2026-12-28).** Three apps switched on (CanIWebView, Mather, the test app)
mapped the Chromium 153 library, the unchosen one did not; choice and list survived a reboot; setting the property as
an app's uid is refused. Ac253/Ac239/TenHub self-tests 10/10.

| same app | old | modern |
|---|---|---|
| `tests/webviewtest`, PSS | 18 MB | 47 MB |
| Deine Rechte (`ch.gassenarbeit.bern.your.rights`) | white page, 31 MB | the text shows, 72 MB |

**LibreTube with its switch on** (five openings, no tricks): videos played; in one of them (Sintel, second opening) it
made a Chromium 153 WebView, and that opening ended in ExoPlayer "Source error". The same video then played with the
switch off, and again with it on, both times without any WebView. So the engine is loaded when LibreTube asks for it, but
nothing shows whether YouTube's check passed there, or that the error came from it.

**The simulator cannot run it** (2026-12-28): its software GL is ES 1 only and Chromium 153 crashes in its GPU thread
(`--disable-gpu` does not help), and with `androidboot.jbr_gl=host` SurfaceFlinger segfaults in `libEGL_emulation` (also
in the plain `artifacts/qemu_art` image). The corpus with "modern for all" was therefore not run here; the arm64 run of
section 0 (327 of 375 against 305) is the latest one. Page, compile, update and other-key refusal were tested there.

## 0b. The browser app runs on arm64 (J7, 2026-12-28)

**Cromite 153.0.8010.37 `arm64_ChromePublic.apk` starts and browses on the Galaxy J7 2016** (our 4.2.2 framework, ART 5.1,
kernel 3.18, Mali-T830). APK: the same release as the web view, `artifacts/cromite/arm64_ChromePublic.apk` (URL, size
323,809,949, sha256 in `SOURCE.txt`, git-ignored). `SDK_INT` stays 17, no spoof, `pm install` works.

Why it was not on the devices: the images carry only the engine as a web view; the browser app had been tried once on the
GT-I8200 (section 1) and did not start, and nobody came back to it.

**Seen on the phone:** new tab page, https://example.com, a Wikipedia article, Hacker News, typing in the address bar,
touch scrolling, the Back key, the tab switcher, three tabs, all processes alive after 5 minutes. First run: the screen
asks to accept terms, which was **not** done for the owner: tested with `--disable-fre`
(`/data/local/tmp/chrome-command-line`, removed after), then `pm clear`, so the owner sees the first-run screen.

**What was missing** (in this order):
| stop | fix |
|---|---|
| `libchrome.so` not loaded: `process_vm_readv`, 20 `ASurface*` | exported by `libjbrdlext` (`webview/dlext.map`, `dlext64.c`) |
| crash: `TextView.getTextCursorDrawable()` was null | theme drawable as Android 10 (`TextView`) |
| "GPU process isn't usable": `eglGetProcAddress("eglGetDisplay")` gave a GL forwarder | the loader's own function (`patches/egl-core-names.patch`) |
| same, then null pointers: 256 GL name slots used up; ES 3 context kept as ES 1 | driver's pointer beyond 256; ES 3 uses the ES 2 table (same patch) |
| pages stayed empty: `bindIsolatedService` was a stub | instances of isolated services (`ContextImpl`, `ContextWrapper`, `ActiveServices`) |

**Sandbox: present.** Renderers run in their own isolated UID (99001...), no groups, no capabilities, **seccomp filter on**
(`/proc/PID/status`: `Seccomp: 2`). This is much more than the web view has (none). Lost compared with Android 10: the app
zygote (renderers start from the normal zygote, so they share more with apps and start slower), SELinux's `isolated_app`
domain, and kernel 3.18 gets no security fixes. Isolated instances are a small backport of our own: not reviewed.

**Known faults:** red where the address bar's pill and the new tab page background should be (a theme colour that does not
resolve; not looked into), the first-run button is drawn as an ellipse. Not tried: video, downloads, camera or microphone
prompts, WebGL, a second renderer crash, rotation.

**Cost:** APK 309 MB + 234 MB libraries unpacked in `/data/app-lib` + 10 MB compiled code; profile 172 MB after three
pages (with ad-block lists). Memory with three tabs: PSS about 400 MB (browser 161, GPU 56, four renderers 36 to 52 each),
`MemAvailable` 1.0 GB of 1.8 GB.

**Packaging for an image (not done):** 4.2.2 does not extract libraries of system apps, so either the libraries go to
`/system/lib` and the APK (without `lib/`, signed again, zipaligned, as `scripts/webview/package.sh` does) to
`/system/app`: about 310 MB of `/system` (the J7 has 164 MB free in the 1.4 GB image: enlarge it in `mkext4.sh`); or a
first-boot install from `/system/jbr-apps` as F-Droid: 550 MB of `/data`. The web view and the browser are the same
engine twice (Chromium's "Trichrome" sharing needs Android 10).

**What the 32-bit ROM (GT-I8200) would need; nothing was changed there:**
1. `TextView` and `bindIsolatedService`: in `aosp-art`, they come with the next build.
2. `eglApi.cpp`: the two loader fixes, ported into `aosp-art` (the 64-bit patch file is made against the Mali tree).
3. `libjbrdlext`: `process_vm_readv` and the `ASurface*` stubs are already there; linker RELR and TLS exist since AC117.
4. **Graphics: the open point.** The browser draws in a GPU process that wants OpenGL ES 3; the Vivante driver has ES 2.
   The web view works around it by drawing through HWUI. ES 3 emulation (`persist.sys.jbr.gles3`) for this app: untried.
5. `dex2oat` crashed on this APK with default threads (section 2, step 1).
6. Kernel 3.4 has no seccomp filters: renderers would have the isolated UID only.
7. 400 MB PSS on a phone with 870 MB: do not expect it to be usable.

## 0. Modern WebView proven on arm64; a ready ARMv7 library exists (AC250, 2026-12-27)

**Cromite 153.0.8010.37 draws in our framework on the arm64 test target** (Android 4.2.2 framework, ART 5.1, bionic 5.1,
Mesa/Zink, GKI 6.18). Stage `artifacts/stage-sAC250/` (not merged), arm64 parts in `scripts/a64/webview/`.

**The official `arm64_SystemWebView.apk` also holds `lib/armeabi-v7a/libwebviewchromium.so` (109,008,636 bytes).**
The sections below that say "no 32-bit WebView is published" are wrong for the library: no ARMv7 build is needed.
Static check against the phone image in `jbr-out-art` (its libc, linker-visible NDK libraries and the preloaded
`libjbrdlext`): 666 imports, **0 strong ones missing** (16 weak). It has not been loaded on 32-bit yet.

APK: https://github.com/uazo/cromite/releases/download/v153.0.8010.37-11507ac1061b5ea227806f5e84db5a57df6ccf6a/arm64_SystemWebView.apk,
305,322,500 bytes, sha256 `dcb233a86d58ca922f8aa08dd4216c9158450866286d727a1358e502e935baa3`, GPL-3.0, package
`com.android.webview`, minSdk 29, targetSdk 36. Only in `artifacts/cromite-webview/` (not in git). Shipping it means
offering its source.

### Commands (arm64)
```
sh scripts/a64/webview/build-bionic.sh
M4=m4-wv STAGE=artifacts/stage-sAC250 DIAGS=<rescanned diags> scripts/a64/rom/java.sh
A64_GFX=1 A64_WEBVIEW=1 STAGE=artifacts/stage-sAC250 M4=m4-wv A=/work/wv/rom OUT_DIR=/work/wv/rom-out sh scripts/a64/rom/build.sh
BASE=/work/wv/rom-out OUT=/work/wv/gfx-out sh scripts/a64/gfx/image.sh && sh scripts/a64/webview/image.sh
sh scripts/a64/webview/run-vm.sh NAME          # NET=1: network
```
A changed stage needs a new tree (`A`). `DIAGS`: `syntax.py` over the units whose sources changed since
`artifacts/scratch/a64fw/diags.json`, merged over it; stale diagnostics convert the wrong lines.

### What was missing
| layer | added |
|---|---|
| package | signed again with a v1 signature (release is v2 only, 4.2.2 reads JAR signatures); `lib/` out of the APK, the library in `/system/lib` |
| linker (arm64 5.1) | `DT_(ANDROID_)RELR`, packed RELA (APS2), ELF TLS through TLSDESC, hwcap to ifunc resolvers. The phone's linker has RELR, APS2, TLS since AC117 |
| libc (arm64) | `__cxa_thread_atexit_impl`, eight `__*_chk`; `external/jbr-dlext` preloaded with the NDK stubs and `scripts/a64/webview/dlext64.c` |
| NDK libraries | `libbinder_ndk`, `libaaudio`, `libmediandk` from `jbr-dlext`; AHardwareBuffer stubs fixed (they answered "allocated" and "supported") |
| framework | AwDrawFn over HWUI's Functor, `WebViewDelegate.drawWebViewFunctor`, resources of an app-id (0x7f) package as a shared library, `/system/etc/fonts.xml` (without it no fallback fonts) |
| arm64 platform bug | `eglGetProcAddress` returned NULL for every name the loader did not know (no forwarders outside ARM): `scripts/a64/patches/egl-forwarders.patch`. x86_64 has the same gap |

`SDK_INT` stays 17 and no spoof is used: the glue's newer calls are all behind R-and-later checks
(`scripts/a64/webview/dexrefs.py` lists what the dex references and we lack: newer APIs only).

### Proof (screenshots in `artifacts/cromite-webview/vm/`)
- `url.png`: our test page, 13 of 14: Symbol, Promise, async, fetch, CSS grid, `?.`, BigInt, WebAssembly, class fields,
  Intl, localStorage, crypto.subtle, Worker. WebGL gives no context (software GL).
- `sheet.png` / logs: `Main` (scroll, `saveState`, back, JavaScript interface), three WebViews, dialog, transparent,
  ListView, hardware layer, trim memory and destroy three times: no crash. (`sheet.png` predates two drawing fixes.)
- `net-example.png`, `wiki.png`, `wiki-scrolled.png`: https://example.com and a Wikipedia article over the network,
  fallback fonts, touch scrolling (the VM's names came from `/system/etc/hosts`: the test image has no netd DNS).
- `cjk.png`: CJK wraps. Before the APK was zipaligned it did not, and Wikipedia crashed the renderer: ICU maps
  `icudtl.dat` out of the APK and needs it aligned. **Sign and zipalign** any provider APK.
- `rotated.png`, `resumed.png`: rotation, pause and resume.
- Corpus (4 VMs, 22 min, `corpus/run-a64-wv-full.json`, made just before the zipalign): **327 of 375 clean**, against
  305 in `run-a64-gfx-zink-full.json` (older framework sources). All 21 "no WebView" apps are clean; gained also chiaki
  and cone; the one loss is the flaky `org.solovyev.android.calculator`. `shots/sheet.png`: eight of those apps.
- Memory, arm64 VM (Zink, so every number is large): PSS 242 MB for a one-line page and 269 MB for the test page,
  163 MB for Calculator; 61 threads. A large part is the library itself, which sits in RAM in this image.
- LibreTube: **not tested**. The image has no netd, so ConnectivityManager reports no network and the app stops at
  "Connect to the Internet first", although the VM has one.

### Security: there is no renderer sandbox
Single-process (`isMultiProcessEnabled()` false): the renderer runs inside the app, so a web-content exploit has all of
the app's permissions and data. Android 8+ sandboxes it. Multi-process was not tried. The 41 renderer services are
`isolatedProcess` + `externalService` (API 24). 4.2.2 has isolated UIDs but no external services: binding them would run
them as isolated processes of the WebView package, shared between the apps that bind the same slot, and each costs a
whole process. That needs the `externalService` backport in ActivityManager before it is a sandbox worth the name.
The provider rules of `WebViewFactory` (system package only) are unchanged.

### On the phone (GT-I8200, ARMv7, r167 + AC252 by bind mounts, 2026-12-28)

**It draws.** `artifacts/stage-sAC252/` (not merged). Screenshots in `artifacts/scratch/ac252/`.

- **GLES 2.0:** Chromium 153 has no supported ES 2 mode on Android (`ShouldFallbackToSWIfGLES3NotSupported()` is fixed
  to true there, so compositor and info-collection contexts require ES 3; one log line each at start). No flag or
  software layer is needed all the same: the hardware draw path (AwDrawFn over HWUI) works, raster is in software.
  WebGL gives no context.
- **The crash (SIGBUS in every app, thread Compositor):** Cromite's build aborts when Chromium's dangling-pointer
  detector reports one, and the failed GL start leaves one behind. Chrome releases do not run the detector.
  `WebViewFactory` now adds `--disable-features=PartitionAllocDanglingPtr` after the provider's `create()`
  (members of `org.chromium.base.CommandLine` are renamed, so they are found by type: check this with every new APK).
- **dex2oat:** apps load the provider's dex themselves and may not write `/data/dalvik-cache`, so they interpreted it
  (cold first page 4.2 s, 76 MB PSS). `PackageManagerService.systemReady` now compiles it: 6.1 s on the phone, 6.1 MB
  oat on `/data`. Switched on at run time, it is interpreted until the next restart.
- **CPU and kernel:** NEON is present; nothing failed for lack of 3.4 system calls (no sandbox, so no seccomp);
  no address-space trouble (process 1.1 GB virtual).
- **Works:** local test pages (13 of 14 modern features), Wikipedia, Hacker News, MDN over HTTPS, scroll, alert /
  confirm / prompt, keyboard input, back and forward, rotation, pause and resume, two and three WebViews, dialog,
  transparent, ListView, hardware layer, trim memory and destroy.
- **Memory short** (a page allocating 16 MB steps): background apps were killed first, then the app at about 700 MB,
  by the low-memory killer; no native crash, the system stayed up.
- **LibreTube:** three videos played (one with the stock WebView, two with the property on) without LibreTube making
  any WebView, so the earlier `Symbol is not defined` failure did not occur and Cromite was **not** exercised by it.

#### Numbers (one phone, a few runs: rough)

| | stock WebKit | Cromite, compiled |
|---|---|---|
| local page, first view after `drop_caches` (`am start` to page finished) | 0.7-0.8 s | 1.9 and 4.2 s (two runs) |
| local page, later starts | 0.3-0.4 s | 1.1-1.3 s |
| PSS, one local page | 20-22 MB | 55 and 72 MB |
| MemFree+Cached taken by that page (one sample) | 5 MB | 28 MB |
| PSS, a long Wikipedia article | does not load ("Webpage not available") | 99 and 121 MB |
| Wikipedia, first view / later (network) | - | 7.5-11 s / 5.6-6.2 s |
| scroll, local page (frame interval median / p90) | 16.5 / 16.8 ms | 16.6 / 33 ms |
| scroll, Wikipedia | - | 17-33 / 33-50 ms |

`/system`: partition 1,557,504 KB (1.49 GiB), about 499 MB used now; the provider adds about 118 MB (APK 14 MB, library 104 MiB):
there is room. `/data` gets 6 MB of oat.

#### Security, plainly
The WebView runs inside the app that shows the page. A page that breaks Chromium gets everything that app has: its
logins, files and permissions. Android 8 and later put the page in a locked-down process; we do not. The stock WebKit
of 2012 has no such wall either and 14 years of unfixed holes, so for web pages from outside Cromite 153 is still much
the safer one, as long as somebody keeps updating it.

#### Recommendation (2026-12-28)
**Ship it in the image, off by default, and let the owner choose apps in Settings > Unimalade** (done: section 0a). Reasons on 1 GB: a trivial page costs 35-50 MB more and starts
2 to 4 times slower, and many apps hold a WebView only for a licence page or an advert. A global switch can ship first.
Make it the default for all apps only after a 32-bit corpus run with it on and some weeks of daily use.

#### Packaging (release build)

`scripts/webview/package.sh` makes `artifacts/cromite-webview/phone/{webview.apk, lib/*.so}` from the official APK
(sha256 checked): `lib/` out, v1 signature with our own key, zipaligned. Image: `webview.apk` to `/system/app`
(prebuilt, `LOCAL_CERTIFICATE := PRESIGNED`, not signed again by the build), the two libraries to `/system/lib`.
**Not yet in any device makefile.** The key is `artifacts/keys/webview.{pk8,x509.pem}` (git-ignored, made on first use):
every later provider must carry the same signature, so **the owner should keep a copy off this disk**. The AOSP test
key is not used (anyone has it: they could sign an "update" of a system package that runs inside every app).

#### Test by bind mounts (a reboot undoes all of it)
`artifacts/scratch/ac252/on.sh` (APK over `/system/app`, library over `/system/vendor/lib`, the two native libraries),
then with the framework stopped `on2.sh` (jars and boot image), `setprop persist.sys.jbr_webview true`.

## 1. Browser test on the phone (2026-12-22)

APK `artifacts/cromite/arm_ChromePublic.apk` (URL, version and sha256 in `SOURCE.txt` there): 153.0.8010.37, `org.cromite.cromite`,
243,688,960 bytes, hash equals the GitHub digest. `minSdk 29`, `targetSdk 36`; `libchrome.so` is 165 MB.

| check | result |
|---|---|
| space | `/data` 3 GB free before and after (`df` rounds to 1 GB) |
| install | OK, `pm install` 71 s (+44 s push); libraries extracted to `/data/app-lib` |
| dex2oat | **crashes** after 14 s: `art/runtime/mirror/class.cc:83] Check failed: old_exception.Get() != nullptr` (2 of 2 runs with default threads). With `-j1`: OK, 21-23 s, 10.5 MB oat (3 of 3; test output deleted, so the app still has no oat) |
| launch | **crashes** in `Application.attachBaseContext`: `UnsatisfiedLinkError ... library "libbinder_ndk.so" not found`, then the app's own "launch failed" process |
| Java API | 3 public members up to API 29 missing: `ActivityManager.RecentTaskInfo.baseActivity`, `TextClassifier.destroy`, `TextClassifier.onSelectionEvent`. Hidden APIs and reflection are not scanned |

The SDK spoof was not set: the native load fails first. The property for this package is `persist.sys.jbrsdk.ac757390`.
Screenshots, filtered log and gap lists are in `artifacts/cromite/`.

### What `libchrome.so` needs that the ROM lacks

1. **Linker: RELR.** It has `DT_ANDROID_RELR` (147,664 bytes). Our linker reads APS2 but not RELR and would skip it silently.
2. **Linker: ELF TLS.** `PT_TLS` of 1,780 bytes, 128 `R_ARM_TLS_DTPMOD32` relocations, `__tls_get_addr`. Dynamic model only.
3. **`libbinder_ndk.so`** does not exist: 37 symbols (15 `AIBinder_`, 18 `AParcel_`, 4 `AStatus_`).
4. 8 `AMEDIAFORMAT_KEY_*` data symbols (`libmediandk`), `__cxa_thread_atexit_impl`, `__fwrite_chk`,
   `__system_property_read_callback`.

## 2. Browser plan (each step needs the one before, except 1)

| # | step | test |
|---|---|---|
| 1 | dex2oat: find the race behind `class.cc:83` (some class goes to `kStatusError` with no exception pending); fallback: installd passes `-j1` for big APKs | install Cromite: oat appears in `/data/dalvik-cache`, no `background dex2oat failed` |
| 2 | Linker: `DT_ANDROID_RELR` | small NDK library linked with `--pack-dyn-relocs=relr` loads and reads its relocated pointers |
| 3 | Linker: ELF TLS (module ids, `DTPMOD32`/`DTPOFF32`, `__tls_get_addr`, per-thread blocks freed at thread exit) | NDK library with `__thread` data gives right values on two threads, then `dlclose` |
| 4 | Stub `libbinder_ndk.so` (calls return failure) and the 12 other symbols in the `scripts/art/libc-compat` shim | re-run the symbol comparison: 0 missing; `System.loadLibrary("chrome")` succeeds |
| 5 | `setprop persist.sys.jbrsdk.ac757390 29`, then fix what the launch shows, one crash at a time | first-run screen, then the main window |
| 6 | Load example.com, a Wikipedia article, a JavaScript-heavy page | screenshots; `dumpsys meminfo` per process; all processes alive after 10 min |
| 7 | Ship through the first-boot installer (`/system/jbr-apps`, AC44), with the property set by default; retire stock Browser only after 6 | clean flash: Cromite installed, starts, opens a link from another app |

Step 7 does not use `/system/app` because 4.2.2 does not extract native libraries for system apps.
Unknown until step 5: isolated renderer processes, the app zygote it declares, syscalls newer than kernel 3.4 (seccomp,
`memfd_create`, `getrandom`), and whether Vivante GLES 2.0 is enough for Chromium 153 (try `--disable-gpu` if not).
Native code reads the real `ro.build.version.sdk` (17); the spoof changes only the Java `SDK_INT`.

## 3. WebView

### Building ARMv7 SystemWebView (not started; build files read 2026-12-27)

- Version: `build/RELEASE` = 153.0.8010.37; 333 entries in `build/cromite_patches_list.txt`, applied over Chromium.
- Cromite publishes **no 32-bit WebView**. Its CI (`build_cromite.yaml`) builds `system_webview_apk` for arm64 only; for
  `arm` it builds the browser only. We would be the only testers of that configuration.
- Command, adapted from the CI's arm64 step:
  `gn gen --args='target_os="android" target_cpu="arm" <build/cromite.gn_args> system_webview_package_name="com.android.webview" enable_trybot_verification=false' out/arm_webview`,
  then target `system_webview_apk`. `cromite.gn_args` alone names the package `org.cromite.webview`; our
  `WebViewFactory.PROVIDER_PACKAGE` expects `com.android.webview`. It also turns on PGO (profiles are downloaded).
- Host: Ubuntu 22.04 with i386 multilib (`install-build-deps.sh --lib32` and `--android`, `tools/images/build-deps`).
- Disk and RAM: [Chromium's requirements](https://chromium.googlesource.com/chromium/src/+/main/docs/android_build_instructions.md)
  are 100 GB disk and 8 GB RAM, over 16 GB recommended. Our Colima VM has 20 GiB RAM, but on 2026-12-27 only 56-74 GB of its
  200 GiB disk were free: grow it (restarts the VM) or remove volumes first.
- **32-bit x86 helpers.** A 32-bit target builds and runs 32-bit x86 host tools (V8 `mksnapshot`, `torque`,
  `bytecode_builtins_list_generator`, `gen-regexp-special-case`; Cromite's `tools/images/test32bit` image exists to run
  the last three). Rosetta cannot run them: the VM needs a `qemu-user` i386 binfmt entry (slow, untested with
  Chromium), or the build runs on a real x86_64 Linux machine.
- Time: not measured anywhere we can use. The CI job's limit is 24 h. Guess for this Mac: a day or more.

### Chromium 153 needs a different draw path and SDK 29 code (2026-12-27)

- **AwDrawFn only.** At tag 153.0.8010.37 `AwGLFunctor` is gone; the glue passes
  `WebViewDelegate::drawWebViewFunctor` to `AwDrawFnImpl`. Our `plat_support` serves only the old DrawGL functor
  (Chromium 74). Needed before any 153 page shows: Android 10's `draw_functor.cpp` (its GL mode) on top of 4.2.2's
  `Functor`, plus `drawWebViewFunctor` in `WebViewDelegate`, and `WebViewFactory` must stop refusing by SDK level.
  The provider accepts an older host table version (`draw_fn.h` is version 4; A10 gives 2).
- **SDK level.** `default_min_sdk_version = 29`, so R8 drops every "below 29" branch: the code assumes Android 10 APIs
  and no longer asks. The `SDK_INT` checks seen in the glue are for R, V and later, which 17 answers correctly (the
  whole APK was not scanned). `SDK_INT` **cannot be answered for the WebView classes alone**: it is a static field of a
  boot class, and ART resolves the boot class path before the provider's loader. The choices are the existing
  whole-process spoof or a patch in our own Cromite build. Native code reading `ro.build.version.sdk` still sees 17.

### What 4.2.2 needs to host it

| piece | 4.2.2 today (`aosp-art`) | needed (Android 10 reference) |
|---|---|---|
| provider loading | `WebViewFactory` hard-wired to `WebViewClassic` | load a fixed package with `createPackageContext(CODE\|IGNORE_SECURITY)`, `System.loadLibrary`, `WebViewChromiumFactoryProviderForQ.create(WebViewDelegate)`. Skip the update service, RELRO sharing and WebView zygote |
| classes | no `WebViewDelegate`, `TokenBindingService`, `JsDialogHelper` | add them; bring `WebView`, `WebViewProvider`, `WebViewFactoryProvider` up to A10 |
| resources | no shared-library resources (no `DynamicRefTable`) | the A10 WebView APK has **package id 0x00**: backport id assignment, reference rewriting and `addAssetPathAsSharedLibrary`. Likely the largest item |
| drawing | HWUI `Functor` with `kModeDraw`/`kModeProcess`, `callDrawGLFunction` | `libwebviewchromium_plat_support.so`: `AwDrawFn` table over `Functor`, plus a context-destroyed hook. Chromium 153 has `AwDrawFn` version 4 and still checks for older hosts (A10 gives 2) |
| SDK level | apps see 17; the WebView runs inside their process | Chromium 153 assumes 29. The per-package spoof would have to apply to every WebView user. **Biggest unknown** |
| native loading | gaps of section 1 | steps 2-4 above, shared with the browser |

Details of the Java side: [WB3-feasibility.md](spikes/WB3-feasibility.md). Its "19 classes / 29 methods missing" for the A10
WebView is now 0 in the public API (re-scanned today; hidden classes such as `WebViewDelegate` are still absent).

### Hosting state (AC239, `artifacts/stage-sAC239/`, not merged)

Chromium 74 loads and draws on a hardware-accelerated window. On GL drivers without cross-thread EGLImage sharing
(`EGL_KHR_fence_sync`, `EGL_KHR_image_base`, `EGL_KHR_gl_texture_2D_image`, `GL_OES_EGL_image`) Chromium draws a bitmap
and paints its background over it (white page); the framework then gives the WebView a software layer. The simulator's
GL bridge is such a driver (it misspells the third name `..._2d_image`). Whether the phone's Vivante driver lists all
four is not checked. See `STAGE.txt`.

### Prebuilts to prove hosting before building

- The browser APK holds **no WebView**: no `com.android.webview.chromium` or `android_webview` classes.
- **Already on disk:** A10's Chromium 74, `artifacts/webview-a10/chromium-webview/prebuilt/arm/webview.apk` (36 MB, ARMv7,
  `minSdk 21`, no missing strong native symbol per WB3). It has none of the RELR/TLS problems: use it first.
- **Modern, not downloaded (needs the user's OK):** `webview.apk`, 98,156,871 bytes, from
  [LineageOS/android_external_chromium-webview_prebuilt_arm](https://github.com/LineageOS/android_external_chromium-webview_prebuilt_arm)
  (Git LFS), Chromium 159.0.8154.80 of 2026-12-05. Its `minSdk` and linker needs are unchecked.

### WebView plan

| # | step | test |
|---|---|---|
| W1 | Provider loading, `WebViewDelegate`, interfaces, behind an off-by-default property; stock WebView stays | property off: selftest and corpus unchanged. On: the A10 provider class loads |
| W2 | Shared-library resources | the APK's strings resolve through the host app's `Resources` |
| W3 | plat_support and the draw functor | a test app shows a Chromium 74 page, scrolls, survives pause/resume |
| W4 | Browser steps 2-4 done: swap in the LineageOS 159 prebuilt | same test; note what SDK 17 breaks |
| W5 | Only if W4 works: build Cromite's ARMv7 WebView | same test, then corpus and memory per process |

## 4. Risks

- RAM: about 850 MB total. Chromium 153 with a renderer process may not survive; nothing is measured yet.
- A Chromium 74 WebView is years out of security fixes: a hosting test only, never shipped.
- Every new Cromite can ask for newer platform features; pin one version that works.
- GPL-3.0: shipping Cromite in the ROM means offering its source.
- A linker mistake in TLS or relocations crashes any app, so steps 2-3 need the corpus run.
