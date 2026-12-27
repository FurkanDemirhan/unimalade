# Spike: Android 11 to 17 QPR2 features (research only)

> **Checked 2026-12-27** (first draft: a Haiku subagent from release notes). Rows: 282 before, **408 now** (127 added, 1 removed as duplicate, 2 moved to their real version: Advanced Protection and generational GC are Android 16). 75 of the old rows were drawn at random (seed 1127, 27 % per version) and checked against their source page: no invented row. Errors in the sample: 11: 2/11 status (wireless adb was partial, 5G needs a modem), so all 42 rows of 11 were checked against the page and the code; 12: 1/12 (Privacy Dashboard partial); 13: 0/8; 14: 0/7; 15: 0/11 status (one wrong note); 16: 0/12; 17: 0/14 (the two wrong versions were found outside the sample). Efforts are still estimates and nothing was tried on a device.


Date: 2026-12-27. Status: research, no platform source changed, nothing built.
Tracker: [features-11-17.csv](../feature-tracker/features-11-17.csv) (same columns as features.csv; desktop rows have notes starting "desktop:").
Reference: `ref/android-17/` (tag `android-17.0.0_r2`, checked out, list in `clone.log`).

## 1. Source check (D-046)

- Public on android.googlesource.com: `platform/manifest` has tags `android-17.0.0_r1`, `android-17.0.0_r2` and branches `android17-release`, `android17-qpr2-release`, `android17-security-release`.
- **Android 17 QPR2 is public** as branch `android17-qpr2-release`. The tag `android-17.0.0_r2` points to the same commit on frameworks/base (008444ab), Launcher3, Settings and frameworks/native.
- Checked out since 2026-12-26: 25 projects (list in `ref/android-17/clone.log`).
- Android 16 QPR2 is a separate branch family (`android16-qpr2-release`); its content is listed as "16 QPR2" only where the official pages say so.

## 2. Rows per version

| version | rows | missing | partial | not-possible | not-wanted | desktop | user / developer / system |
|---|---|---|---|---|---|---|---|
| 11 | 54 | 44 | 4 | 5 | 1 | 1 | 11 / 35 / 8 |
| 12 (with 12L) | 59 | 52 | 3 | 4 | 0 | 5 | 20 / 33 / 6 |
| 13 | 34 | 31 | 1 | 2 | 0 | 1 | 10 / 21 / 3 |
| 14 | 38 | 33 | 2 | 2 | 1 | 6 | 12 / 23 / 3 |
| 15 (with QPRs) | 57 | 54 | 1 | 2 | 0 | 11 | 19 / 32 / 6 |
| 16 (with QPR2, QPR3) | 72 | 63 | 1 | 6 | 2 | 12 | 23 / 42 / 7 |
| 17 (with QPR1, QPR2) | 94 | 83 | 5 | 6 | 0 | 12 | 22 / 57 / 15 |
| **total** | **408** | **360** | **17** | **27** | **4** | **48** | |

Nothing of 11 to 17 is fully present. The seventeen "partial" rows are: wireless adb (AC62), scoped storage and background location (AC206), screen recorder (adb tool, AC82), keyboard layouts, Alt+Tab, drag/paste content, privacy dashboard, PendingIntent flags, emoji for Unicode 14 and 17, 16 KB pages (arm64 test target), location icon, USB "use by default", status icon hiding, per-app install permission, force-dark.

## 3. The 20 features most worth having on small old devices

Ranked by user benefit per effort on a 1 GB phone with a 4.x-era SoC. Names are the tracker rows.

1. 17 App memory limits and app memory budgets (QPR2) — reclaim from the app that is over its budget, and tell why an app died; ties to our LMK/zram work.
2. 16 (QPR2) Generational garbage collection in ART concurrent mark-compact — the biggest runtime win on low RAM, but L and on ART 17 only; keep as the upstream reference for the ART ladder (D-006).
3. 15 ApplicationStartInfo API — start reason and times for cold-start tuning (S).
4. 16 ApplicationStartInfo getStartComponent() — which component started the process (S).
5. 15 App archiving — frees storage without losing data; matters on 4 to 8 GB internal storage (M).
6. 15 Detailed app size information (StorageStats) — shows what fills the phone (S).
7. 11 NDK thermal API — lets native apps back off under throttling on a hot small SoC (S).
8. 12 Performance class — the device declares its tier; apps pick light paths on low tiers (M).
9. 12 Audio focus fades out the playing app — less jarring call and alert handling (S).
10. 13 Faster hyphenation — cheaper text layout for the same look (S).
11. 15 SQLite database improvements — smaller, faster apps with the same API (S).
12. 16 Job introspection (getPendingJobReasons and history) — explains why background work stalls on battery saver (S).
13. 16 Abandoned empty jobs stop reason — stops wasted job wakeups (S).
14. 11 Frame rate API (setFrameRate) — video apps save power on fixed-rate panels (S).
15. 11 MediaCodec buffer allocator and low-latency decoding — smoother video on weak decoders (M).
16. 11 Per-process network access control — apps see only their own network rules, a privacy and data-saving gain (M).
17. 11 Performant VPNs — VPN without the copy cost (M).
18. 15 Improved Do Not Disturb rules — fewer interruptions for users (S).
19. 12 Game Mode API and interventions — lets low-end devices trade quality for battery in games (M).
20. 15 Private space — a second hidden profile; needs multi-user, which the phone caps at one user (L, not on our phone yet).

