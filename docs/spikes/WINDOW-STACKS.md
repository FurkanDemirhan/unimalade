# Window stacks: split screen, picture-in-picture, freeform on 4.2.2 (AC243)

Status: design + foundation (stage `artifacts/stage-sAC243`). Behind `persist.sys.jbr_windows` (off).
References: `ref/android-5.1` (first multi-stack), `ref/android-7.1` (freeform, docked, PiP stacks), `ref/android-10`.

## 1. 4.2.2 today

- **ActivityManager:** one `ActivityStack` object, `mMainStack`. `mHistory` is one flat `ArrayList<ActivityRecord>`, bottom to top;
  the activities of a task are a contiguous run. `TaskRecord` holds only data (id, affinity, intent), no activity list and no size.
  `ActivityManagerService` names `mMainStack` on 163 lines; `ActivityStack` walks `mHistory` on 111.
- **One resumed activity** (`mResumedActivity`), one pausing. Visibility (`ensureActivitiesVisibleLocked`): walk down from the top
  until the first `fullscreen` (opaque) activity; everything below is invisible.
- **Configuration** is global: `ActivityRecord.configuration` is compared with `mService.mConfiguration`. The client has one
  `mConfiguration`; per-activity override configurations exist only for `createConfigurationContext`.
- **WindowManager:** flat `mAppTokens` (same order as `mHistory`, 60 uses) and a flat window list per display. Each
  `AppWindowToken.groupId` is the task id. Layers follow the list order. `PhoneWindowManager` computes the parent/display/content/
  visible frames against the whole screen; `WindowState.computeFrameLw` places the window in them.
- **Input:** `InputMonitor` gives every window a frame and a touchable region; a window without `FLAG_NOT_TOUCH_MODAL` gets the
  whole screen. Focus = top window of the top app token.

## 2. Ways to get several visible tasks

| | A. port the 5.1/7.1 `ActivityStackSupervisor` + `TaskStack` | B. a second, thin `ActivityStack` beside the main one | C. bounds per task inside the single stack |
|---|---|---|---|
| Size | 10-14k lines of reference, 163 `mMainStack` uses to rewrite, plus our own AMS patches (AC149, AC209, AC214 ...) | a few thousand lines: every "top activity / find task" path must ask both | a few hundred lines of new branches |
| Two resumed activities | yes (from Android 10) | yes, unless forbidden | no: one resumed, the others paused and visible (Android 7 freeform) |
| Behaviour with the switch off | changed: the whole start/finish path is new code | mostly unchanged, but every touched query is a risk | unchanged: a task without bounds takes exactly the old branch |
| Split screen, freeform | yes | yes | yes (split = two tasks with bounds; freeform = any bounds) |
| PiP | pinned stack | pinned stack | a bounded task that stays at the top (flag): needs a focus exception, later |
| Second display | natural | possible | not without a stack per display |

**Chosen: C.** It is the only one where the phone with the switch off keeps its code path, and it delivers the whole user-visible
foundation. What it cannot do later is a stack per display (desktop step 6): that is when A is worth its price, and the parts built
here (task bounds in WM, override configuration on the client, input and crop) carry over unchanged, because Android 7 has the
same ones per task.

## 3. How C works

State: `TaskRecord.jbrBounds` (screen pixels, `null` = fullscreen) and, in WM, `SparseArray<Rect>` keyed by task id
(= `AppWindowToken.groupId`, so starting windows, dialogs, popups and SurfaceViews follow by themselves).

| Area | Rule (all only for a task with bounds) |
|---|---|
| Fit | bounds are clamped below the status bar, inside the display, at least 220 dp (tap-jacking limit, as Android 7); re-fitted on rotation |
| Visibility | a bounded activity does not occlude; the first fullscreen activity below the windows is still shown (the "desktop") |
| Lifecycle | only the focused one is resumed; other visible ones get `onPause`, not `onStop`; stopped as soon as they are covered |
| Order | bringing one window to the front brings all windows above the desktop, the chosen one on top (Android 7 freeform stack) |
| Launch | `ActivityOptions.setLaunchBounds` (API 24, was a stub), `am start --bounds`; a new task from a window inherits its bounds |
| Change | `am task resize ID l,t,r,b` or `full` (`IActivityManager.jbrResizeTask`, root/system/shell only) |
| Configuration | screen size dp, smallest width, orientation, size class from the window; relaunch unless in `configChanges`. Sent to the app beside the launch (`jbrScheduleActivityOverride`), the global configuration is untouched |
| Layout | parent, display, content and visible frame are intersected with the bounds; a focused window under the keyboard moves up |
| Clip, touch | surface crop and touchable region = bounds; a modal dialog is modal inside its task only |
| Focus | a pointer monitor (registered at the first use) raises the touched window's task, without animation |
| Screen | a window does not turn the screen, hide the status bar or dim the other windows |

## 4. What stays untouched

`mHistory`, `TaskRecord` identity, recents, `mAppTokens`, window layers, `PhoneWindowManager`, keyguard, the IME, native code
(SurfaceFlinger, InputDispatcher). No new resumed state, no new lifecycle.

## 5. The switch

`persist.sys.jbr_windows` (default unset = off) is read only where bounds are **set** (launch with bounds, resize). Without
bounds every new branch is a null check, no monitor is registered and no app gets an override. Switching it off does not move
existing windows back; `am task resize ID full` or a reboot does.

## 6. Risks for app compatibility (windowed apps only)

- `Display` size and `DisplayMetrics` still report the screen (as in Android 7); apps that size views from them are cut off.
- Apps that need a fixed orientation or `resizeableActivity=false` are windowed anyway (shell only today). Screen-compat
  scaling for them is a later step.
- Apps that assume "not resumed = not visible" pause video or camera preview in the unfocused window (same on Android 7/8).
- A hardware video overlay may ignore the surface crop (no overlay in QEMU: must be checked on the phone).
- Position math from `getLocationOnScreen` is right; math that assumes the app starts at 0,0 is not.
- A window smaller than the app's minimum layout may clip buttons.

## 7. Steps, each with its test

| # | Step | Test | State |
|---|---|---|---|
| 1 | Bounds in AM/WM: fit, layout, crop, input, configuration, lifecycle, `am` | `Ac243Tests`; simulator: two apps side by side, ten apps in windows | done, simulator (not merged) |
| 2 | Switch off = no change | self-test and corpus 100 against the same day's baseline | done: equal (2026-12-27) |
| 3 | Window frame: caption bar (move, maximize, close), edge resize (`DecorCaptionView`, `TaskPositioner` of 7.1) | drag and close by touch in the simulator | next, ~400 lines |
| 4 | Entry points: recents "open in window" / split, settings switch, remembered bounds per app | by hand, both looks | ~200 lines |
| 5 | Split screen: divider, the pair resizes together, union occlusion (desktop not drawn behind) | `dumpsys` shows the launcher stopped | ~300 lines |
| 6 | PiP: `enterPictureInPictureMode` = small window kept on top, not focusable | CTS-like lifecycle test | ~400 lines |
| 7 | Multi-resume, screen-compat scaling, second display (then reconsider way A) | | later |
