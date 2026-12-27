# Cromite as browser and WebView

Decision (user, 2026-12-22): Cromite replaces both, instead of the Rust engine ([BROWSER-PLAN.md](BROWSER-PLAN.md)).
Cromite is a GPL-3.0 Chromium fork. Phone: GT-I8200, ART image of 2026-12-22, 4.2.2 / kernel 3.4.5, ARMv7.

**State: installed, does not start.** No page has been loaded, so rendering, memory in use and process survival are unmeasured.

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
