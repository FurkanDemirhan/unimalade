**The first release you can install without building anything.** Android 4.2.2 with the ART runtime, for the **Samsung Galaxy S III Mini Value Edition (GT-I8200Q)**. It runs many apps made for Android 5 to 10.

### Install
Guide: **[English](https://github.com/FurkanDemirhan/unimalade/blob/main/wiki/Install.md)** · **[Türkçe](https://github.com/FurkanDemirhan/unimalade/blob/main/wiki/Kurulum.md)**

| File | What it is |
|---|---|
| `unimalade-recovery-v3.tar` | The recovery, for Odin or Heimdall. Install it first |
| `unimalade-installer-r174.zip` | The system. Copy it to the SD card or the internal storage, do not unpack it |

- **There are no Samsung files in it.** The installer takes them from the Samsung software on your phone, so do not delete that before.
- Needs firmware **I8200QJVUAOI1** on the phone, or its `CODE_` file on the SD card.
- Tried twice on a real GT-I8200Q, from Samsung's software: with an SD card and without one.

### Please read before you start
- **You do this at your own risk. It deletes all apps and settings.** Make the EFS backup that the guide shows: it holds your IMEI.
- **Calls, SMS and mobile data were never tested with a SIM card.** Do not use a phone you need.
- Vibration does not work on our test phone. GPS was not tested outside.
- It is a test build: its system apps are signed with public test keys, and a computer you allow for USB debugging gets full access. Not for banking or work.
- Only for the GT-I8200Q. **Not** for the GT-I8190.

### New since r170
- **Installer and recovery, for everybody.** The recovery makes a backup of your IMEI and can no longer erase your photos with one tap.
- Apps that use one of 22 functions no longer crash; Android 10 offers them, and they were hidden here.
- Very large pictures no longer crash an app when memory is short.
- A crash when searching for devices in the network (KDE Connect) is fixed.
- Official firmware on the SD card can be read by the installer.

### State (source commit @SHA@)
- On the phone: 10,850 self-test checks pass, none fails.
- 322 of 375 open-source apps open in the emulator (321 to 325 in the last ten versions, a few apps are unreliable there). Mastodon, Tusky, an e-book reader and KDE Connect were also opened on the phone.
- Known: the Bluetooth service can crash once at the first start; it restarts by itself.

### Source code and licences
- `jbr-patches-*.tar.gz`: our patches for every AOSP project, the overlay and the kernel patches; also the source of the recovery's busybox (GPL-2.0)
- `aosp-art.diff.xz`: the ART tree as a diff (also holds a few changes made after r174 for the Galaxy J7, not tested on this phone); `jbr-default-manifest.xml`, `jbr-local-manifest.xml`: manifests for `repo`
- Kernel 3.4.113 (GPL-2.0): [source](https://github.com/FurkanDemirhan/android_kernel_samsung_goldenve3g)
- Apps by others in the image, unchanged unless noted: [F-Droid](https://gitlab.com/fdroid/fdroidclient) 2.0.3 and [Aurora Store](https://gitlab.com/AuroraOSS/AuroraStore) 4.8.4 and [BCR](https://github.com/chenxiaolong/BCR) 3.12 (GPL-3.0), [microG](https://github.com/microg/GmsCore) 0.3.18 (Apache-2.0), the web engine of [Cromite](https://github.com/uazo/cromite) 153.0.8010.37 (GPL-3.0, repackaged by `scripts/webview/package.sh`). All licence texts: Settings, About phone, Legal information
- `SHA256SUMS`: checksums of all files

Found a bug? Please use the [forms](https://github.com/FurkanDemirhan/unimalade/issues/new/choose), and never post your IMEI. This is a hobby project, not affiliated with Google or Samsung.
