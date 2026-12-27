# Android 17 QPR2 desktop: login, workflow, what we lack, how to get it

Study of 2026-12-27 for D-047. No platform change, no build, nothing was run: everything below is read from source.
Source: `ref/android-17` (tag `android-17.0.0_r2`, build ID `CP4A.261205.010`, `build_id.mk:21`, so release config `cp4a`).
Read from android.googlesource.com at the same tag because they are **not** in `ref/`: `packages/apps/Login`,
`build/make` product files, `device/google/cuttlefish`, `build/release` flag values (1.4 MB archive), manifest.
A later clone should add: `packages/apps/Login`, `build/make`, `build/release`, `device/google/cuttlefish`,
`packages/apps/DocumentsUI`, `external/{drm_hwcomposer,minigbm,skia,libchrome-gestures,dagger2,kotlinc}`, `prebuilts/sdk`.
References are `file:line`; full paths are in section 8. "Ours" = `aosp-4.2.2/`.

## 0. Short answer

- **AOSP has a complete desktop product**, not only parts: `aosp_cf_x86_64_desktop` for the Cuttlefish VM
  (`cf_AndroidProducts.mk:40`). It is set up to boot into a login screen app, has the PC and freeform
  features, the taskbar launcher and the desktop windowing code. It is x86_64 only, 64-bit only.
- The login screen is a normal app, `packages/apps/Login` (AOSP, Compose, about 3,200 lines). The desktop windowing is
  WM Shell (in the SystemUI process) on top of WindowManager task organizers and SurfaceFlinger transactions.
- We lack almost every layer. The pieces cannot be taken one at a time into 4.2.2: each needs the layer under it at
  the same version.
- **Recommendation (section 3): make the desktop a second line built from Android 17 itself**, keep 4.2.2 on the phones.
  This changes the rule "base = AOSP 4.2.2" for that line, so the owner must decide.

## 1. Workflow, step by step

### 1.1 Power on to login screen

The desktop is a **headless system user mode** (HSUM) device: user 0 is no person, it only holds the login screen.

1. Product settings: `headless_system_user` (`hsum_common.mk:23`) sets HSUM; `AospLogin` (`hsu_as_login.mk:31`) adds the Login app and
   the overlay HsuAsLogin: `config_hsuAsLoginScreen` (`HsuAsLogin/config.xml:28`), `config_canSwitchToHeadlessSystemUser` (`HsuAsLogin/config.xml:25`), `config_hsumBootStrategy` (`HsuAsLogin/config.xml:31`) = 1 (boot to user 0; only the very first boot, before setup, goes to the first full user).
2. `system_server` creates the initializer (`createInstance` (`SystemServer.java:3224`)) and calls `init` (`HsumBootUserInitializer.java:183`);
   on a first boot an admin user can be created (`config_createInitialAdminUserOnHsum` (`core/config.xml:3480`)).
3. When apps may start: `systemRunning` (`HsumBootUserInitializer.java:284`) unlocks user 0, asks `getBootUserUnchecked` (`UserManagerService.java:1824`)
   (strategy 0 = last user, 1 = the login screen) and switches to it (`switchToBootUser` (`HsumBootUserInitializer.java:425`)).
4. On user 0 the Login app is HOME with a priority above others (`android:priority="100"` (`AndroidManifest.xml:38`)); it disables itself in
   any other user (`LoginLauncherActivity.kt:74`). Which activities may run on user 0 at all is limited:
   `config_hsuActivitiesAllowlistMode` (`DesktopCommon/config.xml:39`), checked in `START_ACTIVITIES_ON_LOGIN_SCREEN` (`UserHelper.java:226`).
5. Shown users: every user that can be switched to, without the system user (`shouldUserBeDisplayed` (`UserRepository.kt:109`)), newest
   login first (`sortedByRecentLogin` (`PersonaSelectionScreenInteractor.kt:121`)), plus "add user" and "guest" if allowed, and an accessibility button.
6. SystemUI has its own login scene, `UserSelectionScene.kt:59`, but at this tag it draws only an empty box
   and its flag `enable_hsum_login_screen_in_sysui` has no release value (off). Use the Login app.

### 1.2 Password, PIN, other ways; unlock and keys

1. Login app: tap a user, it calls `ActivityManager.switchUser` (`switchUser` (`UserRepositoryImpl.kt:213`)). The app never sees a password.
2. The new user is locked; SystemUI shows its bouncer: `authenticate` (`BouncerInteractor.kt:367`) →
   `authenticate` (`AuthenticationInteractor.kt:253`). Methods: pattern, PIN, password; fingerprint and face need a biometric HAL.
