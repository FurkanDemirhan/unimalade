# Install on the GT-I8200Q

*[Türkçe](Kurulum)*

> **Download:** [release r180](https://github.com/FurkanDemirhan/unimalade/releases/tag/v2026.12.31-r180), 31 December 2026. The installer was tried twice on a real GT-I8200Q from Samsung's software (with r170 and r174), with an SD card and without one.

**Read first**
- You do this at your own risk. Something can go wrong, and you may lose the warranty.
- **All apps and settings are deleted.** Copy your photos, contacts and messages to a safe place first.
- Calls, SMS and mobile data work on our phone with a Turk Telekom SIM. MMS is not tested. Do not make it the only phone you rely on.

## You need
- A GT-I8200Q with Samsung's software. Check: Settings, About phone, Model number.
- A Windows PC with **Odin** 3.09 or newer and Samsung's USB driver. On Linux and macOS, **Heimdall** does the same job.
- A USB cable that carries data.
- A microSD card, formatted as **FAT32**, with 1 GB free. exFAT does not work. (Without a card: copy the zip
  to the internal storage over USB, and choose "install zip from internal storage" in step 5. The backup in step 4 then needs a PC with adb.)
- A battery charged to at least 50 %.

From the release page:

| File | What it is |
|---|---|
| `unimalade-recovery-v3.tar` | The recovery: a small menu that installs the system |
| `unimalade-installer-r180.zip` | The system itself |

You do **not** have to look for Samsung's drivers. We may not share them, so the installer takes them from the software that is on your phone now.
**So do not delete the system before you install.**

## 1. Is your version the right one?
Look at Settings, About phone, **Build number**: the part after the dot. (The baseband has another number, that is normal.) The installer needs the files of version **I8200QJVUAOI1**, the last one from Samsung.
- **You have it:** go on with step 2.
- **You have another one:** get the official firmware I8200QJVUAOI1, unpack it, and copy the file that starts with `CODE_` to the SD card. Leave 2 GB
  of space free. The installer takes the files from there.

If you do not know, go on. The installer checks every file **before** it changes the system, and stops if one is missing.

## 2. Prepare
1. Copy `unimalade-installer-r180.zip` to the SD card. Do not unpack it.
2. Put the card into the phone.

## 3. Install the recovery
1. Turn the phone off.
2. Hold **Volume down + Home + Power** until a warning appears. Press **Volume up**. This is download mode.
3. Start Odin and connect the phone. A field with "COM" lights up.
4. **Turn "Auto Reboot" off.** Never turn "Re-Partition" on.
5. Click **PDA** (or **AP**), choose `unimalade-recovery-v3.tar`, click **Start** and wait for **PASS**.

With Heimdall: unpack the tar and run `heimdall flash --RECOVERY recovery.img --no-reboot`.

## 4. Make a backup of your IMEI
1. Take the battery out, wait a few seconds and put it back.
2. Hold **Volume up + Home + Power** until "Unimalade recovery v3" appears.
3. Move with the volume keys, choose with the Home or Power key.
4. Choose **backup kernel, recovery, EFS to SD card**. Wait for "Backup in ...".
   Without a card, on the PC: `adb shell jbr-backup /tmp/backup`, then `adb pull /tmp/backup`.

Copy the folder `jbr-backup` from the card to your PC later. `efs.img` holds your IMEI: without it a broken phone may never make calls again.
**Keep it private and never send it to anyone**, also not to us.

## 5. Install Unimalade
1. Choose **install zip from SD card**, then the zip.
2. It says that the zip is not signed. Choose **Yes**, if you got it from our release page.
3. Wait. It takes about 5 minutes. Do not take the battery out.
4. At the end it says **"Done. Unimalade is installed."**
5. Choose **wipe data (keeps internal storage)**. Without this the phone may not start.
6. Choose **reboot system now**. The first start takes some minutes.

**It stops with "Nothing on the phone was changed"?** Read the line above it and look at [Problems and questions](Problems-and-questions).

**It stops with "DO NOT REBOOT"?** Stay in the recovery and install the same zip again. It goes on where it stopped.

## 6. After the first start
- F-Droid and Aurora Store are there for apps. You do not need a Google account.
- Modern web pages inside apps: Settings, Web view. It needs more memory, so it is off.

## Update from an older Unimalade
1. In the recovery choose **install zip from SD card** (or from internal storage) with the new zip. **Do not wipe data:** apps and settings stay.
2. From r174 or older: afterwards open Settings, More, Mobile networks, Access Point Names, press the menu key and choose **Reset to default**. Without
   this there is no mobile data. Look at **Data roaming** on the page before: older versions had it switched on.
