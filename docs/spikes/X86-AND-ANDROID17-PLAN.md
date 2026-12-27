# Plan: ARM apps on x86_64 PCs, and Android 11 to 17 features

> Written by a Haiku subagent from READMEs only (2026-12-26). The choice between Digitalis (berberis) and dynarmic is **not decided**: check berberis against ART 5.1 first.


Status: research only. No source changed, nothing built, no device or container touched.
"not checked" means I did not verify the claim. Local paths are relative to /Volumes/Android-Source.

## 1. ARM apps on x86_64

### 1a. Digitalis (Apache-2.0)

- Repo: https://github.com/DigitalisX64/digitalis (default branch `android16`; licence: Apache-2.0 per GitHub API, LICENSE file is Apache 2.0).
- What it is: an arm64-to-x86_64 translator for AOSP 16, "based on Berberis" (https://github.com/DigitalisX64/digitalis/blob/android16/docs/how-it-works.md).
- Berberis is Google's translator in AOSP; upstream only publishes a RISC-V backend. Digitalis adds an ARM64 backend. The README says Google's closed `libndk_translation.so` (ARM64 backend) is in Google APIs x86_64 emulator images from Android 14 to 17, which is a reference, not something we can use.
- Guest and host: arm64 guest, x86_64 host (README, same URL as above).
- Needs from Android (from the README and docs): the AOSP 16 tree pinned to `android16-qpr2-release`; the `ro.dalvik.vm.native.bridge` property; `/system/etc/berberis/cpuinfo.arm64.txt`; binfmt_misc handlers for arm64 binaries; a Docker build (`docker/`).
- Native bridge interface version, linker namespaces, bionic features, ART version: not checked (I read the README and the how-it-works doc only, not the source).
- Verdict: not portable to our 4.2.2 base. It is a whole AOSP 16 translator. Useful as a reference for the design (how the bridge is wired) and for its test samples, not as code to import.

### 1b. dynarmic (0BSD)

- Repo: https://github.com/azahar-emu/dynarmic (default `master`). Licence: 0BSD (`LICENSE.txt`, https://github.com/azahar-emu/dynarmic/blob/master/LICENSE.txt). No Android parts in the top-level tree (`src`, `externals`, `tests`, `docs`, `CMakeLists.txt`).
- Guests (README, https://github.com/azahar-emu/dynarmic/blob/master/README.md): ARMv3 to v7-A, 32-bit v8 (arm32 mode), 64-bit v8 (arm64).
- Hosts: x86-64 and AArch64 only; the README says "no plans to support any 32-bit architecture", which is fine for an x86_64 PC.
- Language and build: C++20 (`CMakeLists.txt` line 37), CMake. Required: Boost 1.57 or newer (`find_package(Boost 1.57 REQUIRED)`), plus optional fmt 9, mcl 0.1.14, tsl-robin-map, oaknut 2.0.1, biscuit 0.9.1, xbyak 7, Zydis 4. Bundled copies live in `externals/` (biscuit, catch, fmt, mcl, oaknut, robin-map, xbyak, zycore, zydis). Licences of those dependencies: not checked.
- Engine API: "bring your own memory system" (README), so the guest's address space is ours to map.
- What we must write around it (not in dynarmic): a loader for guest ELF libraries (ARM ELF, relocations, linker); syscall translation for guest Linux/bionic calls; JNI and libc call bridges between guest and host; signal handling (guest SIGSEGV/SIGILL, fault recovery); threads and TLS per guest thread; the native bridge glue for ART 5.1 (section 1c).

### 1c. What ART 5.1 offers (local files)

- Interface struct: `NativeBridgeCallbacks` in `ref/android-5.1/system/core/include/nativebridge/native_bridge.h:78`. Its version is checked against `kNativeBridgeCallbackVersion = 1` in `ref/android-5.1/system/core/libnativebridge/native_bridge.cc:99` and `VersionCheck` (line 142).
- Entry points the loader uses (same file): `dlsym` of the exported callbacks symbol (line 179), `callbacks->initialize(...)` (line 407), `callbacks->loadLibrary(...)` (line 468), `callbacks->getTrampoline(...)` (line 476). `SetupEnvironment` at line 324 sets the environment for the bridged process.
- ART side: `ref/android-5.1/art/runtime/native_bridge_art_interface.cc:106-114` holds `NativeBridgeRuntimeCallbacks` (ART tells the bridge the method shorty and asks for native methods of a class) and `LoadNativeBridge`.
- So the 5.1 ART path already exists: a library that exports a v1 `NativeBridgeCallbacks` is enough to load arm code. Whether ART 5.1 on our 4.2.2 framework actually calls it on x86: not checked (no test run).

### Recommendation

Path: build our own native bridge library for 4.2.2 on x86_64, using **dynarmic** as the CPU engine (0BSD, C++20, x86-64 host). Do not port Digitalis: it needs AOSP 16 and Berberis.

Reason: dynarmic is a library with no Android code, so the work is in the bridge, not in an AOSP port. The 4.2.2 + ART 5.1 path already has the callback interface.

Risks:
- The bridge (loader, syscalls, JNI/libc bridge, signals, TLS) is large: XL. It must survive ART's threads and the JIT.
- Dynarmic is C++20 and the 4.2.2 build (Clang/GCC in the container) may not compile it without work: not checked.
- ARM32 apps need the v7 path; arm64 apps need 64-bit guest support and a 64-bit ART. Our base is 32-bit ART, so arm64 guests need a different runtime: not checked.
- Dependency licences (Boost, fmt, mcl, oaknut...) must be checked before we ship (not checked).

First experiment (small, inside `scripts/dsh`, x86_64 host):
1. Build dynarmic standalone (CMake, tests off) and run one arm32 instruction block (for example `ADD r0, r1, r2`) with known inputs; check the register result. Log size and build time.
2. If that works, load a fixed arm32 ELF with a 20-line loader and call one function. No ART yet.

Decision needed from you: the project rules (CLAUDE.md rule 1 and memory "Android 10 ceiling") still say nothing above Android 10 and the 4.2.2 base. Changing that is your call; I did not change it.

## 2. Android 11 to 17: features to port (at most 25)

AOSP branches: not checked here. First step is `git ls-remote https://android.googlesource.com/platform/frameworks/base 'refs/tags/android-1*'` to list the public `android-11.0.0_r*` to `android-17*` tags.

Size: S (days), M (weeks), L (months), XL (many months). "WM" = needs new window management.

Desktop mode first:

| # | Feature | Android | Size | WM | Note |
|---|---|---|---|---|---|
| 1 | Freeform windows | 7+ (desktop flags later) | XL | yes | core of desktop mode |
| 2 | Desktop windowing mode | 15-16 (not checked) | XL | yes | builds on #1 |
| 3 | Taskbar | 13+ (not checked) | L | yes | launcher side |
| 4 | Multi-display (display topology) | 10-11 (not checked) | L | yes | needed for external monitors |
| 5 | Multi-window split screen | 7+ | M | yes | |
| 6 | Picture in picture | 8+ | M | yes | |
| 7 | Resizable activities | 7+ | M | yes | prereq for #1 |
| 8 | Pointer icons and capture | 7-8 (not checked) | M | no | mouse |
| 9 | Right-click context menus | 7+ (not checked) | S | no | mouse |
| 10 | Keyboard shortcut groups | 7+ (not checked) | S | no | keyboard |
| 11 | Activity embedding (large screens) | 12L (not checked) | L | yes | |
| 12 | Per-app locale | 13+ (not checked) | S | no | |
| 13 | Edge-to-edge and window insets | 15 (not checked) | M | partial | app compat |
| 14 | Scoped storage | 10-11 (not checked) | M | no | app compat, needed for modern apps |
| 15 | One-time runtime permission | 11 (not checked) | S | no | |
| 16 | Package visibility filtering | 11 (not checked) | M | no | app compat |
| 17 | 16 KB page size | 15 (not checked) | M | no | already done on arm64 test build (commit 19779ef) |
| 18 | ART and runtime updates via APEX/Mainline | 10+ (not checked) | XL | no | out of scope for 4.2.2 |
| 19 | SELinux stricter policy | 11+ (not checked) | L | no | security |
| 20 | Notification permission (runtime) | 13 (not checked) | S | no | |
| 21 | Predictive back | 13-14 (not checked) | S | no | UI, opt-in |
| 22 | Per-app language settings | 13 (not checked) | S | no | duplicate of #12, keep one |
| 23 | Foreground service types | 14 (not checked) | M | no | app compat |
| 24 | Exact alarm permission | 12-14 (not checked) | S | no | app compat |
| 25 | Install-time 64-bit requirement | 11+ (not checked) | S | no | informational |

Note: the entries marked "not checked" come from general knowledge, not from the AOSP source. Verify each against the tag before we commit to it.

## 3. Second tracker for Android 11 to 17

Proposal (no code written):
- New data file: `docs/feature-tracker/features-11-17.csv`, same columns as `features.csv` (`android_version,category,feature,type,status,evidence,effort,hardware_needs,notes`) plus `window_mgmt` (yes, no, partial).
- Script: extend `scripts/feature-tracker.py` to take a CSV path and output name (`--csv`, `--out`), so it writes `docs/feature-tracker/SUMMARY-11-17.md` and `docs/img/feature-tracker-11-17.svg`. The existing 4.3 to 10 output stays as it is. Its `ver()` parser already handles 11 to 17.
- Summary: a new `docs/feature-tracker/SUMMARY-11-17.md`.
- README: a second "Feature tracker, Android 11 to 17" heading under the existing one (README line 56 area), with its own image and count line. The README text that says "Android 10" should read "Android 4.3 to 10" to stop implying nothing else exists.
- Refresh: add the new CSV to `scripts/refresh-readme-tracker.sh`.

Not checked: whether `readme-tracker.py` also rewrites README text (it may need the same change).

## What I could not check
- Digitalis source: native bridge version, linker namespaces, bionic, ART version, build system beyond the README.
- Dynarmic dependency licences and whether it builds with our container compiler.
- Public AOSP 11 to 17 tags and the exact version of each feature.
- Whether ART 5.1 on the 4.2.2 framework calls the native bridge on x86.