3. `system_server`: `verifyCredential` (`LockSettingsService.java:2641`) → `unlockLskfBasedProtector` (`SyntheticPasswordManager.java:1687`)
   (Gatekeeper or Weaver HAL; the credential unwraps the user's "synthetic password").
4. `unlockCeStorage` (`LockSettingsService.java:2500`) → `unlockCeStorage` (`StorageManagerService.java:5195`) → `vold` gives the kernel the user's file-based
   encryption key. Then `unlockUser` (`UserController.java:2453`) → `finishUserUnlocked` (`UserController.java:955`) → `ACTION_USER_UNLOCKED` (`UserController.java:981`).
5. A user without a secret is unlocked at start (`unlockUserKeyIfUnsecured` (`LockSettingsService.java:2518`)).

**Ours:** multi-user exists (tablet style), full-disk encryption only, no Gatekeeper, no per-user keys; the lock screen
checks a stored hash (`LockSettingsService`, 422 lines).

### 1.3 Session start

1. The launcher of that user starts: `Launcher3QuickStep` (`cf_desktop_common.mk:110`). HOME is chosen by
   `startHomeOnTaskDisplayArea` (`RootWindowContainer.java:1470`); other displays use `SECONDARY_HOME`.
2. Taskbar: `TaskbarManagerImpl.java:140`, one per display (`recreateTaskbarForDisplay` (`TaskbarManagerImpl.java:865`));
   running and recent apps `TaskbarRecentAppsController.kt:60`.
3. WM Shell runs inside the SystemUI process (`WMShell.java:107`). Desks and windows come back from disk per user: `initialize` (`DesktopRepositoryInitializerImpl.kt:65`) reads
   `DesktopPersistentRepository.kt:52` (protobuf). Restoring is the default; a fresh start after reboot
   is a config (`config_freshStartOnReboot` (`core/config.xml:8042`) = false).

### 1.4 Starting apps

Taskbar icon, taskbar "all apps" (`TaskbarAllAppsController.java:60`), launcher all apps
(`ActivityAllAppsContainerView.java:115`), search (`DefaultAppSearchAlgorithm.java:39`: apps only).
Every launch becomes a shell transition; in a desktop, `handleRequest` (`DesktopTasksController.kt:4692`) turns the new task into a
freeform window (`handleFreeformTaskLaunch` (`DesktopTasksController.kt:5177`)).

### 1.5 Windows

| Action | Code |
|---|---|
| Header with buttons, app menu | `DesktopModeWindowDecorViewModel.java:207` |
| Move (drag header) | `onDragPositioningEnd` (`DesktopTasksController.kt:7747`) |
| Resize (edges) | `DragResizeInputListener.java:86`, `VeiledTaskResizer.kt:26` |
| Maximize / restore | `toggleDesktopTaskSize` (`DesktopTasksController.kt:4136`) |
| Snap to half | `snapToHalfScreen` (`DesktopTasksController.kt:4269`) |
| Tile pair with divider | `DesktopTilingWindowDecoration.kt:87` |
| Minimize | `minimizeTask` (`DesktopTasksController.kt:2586`) |
| Fullscreen | `moveToFullscreen` (`DesktopTasksController.kt:2952`) |
| Window limit | `DesktopTasksLimiter.kt:49` (0 = no limit) |
| Several instances | `NewWindowTaskbarShortcut.kt:33`, `ManageWindowsTaskbarShortcut.kt:57` |
| Close | `CloseAppTaskbarShortcut.kt:33` |

The server side of every row is one call: `startNewTransition` (`WindowOrganizerController.java:307`) with a `WindowContainerTransaction`.

### 1.6 Desks

Create `createDesk` (`DesktopTasksController.kt:887`), switch `activateDesk` (`DesktopTasksController.kt:6923`), remove `removeDesk` (`DesktopTasksController.kt:7310`). A desk is a root task
(`createDesk` (`RootTaskDesksOrganizer.kt:146`)). Up to 4 (`config_maxDesktopWindowingDesks` (`core/config.xml:8029`)).

### 1.7 Several displays

1. Connect: `DisplayManagerService` applies `ExternalDisplayPolicy.java:53`; WM decides desktop or mirror
   (`isEligibleForDesktopMode` (`DisplayContent.java:6352`)).
2. Arrange: a topology (`DisplayTopologyCoordinator.java:49`, sent to input so the mouse crosses screens);
   the user drags screens in Settings (`DisplayTopologyPreferenceController.kt:46`).
3. Disconnect: windows move over (`onDisplayDisconnect` (`DesktopTasksController.kt:933`)); reconnect restores them
   (`PipDisplayReconnectHandler.kt:45`, desk persistence).

### 1.8 Notifications and quick settings

The "scene container" (flag `scene_container`, on in `cp4a`) with two drop-downs instead of the phone shade; the desktop
overlay puts them at the top end (`config_notificationShadeOnTopEnd` (`SystemUIDesktopCommonOverlay/config.xml:99`)), a desktop status bar
(`config_useDesktopStatusBar` (`SystemUIDesktopCommonOverlay/config.xml:28`), read in `DesktopInteractor.kt:35`) and an inline power menu
(`config_qsInlinePowerMenu` (`SystemUIDesktopCommonOverlay/config.xml:105`)). The Cuttlefish product files I read do **not** add `SystemUIDesktopCommonOverlay`: add it.

### 1.9 Keyboard, mouse, touchpad

- Shortcuts are decided in `KeyGestureController.java:140` (all apps `KEY_GESTURE_TYPE_ALL_APPS` (`KeyGestureController.java:869`), lock `KEY_GESTURE_TYPE_LOCK_SCREEN` (`KeyGestureController.java:900`));
  window shortcuts (snap, maximize, minimize, desks, next display) in `KEY_GESTURE_TYPE_MOVE_TO_NEXT_DISPLAY` (`DesktopModeKeyGestureHandler.kt:77`).
- Alt+Tab: `KeyboardQuickSwitchController.java:64`. Shortcut helper: `ShortcutHelperCoreStartable.kt:37`.
- Pointer: native `PointerChoreographer.h:123`; touchpad gestures
  `TouchpadInputMapper.h:44` with `external/libchrome-gestures`.

### 1.10 Clipboard and drag between apps

Clipboard `ClipboardService.java:146` (the copy overlay is off on desktop, `config_showClipboardConfirmation` (`SystemUIDesktopCommonOverlay/config.xml:159`)).
Drag: `performDrag` (`DragDropController.java:182`) with `isGlobalDrag` (`DragState.java:667`); on empty desktop or across screens
`DragAndDropController.java:93` (`enable_connected_displays_dnd` on).

### 1.11 Lock, switch, guest, sign out, sleep, shut down

| Action | Path |
|---|---|
| Lock | `lockNow` (`PhoneWindowManager.java:6252`) → `doKeyguardLocked` (`KeyguardViewMediator.java:2616`) |
| Switch user | on desktop always through the login screen: `config_userSwitchingMustGoThroughLoginScreen` (`DesktopCommon/config.xml:28`); `switchUser` (`UserController.java:2548`) (desktop dialog flag off) |
| Guest | Login creates it (`createGuest` (`UserRepositoryImpl.kt:200`)) and removes it when user 0 is back (`cleanupGuestUsers` (`PersonaSelectionScreenInteractor.kt:111`)); resume dialog `GuestResumeSessionReceiver.java:52` |
| Sign out | power menu `LogoutAction` (`GlobalActionsDialogLite.java:1248`) → `logoutUser` (`UserController.java:1186`) → user 0 (the Login app); button on the lock screen (`config_enableSignOutButtonOnKeyguardStatusBar` (`SystemUIDesktopCommonOverlay/config.xml:79`)) |
| Sleep | power key, lid, key gesture → `goToSleep` (`PowerManagerService.java:6793`) |
| Shut down / restart | `ShutDownAction` (`GlobalActionsDialogLite.java:951`) → `shutdown` (`ShutdownThread.java:178`) |

### 1.12 What turns the desktop on

| Switch | Where | Value for the VM desktop |
|---|---|---|
| Features `android.hardware.type.pc`, `freeform_window_management` | `desktop_core_hardware.xml:55` | present |
| `config_isDesktopModeSupported`, `config_canInternalDisplayHostDesktops` | `cuttlefish/config.xml:23` (framework default false) | true |
| Eligibility logic | `canEnterDesktopMode` (`DesktopStateImpl.kt:68`) | true |
| Override for tests | `desktop_mode_enforce_device_restrictions` (`DesktopStateImpl.kt:163`) (system property) | not needed |
| Flags on in `cp4a` | `enable_desktop_windowing_mode`, `enable_multiple_desktops_{backend,frontend}`, `enable_display_content_mode_management`, `enable_projected_display_desktop_mode`, `enable_connected_displays_*`, `enable_tile_resizing`, `scene_container`, `create_initial_user`, `hsu_device_provisioner` | on |
| Flags without a release value (off) | `enable_hsum_login_screen_in_sysui`, `desktop_user_switching_dialog`, `login_screen_allowlist_activities_permission` | off |
| The lunch choice Google lists uses `trunk_staging` flags, not release ones | `cf_AndroidProducts.mk:60` | there `desktop_user_switching_dialog` is on too |
| Multi-user config | `config_multiuserMaximumUsers` (`cuttlefish/config.xml:22`) = 4; `config_enableMultiUserUI` (`HsumDefaultConfigOverlay/config.xml:26`) | set |

### 1.13 Where AOSP stops

In AOSP: everything in 1.1 to 1.12. **Not** in AOSP, as far as the files read show:
- Google's launcher, assistant and device or web search (AOSP search finds apps only), Google accounts, Play, cloud
  sign-in and restore on the login screen, a setup wizard comparable to the Google one (AOSP `Provision` was not read).
- Desktop browser and Google's desktop apps, wallpapers, icons. `desktopai` in WM Shell looks like an API for an outside assistant (names only, not read).
- ARM translation: the VM product asks for `ndk_translation` (`AL_BINARY_TRANSLATION_MODE` (`cf_aosp_cf.mk:29`)), which is closed.
- Trust agents ("smart lock") and biometric matching code; real PC hardware bring-up (firmware, drivers, device HALs).

## 2. Dependency map

Machine-readable: `docs/desktop/dependencies.csv` (44 parts; lines = Java, Kotlin, C, C++, AIDL, Rust, proto in the Android 17
paths, tests left out, counted by script). Sizes: S < 500 lines, M < 3,000, L < 15,000, XL < 80,000, XXL above.
Some rows contain others (the reason says so), so **do not add the column up**. "Alone" = can be brought to the 4.2.2 line
without the Android 17 layers under it.

```mermaid
flowchart BT
  K["0 kernel 7.4 / GKI<br/>binder, sync_file, DRM, evdev, fscrypt"]
  H["1 HAL<br/>gralloc, composer, Gatekeeper, KeyMint"]
  SF["2 SurfaceFlinger + RenderEngine + Skia<br/>layer tree, transactions, sync"]
  G["3 libgui<br/>SurfaceControl, BLAST"]
  IN["4 input<br/>reader, dispatcher, choreographer"]
  RT["8 runtime<br/>ART, libcore, framework.jar, AIDL, aconfig"]
  WM["5 WindowManager<br/>containers, organizers, transitions, insets"]
  AT["6 ActivityTaskManager, PackageManager, Display, services"]
  US["7 users and storage<br/>HSUM, LockSettings, CE keys, vold"]
  LIB["8 libraries<br/>Kotlin, coroutines, Compose, Dagger, protobuf"]
  SH["9 WM Shell<br/>desks, headers, snap, tile, split, PiP"]
  UI["10 SystemUI<br/>bouncer, shade, power menu, shortcuts"]
  L3["11 Launcher3 + taskbar"]
  LG["12 Login app, Settings"]
  K --> H --> SF --> G --> WM
  K --> IN --> WM
  SF --> IN
  RT --> AT
  WM --> AT --> US
  WM --> SH
  G --> SH
  RT --> LIB --> SH
  SH --> UI
  SH --> L3
  US --> UI
  US --> LG
  LIB --> LG
```

| Layer | Part | Lines (A17) | Size | Ours | Alone |
|---|---|---|---|---|---|
| 0 kernel | kernel features (binder, sync_file, DRM, evdev, fscrypt) | not counted | M | partly | yes |
| 1 HAL | gralloc allocator and mapper (AIDL, minigbm) | 15,682 | XL | partly | no |
| 1 HAL | composer HAL (drm_hwcomposer) | 47,837 | XL | missing | no |
| 1 library | Skia of Android 17 | not counted | XXL | missing | no |
| 2 compositor | libui and RenderEngine | 39,585 | XL | partly | no |
| 2 compositor | SurfaceFlinger (layer tree, transactions, sync, frame timeline) | 92,807 | XXL | partly | no |
| 3 client graphics | libgui (SurfaceControl, BLAST, BufferQueue) | 51,020 | XL | partly | no |
| 4 input | input reader, choreographer, gestures | 39,244 | XL | partly | no |
| 4 input | input dispatcher (window info from SF, spy windows) | 15,480 | XL | partly | no |
| 5 WindowManager | WM window containers (Task, TaskFragment, DisplayArea) | 41,311 | XL | missing | no |
| 5 WindowManager | WM organizers (task, fragment, display area) | 6,512 | L | missing | no |
| 5 WindowManager | WM transitions and sync groups | 8,350 | L | missing | no |
| 5 WindowManager | WM insets controller | 2,671 | M | missing | no |
| 5 WindowManager | WindowManager rest (all of server/wm) | 201,059 | XXL | partly | no |
| 6 activity | ActivityTaskManager and ActivityManager | 159,696 | XXL | partly | no |
| 6 services | PackageManager and permissions | 168,023 | XXL | partly | no |
| 6 services | DisplayManager and display topology | 74,878 | XL | partly | no |
| 6 services | input services (KeyGestureController, keyboard) | 25,443 | XL | partly | no |
| 6 services | clipboard and drag and drop | 4,199 | L | partly | yes |
| 6 services | notifications service | 42,471 | XL | partly | no |
| 6 services | power, sleep, shutdown | 63,520 | XL | partly | yes |
| 7 users | users, HSUM boot, logout, guest | 15,415 | XL | partly | no |
| 7 users | credential storage (LockSettings, synthetic password) | 22,407 | XL | partly | no |
| 1 HAL | Gatekeeper and KeyMint HAL | 38,274 | XL | missing | no |
| 7 users | file encryption per user (vold, StorageManagerService) | 29,701 | XL | missing | no |
| 8 runtime | ART and libcore of Android 17 | 1,232,994 | XXL | partly | no |
| 8 runtime | framework classes of Android 17 (core/java) | 2,158,745 | XXL | partly | no |
| 8 runtime | android.window and SurfaceControl client API | 40,766 | XL | missing | no |
| 8 build | AIDL features (structured, stable, nullable) | not counted | L | missing | yes |
| 8 build | aconfig flags (tool and generated Flags) | not counted | M | missing | yes |
| 8 libraries | Kotlin, coroutines, Dagger, protobuf libraries | not counted | L | partly | yes |
| 8 libraries | Compose and AndroidX libraries | not counted | XXL | missing | no |
| 9 shell | WM Shell | 247,050 | XXL | missing | no |
| 9 shell | Shell: desktop mode and desks | 41,810 | XL | missing | no |
| 9 shell | Shell: window headers, resize, tiling | 37,687 | XL | missing | no |
| 9 shell | Shell: split, PiP, drag and drop, recents | 60,010 | XL | missing | no |
| 9 sysui | SystemUI libraries (frameworks/libs/systemui, SettingsLib) | 224,490 | XXL | missing | no |
| 10 sysui | SystemUI (all) | 1,041,644 | XXL | partly | no |
| 10 sysui | SystemUI: keyguard, bouncer, user switching | 95,682 | XXL | partly | no |
| 10 sysui | SystemUI: shade, status bar, quick settings, scenes | 343,223 | XXL | partly | no |
| 11 launcher | Launcher3 with Quickstep | 341,501 | XXL | partly | no |
| 11 launcher | Launcher3: taskbar | 57,503 | XL | missing | no |
| 12 apps | Login app (login screen) | 3,158 | L | missing | no |
| 12 apps | Settings: displays, users | 14,931 | L | partly | no |

Runtime details: ours is ART 5.1. `java.lang.invoke` is not the main blocker (no file of `services/core`, WM Shell or
`SystemUI/src` imports `MethodHandle`/`VarHandle`, 10 files of `core/java` do); `java.time` (API 26; our libcore has only
`Instant`, `ZoneId`, `ZonedDateTime`) is
imported by 134, 9 and 47 files of those three. Four facts that decide the routes:
1. **Shell drives WindowManager, WindowManager drives SurfaceFlinger.** A window header is a `SurfaceControl` child of the
   task's surface; a transition is one atomic transaction of buffers and geometry. 4.2.2 has neither, so no layer above 2
   can be taken without layer 2.
2. **system_server is one program.** `frameworks/base/services` is about 1.8 million lines and `core/java` 2.2 million (tests
   left out). Taking WindowManager means taking ActivityManager, then what those two call.
3. **The apps of 17 need the framework of 17.** By top-level class name alone, WM Shell imports 457 `android.*` and
   `com.android.internal.*` classes and 4.2.2 lacks 206; Launcher3 508 and 155; SystemUI 1,209 and 610. Classes that exist
   with fewer methods are not even counted.
4. **Building Android 17 needs a big machine:** Google asks for at least 400 GB free disk and 64 GB RAM
   (source.android.com, "setup/start/requirements", read 2026-12-27). Our Mac has about 230 GB free.

## 3. Routes

### (a) Raise our WindowManager and ActivityManager, layer by layer

| Step | Work | Size |
|---|---|---|
| a1 | SurfaceFlinger + libgui with `SurfaceControl` transactions, under the 4.2.2 framework; HWC and gralloc of today | XXL |
| a2 | Input window list from SurfaceFlinger, spy windows | XL |
| a3 | WindowContainer tree, Task, TaskFragment, DisplayArea in our WM and AM | XXL |
| a4 | Organizers, sync groups, transitions, insets | XL |
| a5 | Client API (`android.window`), the missing framework classes, newer libcore | XXL |
| a6 | Compose, AndroidX; then Shell, SystemUI, Launcher3 | XXL |

- **Breaks:** every step changes the path of every app; 4.2.2 behaviour has to be kept by hand each time. The phone shares
  SurfaceFlinger and WindowManager, so either two versions live in one tree or the phone pays the memory.
- **Reusable:** kernel 7.4 / GKI work, Mesa, ART 5.1, the corpus. Most of AC243 is replaced at a3.
- **Risk:** no Android 17 desktop code runs before a6. It is route (c) done in the wrong order.
- **First proof (1 to 2 days):** one `reparent` + crop transaction added to our SurfaceFlinger, seen in a screenshot.
  It shows the style of the work, not that the route arrives.

### (b) Take over whole blocks of Android 17 on our runtime

Blocks: (b1) SurfaceFlinger, libgui, libui, RenderEngine, Skia, inputflinger; (b2) `system_server` with WindowManager and
ActivityManager; (b3) framework.jar, ART, libcore; (b4) Shell, SystemUI, Launcher3; (b5) 4.2.2 behaviour on top. Each XXL.

- b1 alone needs the 17 toolchain (new C++, Rust, Soong) and bionic in a tree built with 4.2.2 make and bionic 5.1.
- b2 does not separate from b3 (section 2, fact 2 and 3). After b3 the "base" is Android 17 whatever we call it.
- **Breaks:** the phone completely (memory, 3.4 kernel, ARMv7 vendor graphics); app behaviour has to be re-created in b5.
- **Reusable:** corpus, look, kernel work. **Risk:** highest; nothing boots between b1 and b3.
- **First proof:** Android 17 `libgui` compiles in our tree. Likely to fail on the toolchain within the two days.

### (c) Start from Android 17 and bring our strengths there; phones stay on 4.2.2

| Step | Work | Size |
|---|---|---|
| c1 | Stock `aosp_cf_x86_64_desktop` in a VM | S (ready image) or L (own sync and build) |
| c2 | Our Linux 7.4 kernel under it | M |
| c3 | Our strengths as patches: old apps install, our look, our compatibility fixes | M each |
| c4 | arm64 product (the desktop product in AOSP is x86_64 only) | M |
| c5 | A product for real PCs: minigbm, drm_hwcomposer, Mesa instead of the virtual HALs | XL |

- **Breaks:** nothing on the phones. On the desktop, compared with our line: apps with `targetSdk` below 24 do not install
  (`MIN_INSTALLABLE_TARGET_SDK` (`PackageManagerService.java:587`), enforced in `MIN_INSTALLABLE_TARGET_SDK` (`InstallPackageHelper.java:1878`); a small patch), the VM
  product is 64-bit only (`core_64_bit_only` (`cf_desktop_common.mk:32`); 32-bit is a product change), memory need is many times that of 4.2.2
  (not measured), and old kernels (3.4, 3.18) are out.
- **Reusable:** 7.4 x86_64 kernel config, Mesa and DRM knowledge, the corpus runner as the compatibility judge, the device
  work (Pi 5, J7) for later. **Not reusable:** the 4.2.2 x86_64 userspace and our framework patches, for the desktop.
- **Risk:** build machine too small (section 2, fact 4); Android 17 userspace on unpatched mainline 7.4 may miss GKI-only features; two lines
  to maintain; Cuttlefish host tools on NixOS may need a Debian container or VM (none of these checked).
- **First proof (1 to 2 days):** screenshot of the login screen, then two freeform windows, from the stock product.

### Other ways looked at

- **Desktop made by us on 4.2.2** (AC243 plus taskbar, Android 7 style): the right way for 1 GB phones, and already the
  plan there. It is not D-047: no desks, no real login screen, and apps see the old API.
- **Shell alone on our WindowManager:** ruled out; Shell is the client half of the Android 17 WindowManager.

### Recommendation: (c)

It is the only route where Android 17's own desktop code can run soon (days if a ready image exists) instead of after
several XXL layers, and it is
what D-047 asks ("the real parts, not look-alikes") with the least new code: none for the login screen and the desktop.
It costs one decision: **the desktop line has Android 17 as its base**. CLAUDE.md rule 1 (base 4.2.2, newer Android is a
read-only reference, never built) and D-046 (`SDK_INT` 17) would get an exception for that line. **The owner must say yes
before anything is synced or built.** If the answer is no, the honest alternative is the small own desktop above, not (a).

**Proof that it holds:** step 1 and step 2 below. **Proof that it fails:** there is no ready image and the product does not build on the
machines we have; then nothing else of (c) can be done until there is a bigger build machine.

## 4. First ten steps of route (c)

| # | Step | Test in the VM | Size | Needs |
|---|---|---|---|---|
| 1 | Run the stock desktop product in Cuttlefish on an x86_64 Linux machine with KVM. Use a ready image from Google's CI if there is one for this target (not checked), else build | after first-boot setup and one reboot: screenshot of the Login screen; `am get-current-user` prints 0 | S or L | machine, owner's yes |
| 2 | Walk the workflow of section 1: add a user with a PIN, two windows, snap, a second desk, sign out | screenshots; `dumpsys activity activities` shows `windowingMode=freeform` | S | 1 |
| 3 | Sync and build the same product ourselves (release `cp4a`); record time, disk and RAM | own image passes step 2 | L | disk and RAM checked first |
| 4 | Boot it with our unpatched 7.4 kernel (`launch_cvd --kernel_path`; option not checked here) | `uname -r` says 7.4; login screenshot; log in | M | 1 |
| 5 | Run the 375-app corpus on it (adapt `scripts/a64/corpus.py`) | a pass number beside the 4.2.2 one | M | 2 |
| 6 | Old apps: lower the install floor, read what else step 5 blames | a `targetSdk` 17 corpus app installs without `adb` flags and opens in a window | M | 3, 5 |
| 7 | Add `SystemUIDesktopCommonOverlay`; second virtual display, arrange, unplug | screenshot: desktop status bar; windows come back after reconnect | S | 3 |
| 8 | arm64 product of the same desktop, for the Mac (HVF) and later the Pi 5 | login screenshot on arm64 | M to L | 3 |
| 9 | Product for a generic PC: minigbm, drm_hwcomposer, Mesa, 7.4; first in plain QEMU with virtio-gpu | login and two windows without any Cuttlefish part | XL | 4 |
| 10 | Real PC from a USB stick, internal disks untouched | photo of the login screen; mouse and keyboard work | L | 9, owner's yes for that machine |

Two subagents at once: 1+2 by one while the other prepares 3 (sync); then 4 with 7; 5 with 8; 6 alone with 9 starting.
One build machine means only one full build at a time.

The phone line is not touched: AC243 steps 3 to 6 (`docs/spikes/WINDOW-STACKS.md`) go on independently.

## 5. Not checked

- Nothing was run, built or booted. Whether Google's CI has a ready desktop image, what the laptop has (disk, RAM, KVM),
  memory use of the Android 17 desktop, and Android 17 on an unpatched 7.4 kernel: all unknown.
- Read by name and entry line, not in full: WM Shell, SystemUI, Launcher3, system_server. Line numbers point at the entry
  of a step, not at every branch.
- Flag values were resolved by applying the release configs `ap2a` to `cp4a` and the mainline ones in order by script, not
  by running the AOSP flag tool.
- The import counts of section 2 compare class names only.
- `build/make`'s `handheld_system.mk` and the sysconfig "preinstalled packages" lists were not read.
- "Ours" in the CSV was judged from file presence and size, not behaviour.

## 6. Sources downloaded for this study

All from android.googlesource.com at tag `android-17.0.0_r2`, into the session's scratch folder (not into the project):
`packages/apps/Login` archive (107 KB), `build/release` `aconfig/` archive (1.4 MB), the manifest, and single files of
`build/make` and `device/google/cuttlefish`.

## 7. Traps found while reading

- Booting to user 0 without the Login app gives an empty screen (SystemUI's own login scene is a stub).
- The framework defaults are "no desktop" (`config_isDesktopModeSupported` (`core/config.xml:8020`) is false): a device product must set them.
- The DesktopCommon overlay forces switching through the login screen: without the Login app users cannot switch.

## 8. Files behind the short names

Under `ref/android-17/` unless marked `Login:` or `googlesource:`.

- `ActivityAllAppsContainerView.java` = packages/apps/Launcher3/src/com/android/launcher3/allapps/ActivityAllAppsContainerView.java
- `AndroidManifest.xml` = Login:AndroidManifest.xml
- `AuthenticationInteractor.kt` = frameworks/base/packages/SystemUI/src/com/android/systemui/authentication/domain/interactor/AuthenticationInteractor.kt
- `BouncerInteractor.kt` = frameworks/base/packages/SystemUI/src/com/android/systemui/bouncer/domain/interactor/BouncerInteractor.kt
- `ClipboardService.java` = frameworks/base/services/core/java/com/android/server/clipboard/ClipboardService.java
- `CloseAppTaskbarShortcut.kt` = packages/apps/Launcher3/quickstep/src/com/android/launcher3/taskbar/CloseAppTaskbarShortcut.kt
- `DefaultAppSearchAlgorithm.java` = packages/apps/Launcher3/src/com/android/launcher3/allapps/search/DefaultAppSearchAlgorithm.java
- `DesktopCommon/config.xml` = frameworks/base/packages/overlays/DesktopCommon/res/values/config.xml
- `DesktopInteractor.kt` = frameworks/base/packages/SystemUI/src/com/android/systemui/desktop/domain/interactor/DesktopInteractor.kt
- `DesktopModeKeyGestureHandler.kt` = frameworks/base/libs/WindowManager/Shell/src/com/android/wm/shell/desktopmode/DesktopModeKeyGestureHandler.kt
- `DesktopModeWindowDecorViewModel.java` = frameworks/base/libs/WindowManager/Shell/src/com/android/wm/shell/windowdecor/DesktopModeWindowDecorViewModel.java
- `DesktopPersistentRepository.kt` = frameworks/base/libs/WindowManager/Shell/src/com/android/wm/shell/desktopmode/data/persistence/DesktopPersistentRepository.kt
- `DesktopRepositoryInitializerImpl.kt` = frameworks/base/libs/WindowManager/Shell/src/com/android/wm/shell/desktopmode/data/DesktopRepositoryInitializerImpl.kt
- `DesktopStateImpl.kt` = frameworks/base/libs/WindowManager/Shell/shared/src/com/android/wm/shell/shared/desktopmode/DesktopStateImpl.kt
- `DesktopTasksController.kt` = frameworks/base/libs/WindowManager/Shell/src/com/android/wm/shell/desktopmode/DesktopTasksController.kt
- `DesktopTasksLimiter.kt` = frameworks/base/libs/WindowManager/Shell/src/com/android/wm/shell/desktopmode/DesktopTasksLimiter.kt
- `DesktopTilingWindowDecoration.kt` = frameworks/base/libs/WindowManager/Shell/src/com/android/wm/shell/windowdecor/tiling/DesktopTilingWindowDecoration.kt
- `DisplayContent.java` = frameworks/base/services/core/java/com/android/server/wm/DisplayContent.java
- `DisplayTopologyCoordinator.java` = frameworks/base/services/core/java/com/android/server/display/DisplayTopologyCoordinator.java
- `DisplayTopologyPreferenceController.kt` = packages/apps/Settings/src/com/android/settings/connecteddevice/display/DisplayTopologyPreferenceController.kt
- `DragAndDropController.java` = frameworks/base/libs/WindowManager/Shell/src/com/android/wm/shell/draganddrop/DragAndDropController.java
- `DragDropController.java` = frameworks/base/services/core/java/com/android/server/wm/DragDropController.java
- `DragResizeInputListener.java` = frameworks/base/libs/WindowManager/Shell/src/com/android/wm/shell/windowdecor/dragresize/DragResizeInputListener.java
- `DragState.java` = frameworks/base/services/core/java/com/android/server/wm/DragState.java
- `ExternalDisplayPolicy.java` = frameworks/base/services/core/java/com/android/server/display/ExternalDisplayPolicy.java
- `GlobalActionsDialogLite.java` = frameworks/base/packages/SystemUI/src/com/android/systemui/globalactions/GlobalActionsDialogLite.java
- `GuestResumeSessionReceiver.java` = frameworks/base/packages/SystemUI/src/com/android/systemui/GuestResumeSessionReceiver.java
- `HsuAsLogin/config.xml` = frameworks/base/packages/overlays/HsuAsLogin/res/values/config.xml
- `HsumBootUserInitializer.java` = frameworks/base/services/core/java/com/android/server/pm/HsumBootUserInitializer.java
- `HsumDefaultConfigOverlay/config.xml` = frameworks/base/packages/overlays/HsumDefaultConfigOverlay/res/values/config.xml
- `InstallPackageHelper.java` = frameworks/base/services/core/java/com/android/server/pm/InstallPackageHelper.java
- `KeyGestureController.java` = frameworks/base/services/core/java/com/android/server/input/KeyGestureController.java
- `KeyboardQuickSwitchController.java` = packages/apps/Launcher3/quickstep/src/com/android/launcher3/taskbar/KeyboardQuickSwitchController.java
- `KeyguardViewMediator.java` = frameworks/base/packages/SystemUI/src/com/android/systemui/keyguard/KeyguardViewMediator.java
- `LockSettingsService.java` = frameworks/base/services/core/java/com/android/server/locksettings/LockSettingsService.java
- `LoginLauncherActivity.kt` = Login:java/com/android/login/LoginLauncherActivity.kt
- `ManageWindowsTaskbarShortcut.kt` = packages/apps/Launcher3/quickstep/src/com/android/launcher3/taskbar/ManageWindowsTaskbarShortcut.kt
- `NewWindowTaskbarShortcut.kt` = packages/apps/Launcher3/quickstep/src/com/android/launcher3/taskbar/NewWindowTaskbarShortcut.kt
- `PackageManagerService.java` = frameworks/base/services/core/java/com/android/server/pm/PackageManagerService.java
- `PersonaSelectionScreenInteractor.kt` = Login:java/com/android/login/domain/PersonaSelectionScreenInteractor.kt
- `PhoneWindowManager.java` = frameworks/base/services/core/java/com/android/server/policy/PhoneWindowManager.java
- `PipDisplayReconnectHandler.kt` = frameworks/base/libs/WindowManager/Shell/src/com/android/wm/shell/desktopmode/PipDisplayReconnectHandler.kt
- `PointerChoreographer.h` = frameworks/native/services/inputflinger/PointerChoreographer.h
- `PowerManagerService.java` = frameworks/base/services/core/java/com/android/server/power/PowerManagerService.java
- `RootTaskDesksOrganizer.kt` = frameworks/base/libs/WindowManager/Shell/src/com/android/wm/shell/desktopmode/multidesks/RootTaskDesksOrganizer.kt
- `RootWindowContainer.java` = frameworks/base/services/core/java/com/android/server/wm/RootWindowContainer.java
- `ShortcutHelperCoreStartable.kt` = frameworks/base/packages/SystemUI/src/com/android/systemui/keyboard/shortcut/ShortcutHelperCoreStartable.kt
- `ShutdownThread.java` = frameworks/base/services/core/java/com/android/server/power/ShutdownThread.java
- `StorageManagerService.java` = frameworks/base/services/core/java/com/android/server/StorageManagerService.java
- `SyntheticPasswordManager.java` = frameworks/base/services/core/java/com/android/server/locksettings/SyntheticPasswordManager.java
- `SystemServer.java` = frameworks/base/services/java/com/android/server/SystemServer.java
- `SystemUIDesktopCommonOverlay/config.xml` = frameworks/base/packages/overlays/SystemUIDesktopCommonOverlay/res/values/config.xml
- `TaskbarAllAppsController.java` = packages/apps/Launcher3/quickstep/src/com/android/launcher3/taskbar/allapps/TaskbarAllAppsController.java
- `TaskbarManagerImpl.java` = packages/apps/Launcher3/quickstep/src/com/android/launcher3/taskbar/TaskbarManagerImpl.java
- `TaskbarRecentAppsController.kt` = packages/apps/Launcher3/quickstep/src/com/android/launcher3/taskbar/TaskbarRecentAppsController.kt
- `TouchpadInputMapper.h` = frameworks/native/services/inputflinger/reader/mapper/TouchpadInputMapper.h
- `UserController.java` = frameworks/base/services/core/java/com/android/server/am/UserController.java
- `UserHelper.java` = frameworks/base/services/core/java/com/android/server/wm/UserHelper.java
- `UserManagerService.java` = frameworks/base/services/core/java/com/android/server/pm/UserManagerService.java
- `UserRepository.kt` = Login:java/com/android/login/data/UserRepository.kt
- `UserRepositoryImpl.kt` = Login:java/com/android/login/data/UserRepositoryImpl.kt
- `UserSelectionScene.kt` = frameworks/base/packages/SystemUI/compose/features/src/com/android/systemui/login/ui/composable/UserSelectionScene.kt
- `VeiledTaskResizer.kt` = frameworks/base/libs/WindowManager/Shell/src/com/android/wm/shell/windowdecor/dragresize/VeiledTaskResizer.kt
- `WMShell.java` = frameworks/base/packages/SystemUI/src/com/android/systemui/wmshell/WMShell.java
- `WindowOrganizerController.java` = frameworks/base/services/core/java/com/android/server/wm/WindowOrganizerController.java
- `build_id.mk` = googlesource:build_id.mk
- `cf_AndroidProducts.mk` = googlesource:cf_AndroidProducts.mk
- `cf_aosp_cf.mk` = googlesource:cf_aosp_cf.mk
- `cf_desktop_common.mk` = googlesource:cf_desktop_common.mk
- `core/config.xml` = frameworks/base/core/res/res/values/config.xml
- `cuttlefish/config.xml` = googlesource:cf_config.xml
- `desktop_core_hardware.xml` = googlesource:desktop_core_hardware.xml
- `hsu_as_login.mk` = googlesource:hsu_as_login.mk
- `hsum_common.mk` = googlesource:hsum_common.mk
