# Problems and questions

*[Türkçe](Sorunlar-ve-sorular)*

## The installer stops
| Message | What to do |
|---|---|
| this is not a GT-I8200 | Your phone is another model. Do not go on. |
| battery at ... % | Charge the phone to at least 25 %. It can charge while it is off. |
| Cannot mount /sdcard (no card?) | Format the card as FAT32 on a PC and copy the zip again. |
| files are missing | Copy the official `CODE_..._I8200QJVUAOI1_....tar.md5` to the SD card and start again. |
| your files are from another firmware version | The same. |
| no room for ... bytes | Free some space on the SD card. |
| ... in the zip is damaged | Download the zip again and copy it again. |

## The phone does not start
- **The first start takes some minutes.** Wait 10 minutes.
- **It hangs at the logo:** go into the recovery (Volume up + Home + Power) and choose **wipe data (keeps internal storage)**.
- **Nothing helps:** install the zip again, or go [back to stock](Back-to-stock). As long as download mode opens, the phone can be saved.

## Pages and stores do not load, "certificate" errors
Look at the clock. After the battery was out, the phone starts in the year 2014, and then every secure connection fails. With a SIM card or Wi-Fi the
time comes by itself; otherwise set it: Settings, Date & time.

## What works?
| Part | State on the GT-I8200Q |
|---|---|
| Screen, touch, keys, Wi-Fi, sound from the speaker and headphones, cameras, video | works |
| Bluetooth | turns on and finds devices |
| Calls, SMS, mobile data | work since r179 (r174 had no sound in calls and no mobile data in most countries) |
| MMS, Bluetooth headset in a call | not tested |
| SD card | the running system reads it |
| GPS | not tested outside |
| Vibration | does not work on our test phone; the motor may be broken there |
| Google apps | not included; microG replaces a part of Google's services |

## Will my app run?
Of 375 test apps, 325 open in our test. "Opens" does not mean that every function works. Apps that need Android 10 or older mostly open; apps that
need Android 11 or newer cannot be installed. Among those that open: the official Mastodon app, Tusky, F-Droid and Aurora Store. The phone has 1 GB of memory, so big apps are slow.
Banking apps and games with copy protection usually refuse to run.

## Is it safe?
It has fixes that Samsung never made for this phone, but it is a **test build**: its system apps are signed with keys that everybody knows, and
a computer that you allow for USB debugging gets full access. Do not use it for banking or work, and only allow computers you trust.

## Why can I not download a finished image?
It would hold Samsung's files. We may not share those. The installer takes them from your own phone.

## I found a bug
Open an [issue](https://github.com/FurkanDemirhan/unimalade/issues/new/choose) with the form "Bug". **Never post your IMEI, serial number or `efs.img`.**