## 4. Desktop mode: what it needs, in build order

Desktop mode is the owner's priority (D-046). Its rows start with "desktop:" in the CSV notes. Checked against `ref/android-17` (WM Shell, Launcher3, SystemUI, Settings, `current.txt`) and the public pages.

### 4.1 The basics that came before Android 11 (not in the CSV)

| Android | What it added for desktop use | 4.2.2 today |
|---|---|---|
| 4.4 | several activity stacks, `TaskStack` in WindowManager | one `ActivityStack`; `TaskRecord` holds no activity list; WM has a flat `mAppTokens` list |
| 7.0 | multi-window: split screen, freeform (hidden feature), PiP on TV, `resizeableActivity`, caption bar (`DecorCaptionView`), drag and drop between apps, pointer icons, shortcut helper, `setLaunchBounds` | missing. Drag between apps: `DragState` already honours a hidden `DRAG_FLAG_GLOBAL` |
| 8.0 | PiP on phones, launch on a second display, pointer capture | secondary displays exist (`Presentation`, Wi-Fi display), apps cannot be launched there |
| 9 | multi-resume (opt-in), better multi-display | one resumed activity |
| 10 | multi-resume by default, desktop mode on an external display (developer option), system bars and IME per display, bubbles | missing |

Mouse, hover, scroll wheel, hardware keyboard, keyboard layouts and an Alt+Tab recents dialog are already in 4.2.2.

### 4.2 Port from Android 7 to 10, not from 17

Android 17 draws headers, resizing, tiling and desks in **WM Shell** (`libs/WindowManager/Shell`), a SystemUI-side program that drives `SurfaceControl` transactions, task organizers and shell transitions. None of that exists on a 4.2.2 SurfaceFlinger or WindowManager, so it cannot be ported as code. Android 7 to 10 did freeform **inside** WindowManager and ActivityManager, with the caption bar drawn in the app's own window (`DecorCaptionView`, `TaskPositioner`, `TaskStack`, `LaunchParamsController`, all in `ref/android-10`). Use that design for the plumbing and take only behaviour and public API names from 17.

### 4.3 Build order on 4.2.2

1. **Task as a container** in ActivityManager and WindowManager: `TaskRecord` owns its activities; WM gets `Task` and `TaskStack` over `AppWindowToken`s. Replaces the flat `mHistory` / `mAppTokens` handling (163 `mMainStack` uses in ActivityManagerService). Nothing else starts without this.
2. **Task bounds**: window frames computed inside the task rectangle, surface crop, and a per-activity `Configuration` with the window's size (relaunch unless `configChanges`). `resizeableActivity` and size-compat scaling for apps that cannot resize (4.2.2 already has screen-compat scaling to reuse).
3. **Several visible activities**: visibility by occlusion of bounds, the unfocused ones paused but visible (Android 7 behaviour, no new lifecycle), tap to focus and raise, status bar and wallpaper rules. Multi-resume (9/10) comes later.
4. **Window frame**: caption bar (move, maximize, close), edge resize, remembered bounds, `setLaunchBounds`, `captionBar` insets. This is the first usable desktop, on the built-in screen.
5. **Shell around it**: taskbar, minimize, recents as task list, snap and tile, Alt+Tab and keyboard shortcuts, then cross-app drag and drop and PiP.
6. **External display**: a stack list, system bars, IME, cursor and density per display; then display arrangement and restore after disconnect.

Not needed for a first desktop: multiple desks, app-to-web, bubbles, handoff, activity embedding, window repositioning API.

The GT-I8200 (480x800, 1 GB, no confirmed video output) is a poor desktop target. Steps 1 to 4 can be developed in the emulator; the feature only pays off on a tablet, x86 or the Pi 5.

## 5. What depends on what

- Steps 1 to 3 are one block of framework surgery and the main risk to app compatibility: every app's lifecycle runs through it. Keep it off by default and run the corpus after each step.
- Drag between apps and multiple instances need windows visible side by side (3) and URI permission grants on drop.
- PiP needs a pinned stack (1) and visible-but-paused activities (3).
- Predictive back (13 to 16) is **not** needed for desktop mode.
- Generational GC (17) and the memory limiter (17) relate to the ART ladder (D-006, D-010), not to desktop.
- x86 and x86_64 (D-046) are a separate track (`docs/spikes/X86-AND-ANDROID17-PLAN.md`); nothing here verified it.

## 6. Not verified

- The list of section 3 was not re-ranked after the new rows; only the two names that changed were corrected.
- 207 of the 282 old rows were not re-read one by one (the random quarter was; 11 entirely).
- "missing" rows added today were probed in our tree by class or method name, not by behaviour.
- Android 17 QPR1 and QPR2 come from the source.android.com release notes, the QPR2 developer blog and `current.txt`; no full API diff was walked, and Pixel-only consumer features are left out.
- 14, 15 and 16 QPR1 and QPR3 feature drops were only read where they concern desktop mode.
- The versions of Alt+Tab taskbar panel, three-finger tap / mouse keys and the window repositioning API are not confirmed (noted in the rows).
- No row was checked against a device; "not-possible" means the hardware is absent on every target we know of.
