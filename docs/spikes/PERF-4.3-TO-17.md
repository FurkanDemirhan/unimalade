# PERF-4.3-TO-17 — Android performance improvements 4.3 to 17 (research spike)

> Written by a Haiku subagent (2026-12-26, from web page summaries). Checked by a Sonnet subagent on 2026-12-27 against our code, the reference trees and the cited pages. The ranking section is checked; table rows are checked where the Checked column says so.


Status: research and check done (no source changed, nothing built). Tables are newest version first.
Scope: speed, app start, smoothness, memory, storage, battery, boot, ART, graphics, binder, kernel, bionic, system_server.
Rule: no source changed, nothing built, no device touched. "not verified" = could not check a source.

Columns: improvement | what it does | where it lives (AOSP project/path or commit) | gain claimed by its source (with source) | port size S/M/L/XL | useful for (phone / arm64 / both / no) | our status (done / partly / stub = API exists and does nothing / missing / not applicable / not wanted) | source link | checked (code = our tree searched; page = linked page; A17 code = `ref/android-17`).

## Check summary (2026-12-27)

- **Rows:** all 114 checked (statuses against our code or the tracker, links by script). Every row got a Checked column. **92 rows said missing, partly or unknown; 50 of them got a different status** (54 %); 13 rows added; 0 table rows deleted (rows that do not apply are marked "not applicable" or "not wanted"). Of the old top 15, 13 left the ranking (done, no gain here, or not wanted).
- **Source links:** all 64 section anchors were invented (the pages load, the `#...` part does not exist); they are replaced by real ones or removed. 2 quotes were misworded (rows `ApplicationStartInfo`, quick install), both fixed. Random third: 22 of 35 links had a broken anchor; the claim itself matched the page.
- **Traps found in our tree:** several APIs exist only as empty compat stubs (`setDontKillApp`, `setRequireUserAction`, PiP, sustained performance, `SOC_MODEL`, frame stats). A class being there says nothing about the feature.
- **Biggest miss of the research:** our framework never tells ART that a process is in the background (phone rank 1).

## Checked ranking (2026-12-27, replaces the two older top lists)

Gains below are estimates, not measurements. No source gives a number for any of them on a phone like ours.

**Rule behind the ranking:** apps see `SDK_INT` 17 (D-006; the raise-by-minSdk switch is off, D-040). A new app API speeds up only apps that call it without a version check, so API-only items gain about nothing. What counts is work inside the platform.

### Phone (2x A9, 1 GB, kernel 3.4)

| New rank | Candidate | From | Size | Status in our code | Expected gain (estimate) | Evidence (checked in code) |
|---|---|---|---|---|---|---|
| 1 | Tell ART when a process goes to the background: heap compaction, less heap growth, native-heap trim, monitor deflation | 5.0 | S | **missing** | a few MB per cached app; not measured | `VMRuntime.updateProcessState` has no caller (only its declaration, `aosp-art/libcore/libart/src/main/java/dalvik/system/VMRuntime.java:301`), so `ref/android-5.1/art/runtime/gc/heap.cc:673` never runs and every process stays "jank perceptible" (`heap.cc:158`) |
| 2 | Compile while idle and charging | 7.0 | M | **missing** | faster installs without slow apps later; less compile work while the phone is in use | installd compiles at install (`aosp-4.2.2/frameworks/base/cmds/installd/commands.c:763-780`), profile recompile only at app start (`PackageManagerService.java:3606-3631` in aosp-art); no idle job |
| 3 | Load native libraries straight from the APK (`extractNativeLibs=false`) | 6.0 | M | **missing** | storage: no second copy of the `.so` files for apps that ship them uncompressed | no `extractNativeLibs` anywhere in our trees; reference `ref/android-7.1/frameworks/base/core/java/android/content/pm/PackageParser.java:347` |
| 4 | Display-list reordering and merging (and multi-threaded path drawing) | 4.3 | L | **missing** | fewer GL state changes; scrolling is already near 16.5 ms, so measure overdraw and GPU time first | no `DeferredDisplayList` in `aosp-art/frameworks/base/libs/hwui/`; https://developer.android.com/about/versions/jelly-bean (4.3) |
| 5 | Make alarm batching the default for targetSdk 19+ | 4.4 | S | done, opt-in | fewer wakeups with the screen off | `AlarmManagerService.java:261-275` (`jbr_alarm_batching`); a default change is an owner decision (D-012) |
| 6 | Hold broadcasts for cached apps | 14 | M | missing | less wake-up of cached apps; compat risk, opt-in only | no deferral in our ActivityManagerService; https://developer.android.com/about/versions/14/behavior-changes-all |
| 7 | Newer SQLite (we have 3.22.0) | 10 to 17 | S-M | partly | unknown, no number | `aosp-art/external/sqlite/dist/sqlite3.h` |

**What happened to the old 15:** 1 install-time compile: mostly done (A79, A93, A95, `fast_install`), the open part is new rank 2. 2 mallinfo trigger: dropped, about no gain here (bitmaps are Java arrays, nothing calls `registerNativeAllocation`, and `mallinfo` on our dlmalloc walks the whole heap; Android 10 uses jemalloc). 3 alarm batching: new rank 5. 4 cache quota: partly done (`commands.c:352-386`), apps on SDK 17 do not call it. 5 implicit broadcasts: not wanted (tracker 7.0, D-012). 6 `ApplicationStartInfo`: diagnostic only. 7 Frame Metrics: done (AC146). 8 `PrecomputedText`: class done, off-thread part absent, no gain for apps on SDK 17. 9 bitmap reuse: `reconfigure` done, `inBitmap` still needs the exact size (`core/jni/android/graphics/BitmapFactory.cpp:243`), same reason. 10 `AnimatedImageDrawable`: exists, decodes on the UI thread. 11 app archiving: needs a store that calls it. 12 JobScheduler: done (AC214). 13 JNI 2.5x: needs the ART 13 base, size XL not L. 14 TLS 1.3: done (AC186, tested on r129). 15 ADPF hints: no HAL.

### Modern hardware (arm64, Pi 5, PC)

| Rank | Candidate | From | Size | Status | Note |
|---|---|---|---|---|---|
| 1 | Userspace low-memory killer (`lmkd` with PSI) | 9, 10 | M | **missing** | mainline kernels have no in-kernel low-memory killer since 4.12 (`docs/spikes/A64-kernel74.md:42`): only the kernel OOM killer is left |
| 2 | Process state to ART (phone rank 1) | 5.0 | S | missing | same code |
| 3 | RenderThread | 5.0 | XL | missing (tracker 5.0) | largest smoothness change between 4.3 and 17 on multi-core |
| 4 | Freeze cached apps | 11 | M-L | missing | needs the cgroup v2 freezer, so not kernel 3.4; https://source.android.com/docs/core/perf/cached-apps-freezer |
| 5 | Compile while idle and charging (phone rank 2) | 7.0 | M | missing | same code |
| 6 | JIT with profiles | 7.0 | XL | partly (A90 to A94 profile-guided AOT) | ART 5.1 has no `runtime/jit/` |
| 7 | Concurrent copying and generational GC | 8, 10, 17 | XL | missing | needs a new ART (read barriers or userfaultfd); ART 5.1 already does young-object "sticky" collections |
| 8 | 16 KB pages | 15 | - | **done** on the arm64 target (D-043) | not a phone item |
| 9 | Vulkan | 7.0 | XL | missing | needs loader and Mesa driver on the Pi |
| 10 | Lock-free `MessageQueue` | 17 | M-L | missing | only apps with targetSdk above 36 get it (`CombinedDeliMessageQueue/MessageQueue.java:79`); breaks reflection |

