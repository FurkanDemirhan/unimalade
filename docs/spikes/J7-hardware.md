# J7 2016 (SM-J710FQ, `j7xelte`): hardware inventory

Date: 2026-12-31. Read-only study. Nothing built, flashed, written or committed. The phone was read over `adb -s unimalade-j7` (root) with read-only commands only: `/proc`, `/sys`, `/dev` listings, `getprop`, `busybox dmesg`, file lists of `/vendor` and `/system`. Not read: EFS, IMEI, serial numbers, MAC addresses, accounts, Wi-Fi names, user files. Nothing was run or stopped on the phone.

Tags: **[L]** live on the phone today, **[D]** 3.18 boot log, **[S]** source file, **[B]** listed in a file name only (blob contents not read: no blob was downloaded), **unknown** = not in any source read.

## Checked by the coordinator (2026-12-31)
- Vibration works on 3.18: the motor needs 70 ms to be felt (owner's test); lines below that call it untested are older.
- "No driver in 7.4" for charger, flash, RGB LED and MUIC means *not switched on in our kernel*: `drivers/power/supply/s2m-charger.c`,
  `drivers/leds/flash/leds-s2m-flash.c`, `leds-s2m-rgb.c` and a MUIC binding exist in the 7.4 source.
- Live on 3.18: `SLSI_S5K3L2_FIMC_IS` (back), `SLSI_S5K5E3_FIMC_IS` (front), the back camera's own firmware string can be read, so the module
  answers; `/dev/video101..152` exist. Sensors K2HH, STK3013, SX9310 answer (`/sys/class/sensors`).

## Summary

- The unit is SM-J710FQ on board `Samsung J7XE LTE EUR rev04` (DT `eur_open_04`) [L][S]. Kernel on the phone: 3.18.140 (r181) [L].
- **Missing in our ROM today:** camera (back and front, flash), modem / RIL / SIM / calls / SMS, GPS, all sensors (accelerometer, proximity, grip), video decode/encode, JPEG. FM radio: no chip found, probably absent.
- **Not on this model (per sources):** NFC (driver refuses the model), fingerprint, gyroscope, compass, ambient light (3.18 driver is proximity-only).
- **Works in our ROM:** display (Mali), touch, the four hardware keys, the touch keys, Wi-Fi join, Bluetooth on/off and scan, speaker sound, charging, battery reading, thermal, watchdog.
- **Order of work (section 3):** check what is already present (headset, microphone, SD card, hall), then the sensor HAL, then the camera (the largest item the owner asked for), then the modem/RIL, then GPS.

## Sources

| Tag | Source (read on 2026-12-31) |
|---|---|
| [L] | live phone, read-only. Commands: `getprop`, `/proc/{version,meminfo,cpuinfo,bus/input/devices,asound/cards,devices,device-tree/model}`, `/sys/bus/{i2c,platform,mmc,spi}`, `/sys/class/{power_supply,thermal,leds,misc,video4linux,graphics,rfkill,sec,timed_output,mmc_host}`, `/sys/block`, `/dev` listing, `busybox dmesg` (saved to `/private/tmp/claude-501/s/565739991146/scratchpad/j7-318-dmesg-live.txt`, not in the repo) |
| [D] | that dmesg, line numbers as in the saved file |
| [CFG318] | `gzip -dc artifacts/devices/j7/config-318.gz` (copy: `/private/tmp/claude-501/s/565739991146/scratchpad/config-318.txt`) |
| [DTS-EUR4] | `/private/tmp/claude-501/s/565739991146/scratchpad/s318/arch/arm64/boot/dts/exynos7870-j7xelte_eur_open_04.dts` (board of this unit) |
| [DTS-COM] | same folder, `exynos7870-j7xelte_common.dtsi` |
| [GH-DEV] | `Exynos7870-Revived-Beta/android_device_samsung_j7xelte`, branch `lineage-19.1`, root tree `3f6b32c2` |
| [GH-VEN] | `Exynos7870-Revived-Beta/android_vendor_samsung_j7xelte`, `lineage-19.1`, root tree `db91c5c2` |
| [GH-CDEV] | `Exynos7870-Revived-Beta/android_device_samsung_universal7870-common`, `lineage-19.1`, root tree `3ce6db72` |
| [GH-CVEN] | `Exynos7870-Revived-Beta/android_vendor_samsung_universal7870-common`, `lineage-19.1`, root tree `02108c10` |
| [GH-KERN] | `Exynos7870-Revived-Beta/android_kernel_samsung_exynos7870`, `lineage-24.0`, root tree `1445628c` (file listing of 55,579 blobs; only the files named below were read) |
| [GH-ORG] | org listing: Exynos7870-Revived-Beta has 53 repositories, Exynos7870-Revived has 9 (no j7xelte repository in it) |
| [M74-DTS] | `artifacts/scratch/llm/panel/k74/exynos7870-j7xelte.dts` (the 7.4 board tree used for the phone) |
| [M74-CFG] | `artifacts/devices/j7/kernel/config` (Linux 7.4.0 build used for the phone, 7008 lines) |
| [TRK] | `docs/spikes/DEVICES-MAINLINE.md`, section and line |
| [RES] | `docs/DEVICE-RESEARCH-J7XELTE.md` |
| [GFX] | `docs/spikes/J7G-graphics-audit.md` |
| [J7V] | `docs/spikes/J7V-maintained-drivers.md` |
| [C1] | `docs/spikes/C1-camera2-legacy.md` |

GH-CVEN line numbers refer to the listing of that repository's file paths; GH-DEV proprietary-files.txt is the device tree's own list. GitHub commit SHAs could not be read (the commit endpoints returned 404 in this session), so the root tree SHAs above identify the revisions. The branch names were read from the repository's default branch and the file contents of those branches.

## 0. Identity (live) [L][D]

- `ro.product.model` SM-J710FQ, `ro.product.device` j7xelte, Android 4.2.2 system "Unimalade" (our ROM).
- `/proc/version`: Linux 3.18.140 ZephyrKernel. Boot CPU `410fd034` (Cortex-A53) [D:2]; SoC `EXYNOS7870` CPU_REV 0x5 [D:182].
- Board: `/proc/device-tree/model` = `Samsung J7XE LTE EUR rev04 board based on Exynos7870` [L]. This matches `model_info-hw_rev = <4>` [DTS-EUR4:23].
- RAM: MemTotal 1862408 kB (1.78 GiB) [L]; zram swap 786428 kB [L] (set by our `devsetup.sh`, [TRK] 1.0).
- eMMC: `mmcblk0`, 30777344 sectors = 14.67 GiB [L] (part number not read: unknown).
- Framebuffer `fb0`: 720 x 2560 virtual, 32 bpp [L].
- CPU: 8 cores in the device; cores 4-7 offline at read time [L]; `scaling_cur_freq` 343 MHz (idle).

## 1. Inventory table

The "3.18 driver" column gives the driver name from the log or the config symbol. Where the driver's source file is not in any fetched tree, the name is given without a file, and the file is marked unknown.

| part | exact chip | bus / address | 3.18 driver (file) and in our kernel config | user space needs (HAL, blobs; open source in Revived?) | mainline 7.4 driver | state in our ROM today | effort and why |
|---|---|---|---|---|---|---|---|
| CPU | Exynos 7870, 8x Cortex-A53 | - | [D:2,182]; cpufreq in the 3.18 config [CFG318] | none | yes (exynos7870 base DT; own cpufreq patch `j7-74-cpufreq.patch` [TRK] 1.0.10-1.0.11) | works [TRK] 1.0.2, 1.0.12 | none |
| GPU | Mali-T830 (`GPU identified as 0x0830 r0p1`) [D:592] | MMIO 11400000 | `CONFIG_MALI_T83X=y`, `CONFIG_MALI_R29P0=y` [CFG318:2745] | userspace `libGLES_mali.so` r28p0 [GH-CVEN lib64/egl]: blob; kernel source open [GH-KERN] | yes, Panfrost (`CONFIG_DRM_PANFROST=y` [M74-CFG:3840]); Mali kernel driver not in 7.4 | works: draws, SurfaceFlinger [TRK] 1.0.2, 1.0.7 | none for the ROM; 7.4 needs nothing more to draw |
| RAM and eMMC | 1.78 GiB visible; eMMC 14.67 GiB (name unknown) | dwmmc0 MMIO 13540000 | `CONFIG_MMC_DW_EXYNOS=y` [CFG318]; `dwmmc_exynos 13540000` [D] | none | yes (`&mmc0`, `MMC_DW_EXYNOS=y`, `MMC_BLOCK=y` [M74-CFG]) | works | none |
| Display | Samsung DECON-7 (IP) + DSIM, panel EA8061S (video mode, 720x1280) | DECON MMIO 14830000, DSIM 14800000 | `CONFIG_EXYNOS_DECON_7870=y` [CFG318:2815]; `dsim: lcdtype: 410042` [D:5]; `psr_mode = <0>` (video mode) [DTS-COM:1391]; `ea8061s_hd` [DTS-COM:1433]; driver file in [GH-KERN] (not read) | none for ROM (our `gralloc_exynos.c` copies to fb0) [TRK] 1.0.2; the panel init is Samsung blob-free but needs the 3.18 panel sequence (unknown whether open) | controller yes (`DRM_EXYNOS7_DECON=y`, `DRM_EXYNOS_DSI=y` [M74-CFG:3668,3675]); **panel: no** (simpledrm on the boot-loader framebuffer [TRK] 1.0.8) | works for drawing [TRK] 1.0.2; owner saw the panel ([TRK] 1.0). Brightness and screen-off not controlled [TRK] 1.0.1 | medium: the EA8061S driver for 7.4 (NemoChonk writes it from the Samsung s6e8aa5x01 driver [TRK] 1.0.13); backlight |
| Touch screen | Melfas MMS438 (firmware `tsp_melfas/mms438_j7x_hd.fw`) | I2C 7-0048 (`i2c@13840000`) | `TOUCHSCREEN_MELFAS_MMS438=y` [CFG318:1772]; driver `mms_ts` [D:861]; fw name [DTS-EUR4:415]; driver file in [GH-KERN] (not read) | none (kernel input) | yes: `melfas,mip4_ts`, `TOUCHSCREEN_MELFAS_MIP4=y` [M74-DTS:342; M74-CFG:2323]; the 7.4 driver found the panel [TRK] 1.0.9 (MIP4 vs MMS438 chip identity unknown) | works: owner confirmed [TRK] 1.0; events seen [TRK] 1.0.9 | small |
| Touch keys (back, recents) | Coreriver TC350K (`coreriver/tc350k_j7x.fw`) | I2C 11-0020 (`i2c@13850000`) | `KEYBOARD_TC300K=y` [CFG318]; log `sec_touchkey_driver` [D:829]; `tsk_ic_num = <0x1>` (TC350K) [DTS-COM:471-473] | keylayout `j7-touchkey.kl` (ours) [TRK] 1.0.5 | **no** node, no driver ([M74-DTS] has no touchkey) | works: BACK 158, recents 254 by `sendevent` [TRK] 1.0.5 | small (ROM done); 7.4 medium: write the TC350K driver |
| Hardware keys | power GPA0-0 (116), vol down GPA2-1 (114), vol up GPA2-0 (115), home GPA1-7 (172) | GPIO via gpio-keys | `gpio-keys` [DTS-COM:134-170]; `KEYBOARD_GPIO=y` [CFG318]; live input `gpio_keys` [L] | none | yes: `gpio-keys` [M74-DTS:45-76]; `KEYBOARD_GPIO=y` [M74-CFG:2229]; power key used in charger mode [TRK] 1.0.6 | works [TRK] 1.0.5 (ROM); 7.4 not tested beyond power | none |
| Flip-cover hall | Hall IC on GPA1-3 | GPIO | `hall` node [DTS-COM:421-427]; `CONFIG_HALL=y` [CFG318:1636]; live input `hall` [L] | none | no node in [M74-DTS] | unknown (input exists, nothing reads it) | small: read the input and test with the cover |
| SD card slot | DW MMC2 (`dwmmc2`), card-detect IRQ | MMIO 13560000 | `dwmmc2`, `success to request irq for card detect` [D:1132]; `&dwmmc2` [DTS-COM:293-350] | none (vold, our fstab) | yes: `&mmc2` [M74-DTS:404]; card-detect GPIO instead of polling [TRK] 1.0.12 | unknown: no card inserted at read time (no `mmcblk1`; `mmc2` has no device) | small: test with a card |
| SIM slot(s) | not in any DT node or log; owner: single-SIM board [RES] | - | none | telephony (not in ROM) | none | not in ROM (no RIL) | unknown: needs a look at the tray; no SIM-detect node found |
| Modem and RIL | Samsung Shannon modem, named `ss315ap` in the log, driver `SS310AP` | shared memory `shmem@F0000000`, IRQs `cp_fail` 50, `cp_wdt` 511 | `SEC_MODEM_SS310AP=y` [CFG318:1198], `SEC_SIPC_MODEM_IF=y` [CFG318]; `mif: create_modemctl_device: ss315ap` [D:670], `umts_ipc0`, `umts_rfs0`, `rmnet0-7` created [D:728-745] | `libsec-ril.so` (32-bit and 64-bit), `libril-samsung.so`, HIDL `vendor.samsung.hardware.radio@2.0`: blobs [GH-CVEN lib list]; no open source for the RIL in Revived; Android 7 RIL (Valera) is the source named in [RES] (revised source plan, 2026-12-25) | **no** (no SIPC/MIF option in [M74-CFG]) | not in ROM: no RIL, dialer and Phone removed [TRK] 1.0.5 | large: RIL port from Android 7 (HIDL is not usable on 4.2.2), modem boot in stage 1, SIM and data |
| Wi-Fi | Broadcom BCM43438-family, chip ID `0xa9a6` [D:2067], on SDIO `mmc1` | mmc1 (SDIO), `mmc1:0001` [L] | `CONFIG_BCM4343=y`, `CONFIG_BROADCOM_WIFI=y` [CFG318:1563]; driver `bcmdhd` [D:783-2089] | `wpa_supplicant` (ours); firmware `bcmdhd_sta.bin` (+`_3s`), `nvram.txt` (+`_3s`) [GH-CVEN/GH-VEN `vendor/etc/wifi`] blobs; `/vendor/etc/wifi` on the phone [L] | yes: `BRCMFMAC=y` [M74-CFG:2117]; firmware `brcmfmac43430` [TRK] 1.0.9 | works: scan, join, DHCP, data counted [TRK] 1.0.3, 1.0.7, 1.0.10 | small (3.18 done); 7.4 works too |
| Bluetooth | Broadcom BCM43438 family (`bcm43438A1`, `bcm4343A0` firmware) | UART `ttySAC0` + GPIO (`bcm43xx` node [DTS-EUR4:426-433]) | `CONFIG_BT=y` [CFG318:977], `CONFIG_BT_BCM43XX=y`; `bcm43xx_bluetooth_probe End` [D:1021] | `bluetooth.default.so`, `libbt-vendor` (ours, from AOSP `hardware/broadcom/libbt`) [TRK] 1.0.3; Samsung `libbt-vendor.so` and `android.hardware.bluetooth@1.0` blobs [GH-VEN] (not used) | **no** (`CONFIG_BT` absent in [M74-CFG]) | partly: on/off, scan starts and stops; nothing paired [TRK] 1.0.3, 1.0.7 | medium: pairing, audio over Bluetooth untested |
| FM radio | RTC6213N driver in the 3.18 config [CFG318: `RADIO_RTC6213N=y`]; **no FM device on the bus** [L]; DT has `fm_dummy` only [DTS-COM:119-120] | I2C (none found) | `radio_i2c_rtc6213n` module loaded [D:255,1009] | JbrFm (not in ROM) [TRK] 1.0.5 | no | not in ROM | small to leave out; the unit probably has no FM chip (unknown until a chip is found) |
| NFC | sec-nfc node [DTS-EUR4:74-86] (I2C 6-0027, **no driver bound** [L]) | I2C 0x27 | `SEC_NFC=y` [CFG318:1035]; probe says `nfc not support model : 0` [D:775] | Samsung S3NRN81 blobs and NFC HAL [GH-VEN; GH-DEV device.mk:27-30,60-65] | no (`NFC` not set [M74-CFG:1620]) | not in ROM | not worth it: the driver refuses this model (see section 4) |
| GPS (GNSS) | Kepler GNSS inside the modem | shared memory `0xb7c00000` [D:763-771] | `GNSS_SHMEM_IF=y` [CFG318]; `gnss_probe: Success downloading hibernation image` [D:771] | `libwrappergps.so`, HIDL `vendor.samsung.hardware.gnss@2.0`: blobs [GH-CVEN]; no open source | no (`GNSS=m` generic only [M74-CFG:1807]) | not in ROM | large: needs the modem and RIL first |
| Back camera sensor | Samsung S5K3L2 (name from driver and module, I2C bind [L]); **13 MP** per README [GH-DEV README.md:16] | I2C 1-002d (`hsi2c@138A0000`, DTS-COM:1306-1315), sensor I2C addr `0x5A` [DTS-COM:1250] | `CAMERA_CIS_3L2_OBJ=y` [CFG318]; `FIMC_IS_V3_11_0=y` [CFG318]; deferred probe then `setfile_B` [D:996, 1835] | `camera.vendor.exynos7870.so`, `libexynoscamera.so`, `libexynoscamera3.so`, `libhwjpeg.so`: 32-bit, in `vendor/lib` only [GH-DEV proprietary-files.txt:33-34; GH-CVEN paths line 402]; `fimc_is_lib.bin`, `setfile_3l2.bin` [GH-DEV proprietary-files.txt:29,31]. No camera file on the phone [L] | **no** (`VIDEO` core only [M74-CFG:3533]; no Exynos camera option) | not in ROM: no camera HAL, no firmware in `/vendor` [L] | large: section 2 |
| Back actuator | ZC533 VCM (driver name) | I2C 2-000c (`hsi2c@138B0000`) | `CAMERA_ACT_ZC533_OBJ=y`; probe deferred then bound [L] | inside the FIMC-IS path (blob) | no | not in ROM | large: same path as the sensor |
| Rear flash | LED on S2MU005 (`leds-sec1`, flash 1200 mA, torch 75 mA) [DTS-EUR4:36-60]; GPIO fallback `gpd3-2` (flash), `gpd3-3` (torch) [DTS-COM:1302-1303] | I2C 4-003d (S2MU005) | `LEDS_S2MU005_FLASH=y` [CFG318]; `s2mu005-flash` loaded [D:1828-1833] | camera HAL (blob) | no (`LEDS_S2M_FLASH` not set [M74-CFG]) | not in ROM | medium on its own: a torch through the LED class (small); a camera flash needs section 2 |
| Front camera sensor | Samsung S5K5E3 (name from driver and I2C bind [L]); **5 MP** per README [GH-DEV README.md:17] | I2C 3-0010 (`hsi2c@138C0000`), `0x20` 8-bit [DTS-COM:1283] | `CAMERA_CIS_5E3_OBJ=y`; `setfile_A` [D:1848]; EEPROM `front_eeprom` 2-0051 [D] | camera HAL, `setfile_5e3.bin` [GH-DEV proprietary-files.txt:32] | no | not in ROM | large: as back camera |
| Front flash | unknown: DT gives `front_torch_current = <50>` in the S2MU005 LED node [DTS-EUR4] but no front flash GPIO [DTS-COM:1290-1305] | - | - | - | no | not in ROM | unknown |
| ISP (FIMC-IS) firmware and driver | FIMC-IS 3.11 (firmware based, `fimc_is_lib.bin`) | MMIO 14400000; sysmmu; `fimc_is_spi0/1` [L] | `VIDEO_EXYNOS_FIMC_IS2=y` [CFG318]; video nodes `/dev/video110-112, 130-132, 151-152` [L]; `exynos-fimc-is-30s(110) is created` and the following lines (log) | `fimc_is_lib.bin` (blob) [GH-DEV proprietary-files.txt:29]; kernel loader `fimc-is-binary.c` uses `request_firmware` [GH-KERN, line 148]; `setfile_3l2.bin`, `setfile_5e3.bin` [GH-DEV proprietary-files.txt:31-32] | no | not in ROM | large: no firmware path without the blobs (section 2) |
| Video decoder and encoder (MFC) | Samsung MFC v10 | MMIO 12c30000 | `EXYNOS_MFC_V10=y`, `VIDEO_EXYNOS_MFC=y` [CFG318]; `decoder registered as /dev/video6`, encoder video7, secure video8/9 [D:901-903] | `mfc_fw.bin` [GH-DEV proprietary-files.txt:30] (blob); codec path: OMX or V4L2 M2M (unknown in ROM) | no | not in ROM (not tested) | large: no codec stack in the ROM |
| JPEG | Samsung JPEG (`smfc`), H/W 23.02.2015 | MMIO 12c20000 | `VIDEO_EXYNOS_SMFC=y` [CFG318]; `Probed H/W Version: 23.02.2015` [D:913] | `libhwjpeg.so` blob [GH-CVEN]; **open-source wrapper** `libhwjpeg` [GH-CDEV hidl/libhwjpeg] | no | not in ROM | medium: needs a device node and the open wrapper |
| Scaler (GScaler, M2M) | Exynos5 scaler (`GSCALER`) x2 | MMIO 12c00000, 12c10000 | `VIDEO_EXYNOS_SCALER=y` [CFG318]; `Driver probed successfully` [D:895]; `m2m1shot_scaler0/1` [L] | none on its own (used by camera and codec) | no | not used in ROM | medium: only with camera or codec |
| Audio codec | Samsung COD3026X (`cod3026x`), sound card `Universal7870-I2S` | I2C 0-a004 (10-bit `0x004`, `hsi2c@10510000`) [DTS-EUR4:364-368] | `SND_SOC_COD3026X=y`, `SND_SOC_SAMSUNG_UNIVERSAL7870_COD3026X=y` [CFG318]; `cod3026x_codec_probe` [D:1426] | our `audio.primary` HAL, source `audio/audio_hw.c` in [GH-CDEV] (open, AOSP-style, ported) [TRK] 1.0.3; Samsung `audio.primary.exynos7870.so` blob [GH-CVEN] not needed | no (`SOUND` not set [M74-CFG:3966]) | works: speaker sound heard by owner [TRK] 1.0.7; earpiece, headphone, microphone not tested | medium: verify the routes (earpiece, headphone, headset mic) |
| Speaker amplifier | none on the bus; codec's own speaker route [TRK] 1.0.2 | - | - | `Tfa9896.cnt` listed in the device proprietary file [GH-DEV proprietary-files.txt:16] while `TFA_AMP := false` [GH-DEV BoardConfig.mk:22-23] | no | works (speaker) | small: confirm no amplifier |
| Microphones | main mic and second (back) mic, both on the codec (mixer names `dev-main-mic`, `dev-2nd-mic`, `dev-dual-mic`) [GH-DEV configs/audio/mixer_paths_rev03.xml] | analog, codec | codec (above) | our HAL | no | unknown: never recorded | small: record a test |
| Headset detection | codec GPADC jack and buttons (`Using GPADC for jack/button detection` [D:1433]); input `Codec3026 Headset Events` [L]; buttons 226, 582, 115, 114 [DTS-EUR4:364-378] | codec IRQ GPA0-4 [DTS-EUR4:364-378] | codec | our HAL | no | unknown: no headset tested | small |
| Accelerometer | Kionix/ST class **K2HH** (name from driver; vendor not stated in any source); chip ID `0x41` [D:1350] | I2C 9-001d (`hsi2c@138D0000`), IRQ GPA2-3 [DTS-EUR4:546-560] | `SENSORS_K2HH=y` [CFG318]; input `accelerometer_sensor` [L] | sensor HAL: `sensors.universal7870.so` blob (32-bit; HAL module API 1.3 or later [GH-CDEV hidl/sensors/Sensors.cpp:66,100]); the HIDL service is open source [GH-CDEV hidl/sensors] | no (no K2HH or ST accel option [M74-CFG]) | not in ROM (no sensor HAL) | medium: 1.3 blob on the 4.2.2 SensorService (the 1.0 API is a subset, untested) |
| Proximity | Sensortek **STK3013** (PID `0x31`, RID `0xc3`) [D:1377] | I2C 10-0048 (`hsi2c@138E0000`), IRQ GPA0-5 [DTS-EUR4:584-600] | `SENSORS_STK3013=y` [CFG318:4190]; driver `3.10.0_ps_only` [D:1359]; input `proximity_sensor` [L] | sensor HAL (blob, as above) | no | not in ROM | medium: with the sensor HAL |
| Light (ambient) | STK3013 has an ALS, but **the 3.18 driver is proximity-only** [D:1359]; no light input device [L] | I2C 10-0048 | `ps_only` driver | none | no | not present on 3.18 | large if wanted: the ALS path is not in the driver |
| Grip sensor | Semtech SX9310 (`WHO AM I[0x1]`) [D:1388] | I2C 5-0028 (`i2c@13880000`), IRQ GPA1-5 [DTS-EUR4:532-545] | `SENSORS_SX9310=y` [CFG318:4196]; input `grip_sensor` [L] | sensor HAL (blob) | no | not in ROM | medium: low value for apps |
| Gyroscope | **none on this model** (no DT node, no I2C device, no driver option) | - | - | - | - | not on this model (per the sources above) | - |
| Compass | **none on this model** (same) | - | - | - | - | not on this model (per the sources above) | - |
| Vibrator | motor on the PMIC LDO `VDD_MOTOR_3.3` [DTS-COM:429-436]; `sec_vib` [D:1411]; timed_output `vibrator` [L] | PMIC | `SEC_VIB=y` [CFG318] | framework uses timed_output | DT node `regulator-haptic` [M74-DTS:115-121] but **driver not built** (`INPUT_REGULATOR_HAPTIC` not set [M74-CFG:2374]) | not felt by owner [TRK] 1.0.5 | small on 3.18 (check the LDO); small on 7.4 (enable the driver) |
| Charger | S2MU005 charger (`s2mu005-charger`) [D:1335] | I2C 4-003d | `CHARGER_S2MU005=y` [CFG318]; power supply `s2mu005-charger`, `ac`, `usb` [L] | none | **no** charger driver (`BATTERY_S2MU005` is the fuel gauge only [TRK] 1.0.9) | works: charging 37 to 95 % in about 75 min [TRK] 1.0 | none |
| Fuel gauge | S2MU005 fuel gauge (revision 2) [D:1840]; battery `sec-battery` | I2C 8-003b | `FUELGAUGE_S2MU005=y` [CFG318:1294]; `s2mu005-fuelgauge` [D:1839-1846] | Android battery service | yes: `BATTERY_S2MU005=y` [M74-CFG:2900], percent and "Charging" shown [TRK] 1.0.9 | works (battery 93 % shown [TRK] 1.0.13) | none |
| MUIC and USB | S2MU005 MUIC (`muic-s2mu005`), USB detected as `USB DETECTED` [D:1156-1157] | I2C 4-003d | `MUIC_S2MU005=y` [CFG318:1243]; `dwc3` dual role [CFG318] | none | **no** MUIC driver (manual register write `usbsw` in stage 1 [TRK] 1.0.9) | USB device (adb) and charging work; OTG not tested | medium: 7.4 MUIC driver (the 3.18 driver is the model) |
| Thermal sensors | Exynos TMU (3 zones), AP thermistor ADC | TMU MMIO 10130000 (`tmuctrl_CPUCL0/CL1/G3D`); thermistor `io-channels = <&exynos_adc 0>` [DTS-COM:1450-1452] | `EXYNOS_THERMAL=y` [CFG318]; `SENSORS_SEC_THERMISTOR=y`; zones `therm_zone0-2` at 34 C [L] | none needed | yes: `EXYNOS_THERMAL=y` [M74-CFG:3164] plus our TMU patch `j7-74-thermal.patch` [TRK] 1.0.10 | works (both kernels) | none |
| RTC | Samsung PMIC RTC (`s2m-rtc`) inside S2MPU05; `rtc0` [D:889] | PMIC | `RTC_DRV_SEC=y` [CFG318:3567] | none | `RTC_DRV_S5M=y` [M74-CFG:4676] (generic Samsung PMIC RTC); binding to the S2MPU05 not checked | works on 3.18 (`rtc0`) | small on 7.4 (check the binding) |
| Watchdog | Exynos `s3c2410-wdt` at 10170000 [D:1016] | MMIO | `WATCHDOG=y` [CFG318]; 7.4 node from our patch [TRK] 1.0.9 | our `jbrtool dog` [TRK] 1.0 | yes, resets the board [TRK] 1.0.9 (109-3) | works [TRK] 1.0 | none |
| TrustZone | Trustonic t-base, `mobicore` [D:2195-2198] (T-base EXYNOS64 V011); `/dev/mobicore` [L] | SMC | `TRUSTONIC_TEE=y`, `TRUSTONIC_TEE_LPAE=y` [CFG318] | `libMcClient.so`, `libMcRegistry.so` blobs [GH-CVEN]; `mobicore.rc` [GH-DEV rootdir/etc/mobicore.rc]; TA blobs are Samsung's | no | kernel side up; client use in ROM unknown | medium: needs the client library and a TA; unknown what our keystore uses |
| Crypto and RNG | Exynos SWD RNG `exyswd_rng` [CFG318]; `hw_random` present [L] | - | `HW_RANDOM_EXYNOS_SWD=y` [CFG318] | none | `HW_RANDOM_EXYNOS=y` [M74-CFG:2520] | unknown in ROM | small |
| Fingerprint | **none on this model**: no DT node; `SENSORS_FINGERPRINT` not set [CFG318]; SPI devices are only `fimc_is_spi0/1` [L] | - | - | - | - | not on this model (per the sources above) | - |

## 2. Camera in detail

**Where the camera stands.** On the 3.18 kernel the camera hardware probes and binds: rear S5K3L2, front S5K5E3, the ZC533 actuator, both EEPROMs and the S2MU005 flash (sysfs bindings [L]; deferred probes then success [D:996-1848]). The firmware setfiles are applied in the probe (`cis_3l2_probe setfile_B` [D:1835], `cis_5e3_probe setfile_A` [D:1848]). The ROM has none of the user space: `/vendor` holds only Wi-Fi and Bluetooth files [L], and the system has no camera HAL. The Gallery "camera" entry has nothing to open [TRK] 1.0.5.

**Blob formats** (from file names and the Revived source; blob contents not read):
- All camera libraries are 32-bit: `camera.vendor.exynos7870.so` in `vendor/lib/hw`, `libexynoscamera.so`, `libexynoscamera3.so`, `libhwjpeg.so` in `vendor/lib` [GH-DEV proprietary-files.txt:33-34; GH-CVEN paths line 402]. No 64-bit camera library is listed. The Revived wrapper is built `compile_multilib: "32"` [GH-CDEV hardware/camera/Android.bp:1-48].
- **HAL version:** the module the blob exposes has two entries. `camera_device_open` calls `camera3_device_open` (HAL3) [GH-CDEV hardware/camera/CameraWrapper.cpp:98], and `camera_open_legacy` calls `camera2_device_open` (HAL2) [CameraWrapper.cpp:262-268]. The Revived wrapper itself presents module API 2.4 [CameraWrapper.cpp:71]. [J7V] says the legacy entry is HAL1; the code above says HAL2. See section 4.
- **Libraries pulled in:** the wrapper links `libhardware`, `liblog`, `libutils`, `libcamera_metadata`, `libcutils`, `android.hidl.token@1.0-utils` and `android.hardware.graphics.bufferqueue@1.0/2.0` [GH-CDEV Android.bp]. The blob's own `DT_NEEDED` list was not read (unknown).
- **Shim:** the Revived tree uses a shim: its wrapper `camera.exynos7870` [GH-CDEV hardware/camera], plus `TARGET_LD_SHIM_LIBS` maps `libexynoscamera.so`, `libexynoscamera3.so` and `camera.vendor.exynos7870.so` to `libexynoscamera_shim.so` [GH-CDEV BoardConfigCommon.mk:195-197]. The source of `libexynoscamera_shim` is not among the fetched files (unknown).

**Is raw V4L2 capture without the Samsung ISP blobs realistic?** Not shown. The sensors are initialised through the FIMC-IS firmware path with `fimc_is_lib.bin` and the setfiles [GH-DEV proprietary-files.txt:29,31,32; D:1835,1848]. A raw path would have to reproduce that initialisation in software, and nobody has tested it. Unknown; I would not plan on it.

**Shortest way to a picture, on 3.18, Android 4.2.2, 64-bit system:**
1. A 32-bit camera provider process (the blobs are 32-bit, so they need a 32-bit process; the 64-bit ROM talks to it over binder). Needs the ROM's 4.2.2 camera service to speak HAL1 (`camera_module_t` 1.0 with `open_legacy`): the blob's HAL2/HAL3 entry must be wrapped (as in [GH-CDEV CameraWrapper.cpp]). That wrapper is the reference, and it is 2.4-facing, so the 4.2.2 side needs its own HAL1 wrapper.
2. The stock Camera app uses HAL1, so no camera2 layer is needed for a picture. [C1] is only for camera2-API apps and is a separate step.
3. Preview and JPEG: the JPEG path uses `libhwjpeg` (open-source wrapper exists [GH-CDEV hidl/libhwjpeg]) and the scaler [D:895-913].

Effort: large. Expected stages: (a) torch through the LED class (small); (b) the blob loads in a 32-bit process on the phone (medium: `dlopen` and the missing bionic symbols, as for Mali [RES]); (c) the HAL1 wrapper and the 4.2.2 camera service (large); (d) picture and preview quality (large, unknown).

## 3. Order of work (by benefit to the owner, then effort)

1. **Check what is already there** (small, no new code): headset and microphone recording, SD card (insert one), hall input with the flip cover. This settles four "unknown" rows.
2. **Torch through the LED class** on the S2MU005 flash (small): a visible result before the camera exists.
3. **Sensor HAL** for the accelerometer and proximity (medium): auto-rotate and proximity screen-off. Light is not available on 3.18 (section 4), so do not plan it.
4. **Camera** (large), in the stages of section 2. This is the owner's first complaint.
5. **Modem, RIL, SIM** (large): calls, SMS, data. Needs the Android 7 RIL (not the Revived HIDL one).
6. **GPS** (large): after the modem, because GNSS runs inside it.
7. **Video decode, JPEG, scaler** (medium to large): only with a camera or a codec stack.
8. **Leave out**: NFC (the driver refuses the model), fingerprint, gyroscope, compass, FM (no chip found), light (driver has no ALS).

## 4. Contradictions between sources

1. **NFC.** [GH-DEV] ships NFC packages and the Samsung S3NRN81 blobs [GH-DEV device.mk:27-30,60-65; GH-DEV proprietary-files.txt:38-47]; [DTS-EUR4:74-86] has the node; 3.18 says `nfc not support model : 0` [D:775]; the I2C device is there with no driver [L]. Our reading: the model check refuses this unit. Confidence: one log line, plus the absence of a driver; not proven.
2. **Speaker amplifier.** [GH-DEV BoardConfig.mk:22-23] has `TFA_AMP := false`, but [GH-DEV proprietary-files.txt:16] lists `Tfa9896.cnt`. No amplifier device on the bus [L].
3. **Light sensor.** The DT configures the ALS registers [DTS-EUR4:591-597] and [RES] lists a light sensor, but the 3.18 driver is `ps_only` [D:1359] and there is no light input device [L].
4. **CPU clock.** [GH-DEV README.md:8] says 1586 MHz. The 3.18 cluster table parses up to 2002 MHz [D: `CL0_LEV[17] : 2002000`, from the `mif` log]. [TRK] 1.0.11 says this phone's 3.18 maximum is 1690 MHz. Unknown which one the boot loader allows; [TRK] measured 1690.
5. **RAM.** [GH-DEV README.md:10] says 2 GB; the kernel shows 1.78 GiB [L]. Not a real conflict (kernel reservation); noted.
6. **GPU kernel driver.** [GFX] plans Mali r15p0; [RES] and [TRK] use the r28p0 user space on r29p0; [CFG318:2745] is `MALI_R29P0=y`. Three different plans in three docs.
7. **Camera HAL version.** [RES] says "HAL3 only (?)"; [J7V] says the legacy entry is HAL1; the code says both HAL2 (`open_legacy`) and HAL3 exist [GH-CDEV CameraWrapper.cpp:98,262-268]. Our reading follows the code.
8. **Mainline S2MU005.** [TRK] 1.0.13 says 7.4 "has a charger, flash, RGB LED and a MUIC binding"; [M74-CFG] builds only the fuel gauge (`BATTERY_S2MU005=y`). The source of 7.4 is not on this Mac (it is in a Docker volume), so this is source against build config.
9. **Touch chip.** The 3.18 driver is `mms_ts` with an MMS438 firmware [D:861]; 7.4 uses `melfas,mip4_ts` [M74-DTS:342] and reports `MELFAS MIP4` [TRK] 1.0.8. Both are Melfas parts; the same silicon is not proven.
10. **Device tree API level.** [GH-DEV device.mk:23] says `PRODUCT_SHIPPING_API_LEVEL := 23` in a lineage-19.1 (Android 12) tree; the OTA assert names J710 models (`init_j7xelte.cpp`). Internal inconsistency in the Revived tree.
11. **Modem name.** The log says `ss315ap` [D:670]; the config says `SEC_MODEM_SS310AP` [CFG318:1198]. Probably the same family; not checked.
12. **FM.** The config has `RADIO_RTC6213N=y` and the audio routes include `fm_radio-*` [GH-DEV mixer_paths_rev03.xml]; the DT has `fm_dummy` only [DTS-COM:119-120] and no FM device exists [L].

## 5. What I could not find

- **Camera resolution:** only the README (13 MP rear, 5 MP front [GH-DEV README.md:16-17]). Module datasheets are not in any source; the sensor names (S5K3L2, S5K5E3) come from the driver names.
- **Front flash:** no GPIO or device in any source (unknown).
- **FIMC-IS firmware file names inside the kernel:** the fetched kernel files (`fimc-is-binary.c`, `fimc-is-core.c`, `fimc-is-interface-library.c`) did not contain the names; the names used are those of the vendor file list [GH-DEV proprietary-files.txt:29-32] (unknown whether the kernel asks for exactly these).
- **Blob contents:** not read on purpose (no blob downloaded). So the HAL versions, the libraries the blobs link and the sensor list inside `sensors.universal7870.so` are unknown.
- **3.18 driver sources** for `mms_ts`, `sec_touchkey`, `k2hh`, `stk3013`, `sx9310`, `cod3026x`, `s2mu005` MFD, `muic-s2mu005`, `sec_vib`, `decon_7870` and `s5p-mfc`: not in the scratch copy (`s318` has a partial tree) and not fetched (only the listing of [GH-KERN] was read). Driver file names are therefore given by log name only.
- **7.4 driver sources:** the 7.4 tree is in a Docker volume (`/work/k74/linux-7.4`, named in `scripts/a64/devices/j7-kernel.sh`), not on this Mac. The 7.4 column rests on [M74-CFG] (build config) and [M74-DTS] (board tree), plus [TRK] where it says what was tested on the phone.
- **Commit SHAs** of the Revived branches: the commit endpoints returned 404; the root tree SHAs are given instead.
- **SIM slots, eMMC part number, PMIC part (S2MPU05 is the DT name), touch chip identity, NFC chip (S3NRN81 is the blob name only), speaker amp** (none found): unknown.
- **Headset, microphone, SD card and vibration tests** on the current ROM: not done (no owner action in this study).
- **Which kernel and firmware the phone's Wi-Fi uses on 7.4 vs 3.18**: covered by [TRK]; not re-checked here.
