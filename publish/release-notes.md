**Calls have sound now, and mobile data works.** If you installed r174, please update: there you hear nothing in a call.

Android 4.2.2 with the ART runtime, for the **Samsung Galaxy S III Mini Value Edition (GT-I8200Q)**. It runs many apps made for Android 5 to 10.

### Install
Guide: **[English](https://github.com/FurkanDemirhan/unimalade/blob/main/wiki/Install.md)** · **[Türkçe](https://github.com/FurkanDemirhan/unimalade/blob/main/wiki/Kurulum.md)**

| File | What it is |
|---|---|
| `unimalade-recovery-v3.tar` | The recovery, for Odin or Heimdall. Install it first |
| `unimalade-installer-r180.zip` | The system. Copy it to the SD card or the internal storage, do not unpack it |

- **There are no Samsung files in it.** The installer takes them from the Samsung software on your phone, so do not delete that before.
- Needs firmware **I8200QJVUAOI1** on the phone, or its `CODE_` file on the SD card.
- Tried twice on a real GT-I8200Q, from Samsung's software: with an SD card and without one.

### Please read before you start
- **You do this at your own risk. It deletes all apps and settings.** Make the EFS backup that the guide shows: it holds your IMEI.
- MMS and calls with a Bluetooth headset are not tested. Do not make it the only phone you rely on.
- Vibration does not work on our test phone. GPS was not tested outside.
- It is a test build: its system apps are signed with public test keys, and a computer you allow for USB debugging gets full access. Not for banking or work.
- Only for the GT-I8200Q. **Not** for the GT-I8190.

### New since r179
Small fixes for rare cases, found by reviewing our own changes:
- An app with restricted background activity, or with an odd start request, could crash.
- The network service could get stuck in an endless loop.
- A headset button press could answer a call that began to ring at that moment.
- Command line tools could crash at the start when the memory layout was unlucky.

### New since r174
- **Calls: you hear each other.** A file with four settings was missing.
- **Mobile data works.** The phone now knows the access points of networks all over the world, before only 22.
- **Data roaming is off** on a new installation. AOSP turns it on, which can be expensive abroad.
- Pulling a headset out during a call no longer mutes you (not tested yet).
- Bluetooth no longer crashes when it is switched off while it starts.
- An endless loop in the network service is fixed; it used the processor and the battery.
- Several crashes in Settings are fixed (Storage, Status, Languages, Licenses).

Tried with a real SIM card (Turk Telekom): calls out and in, SMS out and in, speaker, mute, mobile data.

### Update from r174
Install the recovery file only if you do not have it yet. Then install the new zip in the recovery, **without wiping data**: your apps and settings stay. Afterwards open Settings, More, Mobile networks, Access Point Names, and choose **Reset to default** in the menu, so that mobile data finds your network. Data roaming keeps the setting it had: switch it off there if you do not want it.

### State (source commit @SHA@)
- On the phone: 10,851 self-test checks pass.
- 323 of 375 open-source apps open in the emulator (321 to 325 in the last versions, a few apps are unreliable there). Mastodon, Tusky, an e-book reader and KDE Connect were also opened on the phone.

### Source code and licences
- `jbr-patches-*.tar.gz`: our patches for every AOSP project, the overlay and the kernel patches; also the source of the recovery's busybox (GPL-2.0)
- `aosp-art.diff.xz`: the ART tree as a diff ; `jbr-default-manifest.xml`, `jbr-local-manifest.xml`: manifests for `repo`
- Kernel 3.4.113 (GPL-2.0): [source](https://github.com/FurkanDemirhan/android_kernel_samsung_goldenve3g)
- Apps by others in the image, unchanged unless noted: [F-Droid](https://gitlab.com/fdroid/fdroidclient) 2.0.3 and [Aurora Store](https://gitlab.com/AuroraOSS/AuroraStore) 4.8.4 and [BCR](https://github.com/chenxiaolong/BCR) 3.12 (GPL-3.0), [microG](https://github.com/microg/GmsCore) 0.3.18 (Apache-2.0), the web engine of [Cromite](https://github.com/uazo/cromite) 153.0.8010.37 (GPL-3.0, repackaged by `scripts/webview/package.sh`). All licence texts: Settings, About phone, Legal information
- `SHA256SUMS`: checksums of all files

Found a bug? Please use the [forms](https://github.com/FurkanDemirhan/unimalade/issues/new/choose), and never post your IMEI. This is a hobby project, not affiliated with Google or Samsung.