Removed from the old modern list: JNI 2.5x (rank 7 covers it: new ART), TLS 1.3 (done), sustained performance mode (a stub here; a governor setting does the same), ADPF and adaptive refresh (no hardware support on any target).

### The three best phone candidates

**1. Process state to ART**
- Files: `services/java/com/android/server/am/ActivityManagerService.java` (near line 13985: our AMS sets the cgroup itself, the `if (true)` branch, so also send `app.thread.setSchedulingGroup`), `core/java/android/app/ActivityThread.java:838` (call `VMRuntime.getRuntime().updateProcessState(0 or 1)`; only in `aosp-art`, Dalvik's VMRuntime has no such method), `scripts/art/gen-target-makefile.py` (add `-DUSE_DLMALLOC`: without it `heap.cc:1084` skips the native trim and logs "Add trimming support"; the shipped `libart.so` holds that string).
- Measure: before and after, open 6 apps, go home, wait 30 s; `dumpsys meminfo` (PSS and private dirty per app, available memory), `tests/perf/measure.sh`, app switch-back time (`scripts/perf/coldstart.sh` for cold starts must not move).
- Could break: compaction moves objects, so native code that keeps a raw pointer to a movable array breaks (bitmap pixels are already non-movable, AC A19 in `Graphics.cpp:491`); memory spike while copying a large heap; pause on return to the app. Run the corpus and `scripts/stress-start.py` (the open GC crash may show more often).

**2. Compile while idle and charging**
- Files: a small system job (our JobScheduler has idle and charging conditions, `core/java/android/app/job/JbrJobScheduler.java:449-460`), `PackageManagerService.java` (walk apps still on `interpret-only` or with a grown profile), `cmds/installd/commands.c` (filter chosen by the caller, not only by property). Reference: `ref/android-7.1/frameworks/base/services/core/java/com/android/server/pm/BackgroundDexOptService.java`.
- Measure: install time of a 60 MB app, `scripts/perf/ready.sh` right after install and after one night, /data size, battery over the night.
- Could break: dex2oat (`-Xmx384m`) gets apps killed on 1 GB; full `/data`; compile must stop when the screen goes on.

**3. Native libraries from the APK**
- Files: `bionic/linker/linker.cpp` (open `apk!/lib/armeabi-v7a/x.so`, map from a page-aligned offset), `core/jni/com_android_internal_content_NativeLibraryHelper.cpp` (skip extraction), `core/java/android/content/pm/PackageParser.java` (read the attribute), `dalvik.system.DexPathList` in the ART libcore (search inside the APK).
- Measure: `/data/app-lib` size over the corpus before and after (measure this first: if it is small, stop), app start time, dirty memory.
- Could break: apps that read the library directory with `ApplicationInfo.nativeLibraryDir`; unaligned or compressed libraries must still be extracted.

## Android 17

Source: https://developer.android.com/about/versions/17/release-notes (Beta 1 to 4.1, fetched 2026-12-26). Gains: none of the pages state a number for the performance items below.

| Improvement | What it does | Where it lives | Gain claimed | Port | Useful for | Our status | Source | Checked |
|---|---|---|---|---|---|---|---|---|
| ART generational GC (Concurrent Mark-Compact with a young generation) | Frequent cheap young-generation collections instead of full collections | ART runtime, AOSP `art/` (commit not verified) | no number stated | XL | no | missing | https://developer.android.com/about/versions/17/release-notes (Beta 1, "Performance & Runtime") | A17 code: default on, `art/runtime/runtime.cc` use_generational_gc; needs userfaultfd or read barriers. ART 5.1 already has sticky (young) collections, `ref/android-5.1/art/runtime/gc/heap.cc:422` |
| Lock-free `android.os.MessageQueue` | Message queue without locks, fewer missed frames | `frameworks/base/core/java/android/os/CombinedDeliMessageQueue/` | "reduces missed frames", no number | M-L | arm64 | missing | https://developer.android.com/about/versions/17/release-notes (Beta 1) | A17 code: `os/CombinedDeliMessageQueue/MessageQueue.java:79`, only targetSdk above 36 |
| ProfilingManager triggers COLD_START, OOM, KILL_EXCESSIVE_CPU_USAGE | System captures traces/heap dumps on those events | `frameworks/base/core/java/android/os/ProfilingManager.java` (commit not verified) | diagnostic, no gain | M | no (diagnostic) | missing | https://developer.android.com/about/versions/17/release-notes (Beta 1); https://developer.android.com/reference/android/os/ProfilingTrigger.md.txt | A17 code (`TRIGGER_TYPE_COLD_START` in ActivityManagerService); no `ProfilingManager` in our trees |
| Notification custom view size limits | Strict size caps on custom notification views to reduce memory | `packages/SystemUI` (17) | "reduce memory usage", no number | S | phone | missing | https://developer.android.com/about/versions/17/release-notes (Beta 1) | A17 code: SystemUI `NotificationCustomContentMemoryVerifier.kt` (limit on image views in custom content) |
| No Activity restart for keyboard/navigation/touchscreen/colour-mode config changes (opt-in restart via `android:recreateOnConfigChanges`) | Avoids state loss and restart cost on config change | framework `ActivityThread`/`ActivityRecord` (commit not verified) | no number | M | no | missing | https://developer.android.com/about/versions/17/release-notes (Beta 1) | A17 code: `attrs_manifest.xml` recreateOnConfigChanges; only apps built for 17 rely on it |
| App memory limits ("MemoryLimiter" in ApplicationExitInfo) | Kills apps that exceed conservative memory limits | `services/.../am/MemoryLimiter.java` | stability, no number | M | no | not applicable | https://developer.android.com/about/versions/17/release-notes (Beta 4) | A17 code: `services/core/java/com/android/server/am/MemoryLimiter.java` uses memcg `memory.swap.high`; our kernel has no memcg set in its defconfig |
| Reduced wakelocks for idle alarms (`setExactAndAllowWhileIdle` with `OnAlarmListener`) | Callback alarms without long partial wakelocks | `frameworks/base/apex/jobscheduler` / AlarmManager (commit not verified) | "reduces power consumption", no number | S | phone | partly: API only, listener posted on a Handler, does not wake the device | https://developer.android.com/about/versions/17/release-notes (Beta 3) | code: aosp-art/frameworks/base/core/java/android/app/AlarmManager.java:333-350; A17 code: `allow_while_idle_listener_quota` in AlarmManagerService |
| Background audio hardening | Playback and focus requests fail silently outside valid lifecycle | `frameworks/av` / audioservice (commit not verified) | battery/stability, no number | S | no | missing | https://developer.android.com/about/versions/17/release-notes (Beta 1) | A17 code: `services/core/java/com/android/server/audio/HardeningEnforcer.java`; would silence old apps (D-012) |
| Dynamic system font fallback (runtime font chain update) | Emoji/typography updated without a full OS update | fonts/`frameworks/base` (commit not verified) | no number | M | phone (see EM1-emoji-18) | missing | https://developer.android.com/about/versions/17/release-notes (Beta 4 and Beta 3 notes) | code: no `FontManager` in our trees; the EM1 emoji work is a static font update |
| Block cross-profile loopback traffic | Loopback between profiles blocked by default | netd/connectivity (commit not verified) | security, no gain | S | no | not applicable | https://developer.android.com/about/versions/17/release-notes (Beta 4) | page only; one profile per user here |

## Android 16 (incl. QPR1, QPR2)

Source: https://developer.android.com/about/versions/16/release-notes (Beta 1 to 4.1, Developer Preview 1-2). Gains: no number stated for any row.

| Improvement | What it does | Where it lives | Gain claimed | Port | Useful for | Our status | Source | Checked |
|---|---|---|---|---|---|---|---|---|
| 16 KB page size compatibility mode | Apps and framework run on 16 KB pages (arm64 readiness) | bionic/linker/kernel (commit not verified) | no number | M | arm64 | done on the arm64 test target (D-043), not on the phone | https://developer.android.com/about/versions/16/release-notes (Beta 2) | code: tracker docs A64-page16k.md |
| ART internal changes (Beta 1 behaviour change) | ART-internal structures changed, breaks libraries that poke them | ART `art/runtime` (commit not verified) | no number | L | no | not an improvement (compat change) | https://developer.android.com/about/versions/16/release-notes (Beta 4, "Apps") | page: title only in the release notes |
| JobScheduler quota optimizations | Job quota tuned to cut background work | `frameworks/base/apex/jobscheduler` (commit not verified) | no number | S | phone | missing (our scheduler has no quotas) | https://developer.android.com/about/versions/16/release-notes (Developer Preview 2) | code: no quota in `android/app/job/JbrJobScheduler.java`; page |
| Fixed-rate work scheduling optimization (schedule-at-fixed-rate behaviour) | A repeating executor task runs at most one missed period after a pause instead of all of them | libcore `ScheduledThreadPoolExecutor` | no number | S | phone | missing | https://developer.android.com/about/versions/16/release-notes (Beta 1, "What's new") | page + A17 code: this is `ScheduledThreadPoolExecutor.scheduleAtFixedRate` (at most one missed run), not JobScheduler; `ref/android-17/libcore/ojluni/.../ScheduledThreadPoolExecutor.java:287` |
| Abandoned empty jobs stop reason | Jobs with no work flagged as abandoned | JobScheduler (commit not verified) | no number | S | no (diagnostic) | missing | https://developer.android.com/about/versions/16/release-notes (Beta 2) | code: no `STOP_REASON_TIMEOUT_ABANDONED`; A17 code `JobParameters.java:331` |
| CPU/GPU headroom APIs in ADPF | App reads how much CPU or GPU headroom is left | ADPF (`frameworks/native/`, commit not verified) | no number | M | no (needs HAL) | missing | https://developer.android.com/about/versions/16/release-notes (Beta 2, "What's new") | A17 code: these are CPU and GPU headroom, `os/health/SystemHealthManager.java:176`, not thermal |
| System-triggered profiling and start component in ApplicationStartInfo | System captures profiles; apps read start type/component | `frameworks/base` ApplicationStartInfo (commit not verified) | diagnostic, no gain | M | no (diagnostic) | missing | https://developer.android.com/about/versions/16/release-notes (Developer Preview 2) | code: no `ApplicationStartInfo`; page |
| Adaptive refresh rate | Display rate follows content | SurfaceFlinger (commit not verified) | battery claim not stated in notes | L | no (no panel/HWC support on the phone) | missing | https://developer.android.com/about/versions/16/release-notes (Developer Preview 2) | page: title only |
| System-server memory leak fix | Fixes a leak in system_server (QPR beta) | system_server (commit not verified) | "sometimes caused memory leaks", no number | S | no | not applicable (fix of a bug in 16's own code) | https://developer.android.com/about/versions/16/release-notes (Beta 3.1 minor update) | page |
| Excessive battery drain fix (background, Doze entry) | Fixes Doze entry and background CPU | framework (commit not verified) | no number | S | no | not applicable (fix of a bug in 16's own code) | https://developer.android.com/about/versions/16/release-notes (Beta 2.1, Beta 3, Beta 3.2) | page |

## Android 15

Sources: https://developer.android.com/about/versions/15/features (fetched 2026-12-26; section "Performance and battery" and "Graphics") and https://developer.android.com/about/versions/15/release-notes (QPR2 Beta 3). Gains: none of these pages states a number for any row.

| Improvement | What it does | Where it lives | Gain claimed | Port | Useful for | Our status | Source | Checked |
|---|---|---|---|---|---|---|---|---|
| ApplicationStartInfo API | App reads its own start type (cold/warm/hot, broadcast, alarm, activity) and phase timings | framework `ApplicationStartInfo` (commit not verified) | "to help directly optimize app startup", no number | M | no (diagnostic, apps on SDK 17 do not call it) | missing | https://developer.android.com/about/versions/15/features#app-start-info (section "ApplicationStartInfo API") | code; page (quote corrected) |
| App-managed profiling (`ProfilingManager`) | App collects heap dumps, heap profiles, stack samples; rate-limited | `frameworks/base/core/java/android/os/ProfilingManager.java` (commit not verified) | "rate limiting to minimize the performance impact", no number | M | no (diagnostic) | missing | https://developer.android.com/about/versions/15/features (section "App-managed profiling") | code |
| App archiving (`PackageInstaller.requestArchive`) | Removes APK and cache, keeps user data, re-download on tap | PackageInstaller (commit not verified) | storage freed, no number | M | no (needs a store that calls it) | missing | https://developer.android.com/about/versions/15/features (section "App archiving") | code: no `requestArchive` |
| Detailed app size (`StorageStats.getAppBytesByDataType`) | Splits app storage by APK splits, AOT code, dex metadata, profiles | `StorageStats` (commit not verified) | no number | S | no | missing | https://developer.android.com/about/versions/15/features (section "Detailed app size information") | code: `StorageStatsManager` exists, no `getAppBytesByDataType` |
| SQLite 3.44.3 with deferred read-only transactions, changed-row count, raw statements | Cuts query overhead for latency-sensitive apps | `external/sqlite` + `frameworks/base/core/java/android/database/sqlite` (commit not verified) | no number | S-M (library), M (APIs) | phone (SQLite-heavy apps) | partly: we ship SQLite 3.22.0, no API 35 methods | https://developer.android.com/about/versions/15/features (section "SQLite database improvements") | code: `aosp-art/external/sqlite/dist/sqlite3.h`; no `beginTransactionReadOnly`; page |
| ADPF: power-efficiency hint, GPU+CPU work durations, thermal headroom thresholds | Games and heavy apps coordinate with power and thermal | `frameworks/native` PerformanceHint (commit not verified) | no number | L (needs HAL) | arm64 (needs hardware support) | missing | https://developer.android.com/about/versions/15/features (section "Android Dynamic Performance Framework updates") | code: no `PerformanceHintManager` |
| 16 KB page size developer toggle | Boot in 16 KB page mode for testing (Pixel 8/8a on QPR1, Pixel 9 on QPR2) | kernel + bionic (commit not verified) | no number | M | arm64 | done on the arm64 test target (D-043) | https://developer.android.com/about/versions/15/release-notes (section "Enable 16 KB mode on a device using developer options") | tracker doc |
| Vulkan/ANGLE GPU access roadmap | Lower-overhead GPU API; "reduced CPU driver overhead" (no number) | NDK Vulkan (since Android 7.0, per source) | no number | XL | no (phone has GLES 2.0 only) | missing (only Vulkan names without a driver, AC237) | https://developer.android.com/about/versions/15/features (section "Modernizing Android's GPU access") | docs/04 AC237 |
| Canvas: `clipShader`, `clipOutShader`, `Matrix44` | Graphics API additions, not a speedup per the page | `frameworks/base/libs/hwui` (commit not verified) | no number | S | no | missing | https://developer.android.com/about/versions/15/features (section "Improvements for Canvas") | code: no `clipShader`, no `Matrix44` |

## Android 14

Source: https://developer.android.com/about/versions/14/features (fetched 2026-12-26). The Android 14 pages state no numeric performance gains; rows are the performance-relevant items only.

| Improvement | What it does | Where it lives | Gain claimed | Port | Useful for | Our status | Source | Checked |
|---|---|---|---|---|---|---|---|---|
| `setDontKillApp` for split installs | Installs new app splits without killing the running app | `frameworks/base/core/java/android/content/pm/PackageInstaller.java` (commit not verified) | "seamlessly install new features", no number | S | phone (we use Aurora split installs) | stub: `setDontKillApp` does nothing | https://developer.android.com/about/versions/14/features (section "Seamlessly install optional splits") | code: aosp-art/frameworks/base/core/java/android/content/pm/PackageInstaller.java:341 |
| `InstallConstraints` (commit install when the app is not in use) | Store updates only when the user is not using the app | PackageInstaller (commit not verified) | no number | S | phone | missing | https://developer.android.com/about/versions/14/features (section "Update apps at less-disruptive times") | code |
| `requestUserPreapproval` (approve before download) | Defers downloads until user approval | PackageInstaller (commit not verified) | no number | S | phone (store side) | missing | https://developer.android.com/about/versions/14/features (section "Request install approval before downloading") | code |
| ART and core libraries updated through Mainline (Google Play system updates) | ART moved to updatable modules; source says "over 600 million devices" receive ART updates | ART Mainline module (commit not verified) | device count, not a speed number | XL | no | not applicable | https://developer.android.com/about/versions/14/features (section "OpenJDK 17 updates") | page |
| `HardwareBufferRenderer` for Canvas | Hardware-accelerated drawing into a HardwareBuffer for low-latency compositor paths | `frameworks/base/graphics` (commit not verified) | "low-latency drawing", no number | M | arm64 | missing | https://developer.android.com/about/versions/14/features (section "Hardware buffer renderer for Canvas") | code |
| Custom meshes with AGSL vertex/fragment shaders | Custom triangle meshes shaded in AGSL | HWUI/AGSL (commit not verified) | no number | L | no (needs GLES3-class path; phone is GLES 2.0) | not applicable | https://developer.android.com/about/versions/14/features (section "Custom meshes with vertex and fragment shaders") | page; GLES 2.0 |
| Path query and interpolation (`PathIterator`, `interpolate`) | Query and morph path segments | `frameworks/base/graphics` (commit not verified) | no number | S | no (API convenience) | missing | https://developer.android.com/about/versions/14/features (section "Paths are queryable and interpolatable") | code: only the layoutlib host tool has `PathIterator` |
| Ultra HDR and camera extension latency APIs | HDR image format, camera extension latency estimates | camera/media (commit not verified) | no number | XL | no | not applicable | https://developer.android.com/about/versions/14/features (section "Ultra HDR for images") | page |

## Android 13

Source: https://developer.android.com/about/versions/13/features (fetched 2026-12-26). Only the numbers quoted in the "Gain claimed" column are source-stated.

| Improvement | What it does | Where it lives | Gain claimed | Port | Useful for | Our status | Source | Checked |
|---|---|---|---|---|---|---|---|---|
| ART JNI transitions faster | Switching to and from native code | ART `art/runtime` JNI (commit not verified) | "JNI calls now up to 2.5x faster" (source) | XL (needs ART 13) | both, with a new ART | missing | https://developer.android.com/about/versions/13/features#art | page; anchor fixed |
| ART reference processing mostly non-blocking | Less jank from GC reference handling | ART GC `art/runtime/gc/` (commit not verified) | "further reduces jank", no number | XL (needs ART 13) | phone | missing | https://developer.android.com/about/versions/13/features#art | page |
| ART interpreter faster class and method lookup | Faster interpreted code | ART interpreter (commit not verified) | no number | XL (needs ART 13) | phone (cold code) | missing | https://developer.android.com/about/versions/13/features#art | page |
| ART more bytecode verification at install | Verification moved from runtime to install time, keeps app start fast | ART/installd (commit not verified) | no number | M | phone | partly: dex2oat verifies at install | https://developer.android.com/about/versions/13/features#art | code: installd `commands.c:763-780`; page |
| `Reference.refersTo()` API | Lets apps release references sooner | libcore `libcore/ojluni` (commit not verified) | no number | S | both | missing | https://developer.android.com/about/versions/13/features#art | code: no `refersTo` |
| Faster hyphenation (`fullFast`, `normalFast`) | Text hyphenation speed | `frameworks/base` TextView/minikin (commit not verified) | "optimized by as much as 200%" (source) | S | no | not applicable: this base has no hyphenation | https://developer.android.com/about/versions/13/features#faster-hyphenation | code: no `Hyphenator` in our trees; page |
| Choreographer frame timelines and SurfaceControl frame timeline | Apps choose presentation time; SurfaceFlinger skips early latch | `frameworks/native` SurfaceFlinger (commit not verified) | no number | XL | arm64 (needs modern SurfaceFlinger) | missing | https://developer.android.com/about/versions/13/features#choreographer | code: no `FrameTimeline` |
| Splash-screen efficiency (duration from AnimatedVectorDrawable) | Less work for animated splash screens | `frameworks/base` SplashScreen (commit not verified) | no number | S | no | not applicable: no splash screen API | https://developer.android.com/about/versions/13/features#splash-screens | code: no `SplashScreen`; page |
| LE Audio built in | Low-power Bluetooth audio | Bluetooth stack (commit not verified) | "without sacrificing battery life", no number | XL | no (no BT LE Audio hardware on target) | not applicable | https://developer.android.com/about/versions/13/features#btle-audio | tracker 13: not possible |
| Mainline ART core library updates | Core libraries updated through Play system updates | ART Mainline module (commit not verified) | no number | XL | no | not applicable | https://developer.android.com/about/versions/13/features | page |

## Android 12 (incl. 12L)

Source: https://developer.android.com/about/versions/12/features (fetched 2026-12-26). Performance-relevant rows only; the page states no numeric gains except where quoted.

| Improvement | What it does | Where it lives | Gain claimed | Port | Useful for | Our status | Source | Checked |
|---|---|---|---|---|---|---|---|---|
| Performance class | Device declares a hardware capability tier; apps read it at runtime | `frameworks/base` `Build.PERFORMANCE_CLASS` (commit not verified) | no number | S | no | missing | https://developer.android.com/about/versions/12/features#performance-class | code: no `PERFORMANCE_CLASS` |
| Game Mode API and interventions | Game picks performance or battery per user setting | `frameworks/base` GameManager (commit not verified) | no number | M | phone (games) | missing | https://developer.android.com/about/versions/12/features#gamemode | code: no `GameManager` |
| Compatible media transcoding | HEVC and HDR clips auto-transcoded to AVC for old apps | MediaTranscoding module (commit not verified) | no number | L | no (heavy CPU, phone has no HEVC decode) | not applicable | https://developer.android.com/about/versions/12/features#transcoding | page |
| Animated GIF and WebP decode in NDK `ImageDecoder` | Native decode of all frames; the page says it helps "decrease APK size" | `frameworks/base/graphics` ImageDecoder (commit not verified) | APK size, no number | M | both | missing | https://developer.android.com/about/versions/12/features | code: no `AImageDecoder` |
| Video encoder minimum quality threshold | Encoders never drop to very low quality on complex scenes | MediaCodec (commit not verified) | no number | M | no | not applicable (vendor encoder) | https://developer.android.com/about/versions/12/features#video-encoding | page |
| Bandwidth estimation (all-time weighted average) | Cheap throughput estimate on cold start | ConnectivityService (commit not verified) | "requires fewer cycles" (source) | S | no | missing | https://developer.android.com/about/versions/12/features | page; no work looked for beyond the 4.2 ConnectivityService |
| Automatic app updates without user action (`setRequireUserAction`) | Installer updates apps silently | PackageInstaller (commit not verified) | no number | S | phone (store side) | stub: `setRequireUserAction` does nothing | https://developer.android.com/about/versions/12/features | code: PackageInstaller.java:338 |
| PiP smoother transitions (`SourceRectHint`, `setAutoEnterEnabled`) | Smoother enter and exit animations | SystemUI PiP (commit not verified) | "smoother", no number | XL | phone | stub: `enterPictureInPictureMode` returns false | https://developer.android.com/about/versions/12/features#pip-improvements | code: aosp-art/frameworks/base/core/java/android/app/Activity.java:5542 |
| AppSearch (on-device index) | Full-text search in an on-device index | AppSearch module (commit not verified) | "high-performance", no number | L | phone (heavy) | missing | https://developer.android.com/about/versions/12/features#appsearch | code |
| Device chipset info (`Build.SOC_MODEL`) | Lets apps pick the right path per SoC | `frameworks/base` Build (commit not verified) | no number | S | both | stub: `SOC_MODEL` is "unknown" | https://developer.android.com/about/versions/12/features | code: aosp-art/frameworks/base/core/java/android/os/Build.java:57-59 |
| Tombstone traces via `ApplicationExitInfo` | Native crash trace to app (profiling) | debuggerd / ApplicationExitInfo (commit not verified) | diagnostic | S | no (diagnostic) | missing | https://developer.android.com/about/versions/12/features | code: no `ApplicationExitInfo` |

## Android 11

Source: https://developer.android.com/about/versions/11/features (fetched 2026-12-26). Few performance items in the feature page; the NDK Thermal API section heading exists in the page but its text was not read (not verified beyond the heading).

| Improvement | What it does | Where it lives | Gain claimed | Port | Useful for | Our status | Source | Checked |
|---|---|---|---|---|---|---|---|---|
| ADB incremental APK install | Launches the app while the rest of a 2 GB+ APK streams in | adb / PackageManager (commit not verified) | "accelerates this process", no number | M | no (development only) | missing | https://developer.android.com/about/versions/11/features#incremental | code |
| Native IKEv2/IPsec VPN | VPN runs in the OS, no app-side code | `frameworks/base` VPN (commit not verified) | "simplifying the code", no number | L | no | missing | https://developer.android.com/about/versions/11/features | code: no `Ikev2VpnProfile`; page |
| NDK `ImageDecoder` | Native image decode without JNI or bundled libraries | `frameworks/base/graphics` NDK ImageDecoder (commit not verified) | no number | M | both | missing | https://developer.android.com/about/versions/11/features | code: no `AImageDecoder` |
| NDK Thermal API | Apps read thermal status and back off | NDK `thermal.h` (commit not verified) | not verified (section text not read) | M | arm64 (needs thermal HAL) | missing | https://developer.android.com/about/versions/11/features (heading "NDK Thermal API") | code: no `AThermal` (the Java API is done, row 65) |
| GWP-ASan native allocator checks | Finds use-after-free and heap overflow | bionic `libc/bionic/gwp_asan` (commit not verified) | debugging, no gain | M | no (diagnostic) | missing | https://developer.android.com/about/versions/11/features#gwp-asan | code |

## Android 10

Source: https://developer.android.com/about/versions/10/features (fetched 2026-12-26). Local checks against `ref/android-10` noted per row.

| Improvement | What it does | Where it lives | Gain claimed | Port | Useful for | Our status | Source | Checked |
|---|---|---|---|---|---|---|---|---|
| Mallinfo-based GC triggering | GC counts `malloc()` heap in its trigger, so large C++ allocations drive GC | `ref/android-10/art/runtime/gc/heap.cc` line 2658 (`mallinfo()`), verified locally | GC frequency change, no number; about none here | M | no | missing; dropped from the ranking | https://developer.android.com/about/versions/10/features#mallinfo | A10 code `gc/heap.cc:2654` (jemalloc `mallinfo`); ART 5.1 has no `mallinfo`, and nothing in our framework calls `registerNativeAllocation`; page |
| Thermal API (`addThermalStatusListener`) | Apps react to light/moderate/severe throttling | `frameworks/base` PowerManager (commit not verified) | no number, needs vendor HAL | M | phone | done (AC226); sensor path not verified on the phone | https://developer.android.com/about/versions/10/features#thermal | code: aosp-art/frameworks/base/core/java/android/os/PowerManager.java `addThermalStatusListener`; tracker 10 |
| TLS 1.3 | Faster connection setup | Conscrypt / BoringSSL (commit not verified) | "secure connections can be established as much as 40% faster with TLS 1.3 compared to TLS 1.2" (source) | M | both | done (AC186, device-tested on r129) | https://developer.android.com/about/versions/10/features#tls-1.3 (from the page's "TLS 1.3 support" section) | code: `aosp-art/libcore/jbr-conscrypt`; tracker 10 |
| ELF TLS for NDK (API 29+) | Replaces `emutls` with the linker's native TLS | bionic linker, verified present in `ref/android-10/bionic/libc/Android.bp` and `bionic/pthread_internal.h` | no number | M | both | done (C118) | https://developer.android.com/about/versions/10/features#elf-tls | code: `aosp-art/bionic/libc/bionic/jbr_tls.c`, `linker/linker.cpp` `__tls_get_addr`; patches/bionic/0013 |
| fdsan file-descriptor ownership checks | Detects use-after-close and double-close | bionic `libc/bionic/fdsan` (verified present in `ref/android-10/bionic/libc/libc.map.txt`) | debugging, no gain | S | no (diagnostic) | missing | https://developer.android.com/about/versions/10/features#fdsan | code: no `android_fdsan_*` in our bionic |
| On-device trace size and duration limits, Perfetto format | Long traces written to Perfetto files | atrace / perfetto (commit not verified) | diagnostic | S | no (diagnostic) | missing | https://developer.android.com/about/versions/10/features#system-tracing | code: no perfetto |
| Wi-Fi low-latency and high-performance locks | Disables Wi-Fi power save on request; low-latency only in foreground | `frameworks/opt/net/wifi` (commit not verified) | no number | S | phone | partly: `WIFI_MODE_FULL_HIGH_PERF` only | https://developer.android.com/about/versions/10/features#q-connnectivity | code: no `WIFI_MODE_FULL_LOW_LATENCY`; page |
| Y8 monochrome stream | "improve memory efficiency" (source wording) | camera HAL (commit not verified) | no number | S | phone (only if mono camera) | not applicable | https://developer.android.com/about/versions/10/features#monochrome | page |

## Android 9

Source: https://developer.android.com/about/versions/pie/android-9.0 (fetched 2026-12-26).

| Improvement | What it does | Where it lives | Gain claimed | Port | Useful for | Our status | Source | Checked |
|---|---|---|---|---|---|---|---|---|
| ART AOT conversion of compressed DEX (compact dex) | Converts DEX in the APK to a more compact form | ART dex2oat / dexlayout `ref/android-10/art/dexlayout` (present in ref tree; Android 9 commit not verified) | "start faster and consume less disk space and RAM", no number; "particularly benefits low-end devices" | XL | no | missing | https://developer.android.com/about/versions/pie/android-9.0#art-aot-dex | tracker 9: compact dex is part of the ART 9 dex layer |
| `PrecomputedText` | Computes and caches text layout ahead of time, can run off the main thread | `frameworks/base/core/java/android/text/PrecomputedText.java` (commit not verified) | "improves text-rendering performance", no number | M | phone (text-heavy apps such as ChatGPT lists) | partly: class exists, no precomputation | https://developer.android.com/about/versions/pie/android-9.0#text | code: aosp-art/frameworks/base/core/java/android/text/PrecomputedText.java:31 |
| `AnimatedImageDrawable` (render thread animates, worker thread decodes) | GIF/WebP animation without app UI-thread work | `frameworks/base/graphics` (commit not verified) | "decoding does not interfere with other operations on the render thread", no number | M | both | partly: GIF drawn through `Movie` on the UI thread | https://developer.android.com/about/versions/pie/android-9.0#animation | code: aosp-art/frameworks/base/core/java/android/graphics/drawable/AnimatedImageDrawable.java:115-135, 203 |
| `ImageDecoder` | Modern decode API, decodes to Drawable/Bitmap with sampling and crop | `frameworks/base/graphics` (commit not verified) | no number | M | both | done (AC210) | https://developer.android.com/about/versions/pie/android-9.0#decoding-images | code: aosp-art/frameworks/base/core/java/android/graphics/ImageDecoder.java; tracker 9 |
| JobScheduler data-cost sensitivity (estimated bytes, prefetch) | Defers large network jobs on congested networks | JobScheduler (commit not verified) | no number | S | phone | partly: `setEstimatedNetworkBytes` and `setPrefetch` accepted, not used | https://developer.android.com/about/versions/pie/android-9.0#jobscheduler | code: `JbrJobScheduler.java` reads neither |
| AAudio stream attributes and AudioEffect dynamics processing | Audio effects and low-latency streams | `frameworks/av` (commit not verified) | no number | M | phone (audio apps) | missing | https://developer.android.com/about/versions/pie/android-9.0#media | code: no `AAudio` |

## Android 8.x

Source: https://developer.android.com/about/versions/oreo/android-8.0 (fetched 2026-12-26; full page saved on disk, sections "Runtime & Tools" and "System"). Android 8.1 was not fetched (not verified).

| Improvement | What it does | Where it lives | Gain claimed | Port | Useful for | Our status | Source | Checked |
|---|---|---|---|---|---|---|---|---|
| Concurrent-compaction GC and code locality ("platform optimizations") | ART runtime changes; source says they "result in faster boot times" | ART `art/runtime/gc` (CC collector; Android 8 commit not verified; the Android 10 tree has the CC collector) | "faster boot times", no number | XL (needs ART 8 read barriers) | both | missing | https://developer.android.com/about/versions/oreo/android-8.0 (section "Platform optimizations") | page |
| Cache quota per app (`getCacheQuotaBytes`) and `allocateBytes` | System frees cached files of over-quota apps first; `allocateBytes` clears other apps' cache | `frameworks/base` StorageManager (commit not verified) | no number | S | phone (1 GB storage) | partly: quota answered, installd empties over-quota caches; `allocateBytes` frees nothing | https://developer.android.com/about/versions/oreo/android-8.0 (section "Cached data") | code: StorageManager.java:668-693, `cmds/installd/commands.c:352-386` |
| `StorageManager.setCacheBehaviorGroup` / `setCacheBehaviorTombstone` | Per-directory cache policy | `frameworks/base` StorageManager (commit not verified) | no number | S | phone | stub: attributes are stored, installd ignores them | https://developer.android.com/about/versions/oreo/android-8.0 (section "Cached data") | code: StorageManager.java:798-806, `commands.c:354`; the API is `setCacheBehaviorGroup` (the page still says Atomic) |
| StrictMode `detectUnbufferedIo` | Finds unbuffered reads and writes | `frameworks/base` StrictMode (commit not verified) | "can drastically impact performance" (a warning, not a gain) | S | no (diagnostic) | stub | https://developer.android.com/about/versions/oreo/android-8.0 (section "New StrictMode detectors") | code: aosp-art/frameworks/base/core/java/android/os/StrictMode.java:580 |
| JobScheduler work queues and battery-not-low constraint | Better job batching and battery awareness | JobScheduler (commit not verified) | no number | S | phone | done (AC214, device-tested on r139) | https://developer.android.com/about/versions/oreo/android-8.0 (section "JobScheduler improvements") | code: `JbrJobScheduler.java:110` enqueue, `:449-460` constraints |
| Downloadable fonts and autosizing TextView | Font loading and text sizing from the platform | `frameworks/base` (commit not verified) | no number | M | phone (text) | done: autosizing TextView; downloadable fonts report failure (no provider) | https://developer.android.com/about/versions/oreo/android-8.0 (sections "Downloadable fonts", "Autosizing TextView") | code; tracker 8.0 |

## Android 7.x

Source: https://developer.android.com/about/versions/nougat/android-7.0 (fetched 2026-12-26).

| Improvement | What it does | Where it lives | Gain claimed | Port | Useful for | Our status | Source | Checked |
|---|---|---|---|---|---|---|---|---|
| ART JIT with profile-guided AOT/JIT | JIT keeps a profile of hot methods; precompiles them only when idle and charging | ART `art/runtime/jit` and `art/compiler` (commit not verified; `ref/android-5.1/art` has no jit/ directory) | "helps reduce an app's overall RAM footprint ... especially important on low-memory devices", no number | XL (JIT is a new compiler; our A90-A94 profile-guided AOT is the 5.1 equivalent) | phone (idea), arm64 | partly (profile-guided AOT, no JIT) | https://developer.android.com/about/versions/nougat/android-7.0#jit_aot | code: no `ref/android-5.1/art/runtime/jit`; page |
| Quick app install and system update (no optimise step) | Installs skip the optimise step | installd / ART (commit not verified) | "several minutes" in 6.0, "just a matter of seconds" now (needs the JIT) | M | phone (matches our install-time compile) | partly: opt-in `persist.sys.jbr.fast_install` | https://developer.android.com/about/versions/nougat/android-7.0#quick_path_to_app_install | code: `commands.c:766-769`; page (quote corrected) |
| Doze on the go | Light Doze applies when the screen is off and unplugged while moving | `frameworks/base` DeviceIdleController (commit not verified) | no number | M | phone | partly: light Doze in `JbrDoze`, opt-in (AC214) | https://developer.android.com/about/versions/nougat/android-7.0#doze_on_the_go | code: `services/java/com/android/server/JbrDoze.java`; tracker 7.0 |
| Project Svelte background limits (no CONNECTIVITY_ACTION, NEW_PICTURE, NEW_VIDEO implicit broadcasts) | Fewer background wakeups from implicit broadcasts | `frameworks/base` (commit not verified) | "can wake the background processes of multiple apps at once"; no number | S | phone (1 GB) | not wanted (would break apps, D-012) | https://developer.android.com/about/versions/nougat/android-7.0#background_optimizations | tracker 7.0; page |
| SurfaceView synchronous movement | Compositing in hardware overlay, fewer copies | SurfaceFlinger / `frameworks/base/core/java/android/view/SurfaceView.java` (commit not verified) | "better battery performance than TextureView in certain cases", no number | S | phone | missing | https://developer.android.com/about/versions/nougat/android-7.0#surfaceview | page; our SurfaceView is the 4.2 one |
| Frame Metrics API | Per-interaction frame timing without USB | `frameworks/base` FrameMetrics (commit not verified) | diagnostic, no gain | M | both (measure) | done (AC146, device-tested on r118) | https://developer.android.com/about/versions/nougat/android-7.0 | code: aosp-art/frameworks/base/core/java/android/view/FrameMetrics.java, JbrFrameObserver.java |
| Sustained performance mode (`Window.setSustainedPerformanceMode`) | OEM hints for steady clocks under thermal limits | framework window flag (commit not verified) | no number, Nexus 6P only per page | M | no | stub: does nothing | https://developer.android.com/about/versions/nougat/android-7.0#sustained_performance_api | code: aosp-art/frameworks/base/core/java/android/view/Window.java:1693 |
| APK Signature Scheme v2 | Signature checked as a whole-file block | `frameworks/base/core/java/android/util/jar` / PackageManager (commit not verified) | "faster app install times", no number | M | phone | done | https://developer.android.com/about/versions/nougat/android-7.0#apk_signature_v2 | code: aosp-art/frameworks/base/core/java/android/content/pm/ApkSignatureSchemeV2Verifier.java |
| Direct Boot (encrypted storage, LOCKED_BOOT_COMPLETED) | Alarms and calls work before unlock; "improves device startup times" (source wording) | `frameworks/base` StorageManager, vold (commit not verified) | no number | L | phone (needs FBE) | not applicable: no file-based encryption (API says unlocked) | https://developer.android.com/about/versions/nougat/android-7.0#direct_boot | code: aosp-art/frameworks/base/core/java/android/os/UserManager.java:523 |
| Vulkan API | Lower CPU driver overhead | NDK, needs Vulkan HAL (not verified for our GPU) | "minimize CPU overhead in the driver", no number | XL | no (phone has GLES 2.0 only) | not applicable on the phone | https://developer.android.com/about/versions/nougat/android-7.0#vulkan | tracker 7.0 |

## Android 6.x

Source: https://developer.android.com/about/versions/marshmallow/android-6.0 (fetched 2026-12-26). The fetched page has no performance section. Doze, App Standby, and the ART runtime change of 6.0 are not verified (not on the fetched page; not checked elsewhere).

| Improvement | What it does | Where it lives | Gain claimed | Port | Useful for | Our status | Source | Checked |
|---|---|---|---|---|---|---|---|---|
| Doze and App Standby | Defers background work when idle | `frameworks/base` DeviceIdleController (commit not verified) | not verified | M | phone | partly: opt-in `JbrDoze` and app standby | not verified (page did not state it) | code: JbrDoze.java; tracker 6.0 (no source link) |
| Auto Backup for apps | Full app-data backup to Google | BackupManager (commit not verified) | not performance | — | no | not applicable | https://developer.android.com/about/versions/marshmallow/android-6.0#backup | page |
| Fingerprint/keystore changes, App Links, Direct Share | Feature items (no performance claim on the page) | framework (commit not verified) | none stated | — | no | not applicable (no speed claim) | https://developer.android.com/about/versions/marshmallow/android-6.0 | page |

## Android 5.x

Source: https://developer.android.com/about/versions/lollipop/android-5.0 (fetched 2026-12-26). The ART AOT change of 5.0 is not on that page (not verified here); it is covered by our AC90 row (tracker 5.0 "ART as the only runtime with AOT").

| Improvement | What it does | Where it lives | Gain claimed | Port | Useful for | Our status | Source | Checked |
|---|---|---|---|---|---|---|---|---|
| JobScheduler (Project Volta) | Defers work to idle, charging or unmetered network | `frameworks/base/services/core/java/com/android/server/job` (commit not verified) | "optimize battery life", no number | L | phone | done (AC214, device-tested on r139) | https://developer.android.com/about/versions/lollipop/android-5.0#JobScheduler | code: aosp-art/frameworks/base/core/java/android/app/job/JbrJobScheduler.java; page |
| `dumpsys batterystats --charged` and Battery Historian | Per-UID power stats | `frameworks/base/services/core/java/com/android/server/am/BatteryStatsService.java` (commit not verified) | diagnostic | S | both | partly: `dumpsys batterystats` (AC208), not fed to Battery Historian | https://developer.android.com/about/versions/lollipop/android-5.0#PowerMeasurementTools | code: BatteryStatsService.java:460 |
| `getWindowAnimationFrameStats` / `getWindowContentFrameStats` | Frame statistics for animations and content | UiAutomation (commit not verified) | diagnostic | S | no (test API) | stub: returns null | https://developer.android.com/about/versions/lollipop/android-5.0 | code: aosp-art/frameworks/base/core/java/android/app/UiAutomation.java:240 |
| `AudioTrack` ENCODING_PCM_FLOAT and non-blocking write | Float audio path; non-blocking write simplifies buffering | `frameworks/av` (commit not verified) | no number | M | phone (audio apps) | partly: float converted to 16 bit; non-blocking write ignores the mode | https://developer.android.com/about/versions/lollipop/android-5.0#AudioPlayback | code: AudioTrack.java:702, 1597; the cited page does not mention non-blocking write |
| OpenGL ES 3.1 and Android Extension Pack | Compute shaders and AEP | GPU driver (commit not verified) | no number | XL | no (GLES 2.0 phone) | partly: ES 3.0 translated to ES 2.0 for picked apps (AC134); no ES 3.1 | https://developer.android.com/about/versions/lollipop/android-5.0#OpenGLES-3-1 | tracker 4.3 |
| Camera2 API | Full-control capture path, LEGACY/FULL hardware levels | `frameworks/av/services/camera` (commit not verified) | no number | XL | no (C1-camera2-legacy doc exists) | partly (legacy level) | https://developer.android.com/about/versions/lollipop/android-5.0#Camera-v2 | C1-camera2-legacy.md |

## Android 4.4 (4.3 included)

Source for 4.4: https://developer.android.com/about/versions/kitkat/android-4.4 (fetched 2026-12-26). The ART preview and low-RAM (Svelte) items are not on this page; the rows for them cite our tracker (docs/feature-tracker/features.csv) and are marked "not verified" as a source for the Google claim.

| Improvement | What it does | Where it lives | Gain claimed | Port | Useful for | Our status | Source | Checked |
|---|---|---|---|---|---|---|---|---|
| Inexact alarm batching for targetSdk 19+ (`set`, `setRepeating`) | System wakes once for alarms from all apps at similar times | AlarmManagerService (commit not verified) | "To improve power efficiency ... the system wakes the device once instead of several times", no number | S | phone | done, opt-in `jbr_alarm_batching` | https://developer.android.com/about/versions/kitkat/android-4.4#BehaviorAlarms | code: AlarmManagerService.java:261-275 |
| Sync flex interval (~4% of period) and `requestSync` | Periodic syncs spread across a window | ContentService (commit not verified) | "approximately 4% of the period", source number | S | phone | done (AC220), compiled only | https://developer.android.com/about/versions/kitkat/android-4.4#BehaviorSync | tracker 4.4 |
| Batched sensor events (`registerListener` with max report latency) | Sensor events delivered in batches, saves CPU wakeups | sensors HAL (commit not verified) | no number, only when hardware batches | L | phone (sensor HAL has no batching: tracker 4.4 row "not-possible") | not applicable: sensor HAL has no batching | https://developer.android.com/about/versions/kitkat/android-4.4#BatchSensors | tracker 4.4 |
| Reusable bitmaps (`inBitmap` for any size, `reconfigure`) | Reuse decode memory when the new bitmap is smaller | `frameworks/base/graphics` BitmapFactory (commit not verified) | no number | M | phone (memory on 1 GB) | partly: `reconfigure` done; `inBitmap` needs the exact size | https://developer.android.com/about/versions/kitkat/android-4.4#ReusableBitmaps | code: `core/jni/android/graphics/Bitmap.cpp` nativeReconfigure, `BitmapFactory.cpp:243` |
| Adaptive video playback (`KEY_MAX_WIDTH`/`KEY_MAX_HEIGHT`) | Seamless resolution change in MediaCodec | `frameworks/av` MediaCodec (commit not verified) | no number | M | phone (video) | missing (vendor codecs) | https://developer.android.com/about/versions/kitkat/android-4.4#AdaptivePlayback | code: no `KEY_MAX_WIDTH`; tracker 4.4 |
| Immersive full-screen mode | Layout uses full screen, no speed claim | framework SystemUI (commit not verified) | no number | S | no (not a speed item) | done | https://developer.android.com/about/versions/kitkat/android-4.4#ImmersiveMode | code: PhoneWindowManager `SYSTEM_UI_FLAG_IMMERSIVE`; tracker 4.4 |
| ART preview (ART runtime as a preview next to Dalvik) | Opt-in AOT runtime in 4.4 | ART (commit not verified; not on the KitKat page) | not verified | L | phone | done (ART 5.1 is the runtime) | not verified (see tracker row 4.4 "ART runtime") | docs/04 (no source link) |
| Low-RAM device optimisations (Project Svelte) | Smaller memory footprint on low-RAM devices | `frameworks/base` ActivityManager `isLowRamDevice` (not on the KitKat page; ref/android-5.1 has `ActivityManager.java` low-RAM hooks) | not verified | M | phone | partly: opt-in `persist.sys.jbr.low_ram` | not verified (tracker row 4.4 "Low-RAM device optimisations") | tracker 4.4 (no source link) |
| zram and KSM (kernel-side memory) | Compressed swap and page merging | kernel (not on the KitKat page) | not verified | M | phone | done (AC112, KSM1) | not verified (tracker rows 4.4 "zram", "KSM") | docs/OPTIMIZATION-LOG.md (no source link) |
| Storage access framework and secondary external storage | Access app-specific dirs without permission | framework (commit not verified) | no performance number | — | no | done (SAF1), not a speed item | https://developer.android.com/about/versions/kitkat/android-4.4#ExternalStorage | docs |

## Android 4.3

Source: not fetched in this run (the 4.3 pages were not in the budget). Only tracker rows are cited; the source link column reads "not verified".

| Improvement | What it does | Where it lives | Gain claimed | Port | Useful for | Our status | Source | Checked |
|---|---|---|---|---|---|---|---|---|
| Periodic FITRIM (flash TRIM) | Background TRIM for flash storage | `fstab` / vold (tracker row 4.3) | not verified | S | phone | partly: `discard` mounts, no periodic FITRIM | not verified (tracker row 4.3 "Periodic TRIM") | code: no `fstrim` or `FITRIM`; tracker 4.3 |
| Bluetooth LE central role | Low-energy Bluetooth in the central role | Bluetooth stack (not fetched) | not verified | — | no (not a speed item) | partly: LE central (AC157), off on chips without LE such as the GT-I8200 | not verified | tracker 4.3 |

## Rows added by the check (missing from the research)

| Version | Improvement | Size | Useful for | Our status | Checked (code / page) |
|---|---|---|---|---|---|
| 4.3 | Renderer reorders and merges drawing operations | L | both | missing | no `DeferredDisplayList` in our `libs/hwui`; `ref/android-5.1/frameworks/base/libs/hwui/DeferredDisplayList.cpp`; https://developer.android.com/about/versions/jelly-bean |
| 4.3 | Renderer uses several cores (paths) | M | both | missing | no thread or task code in our `libs/hwui`; same page |
| 4.4 or 5.0 (first version not checked) | Shared texture atlas of preloaded drawables | M | phone (GPU memory) | missing | no `AssetAtlas` in ours; `ref/android-5.1/.../libs/hwui/AssetAtlas.cpp` |
| 5.0 | RenderThread | XL | both | missing | `ref/android-5.1/.../libs/hwui/renderthread/`; tracker 5.0 |
| 5.0 | Process state reaches ART (background compaction and trim) | S | both | missing | ranking above |
| 6.0 | Native libraries loaded from the APK | M | phone (storage) | missing | ranking above |
| 7.0 | Compile while idle and charging (`BackgroundDexOptService`) | M | both | missing | ranking above |
| 7.0 | ART app image (`.art` per app, faster class loading at start) | XL (ART 7) | both | missing | `--app-image-file` in `ref/android-7.1/art/dex2oat/dex2oat.cc`, not in 5.1 |
| 8.0 | Bitmap pixels in the native heap | XL | both | missing (ours are Java arrays) | `ref/android-10/frameworks/base/libs/hwui/hwui/Bitmap.cpp:103`; our `Graphics.cpp:491` |
| 9, 10 | Userspace `lmkd` with PSI | M | arm64 | missing | `ref/android-10/system/core/lmkd/lmkd.c`; needs PSI (kernel 4.20+), not the phone |
| 10 | Generational concurrent copying GC | XL | arm64 | missing | `ref/android-10/art/runtime/runtime.cc:1304` |
| 11 | Cached apps freezer | M-L | arm64 | missing | A17 code `services/core/java/com/android/server/am/Freezer.java`; https://source.android.com/docs/core/perf/cached-apps-freezer |
| 14 | Context-registered broadcasts held while the app is cached | M | both | missing | https://developer.android.com/about/versions/14/behavior-changes-all |

## Not verified

- **Nothing was built, run or measured.** Every expected gain in the ranking is an estimate.
- **Code checks** are searches and reading at the named lines. "done" in a table row often rests on the tracker's own status; device testing is only what the tracker says.
- **Page checks:** all 108 linked pages load; claim text was read for a random third (35 links), not for the other rows.
- **Android 17 rows:** checked against the `android-17.0.0_r2` code where the Checked column says "A17 code". The final Android 17 release notes were not fetched. Row 10 is page only.
- **Android 16 rows 12 to 20:** the release notes give only titles for several; details were not fetched from the behaviour-change pages.
- **Kernel:** memcg, cgroup freezer and zram settings were read from `artifacts/publish-kernel/.../jbr_goldenve3g_defconfig` only, not from the running phone.
- **Not looked for:** further 4.3 to 17 changes beyond the added rows (for example Android 12 system_server speedups: no source at hand).
