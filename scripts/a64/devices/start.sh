#!/bin/sh
# FOR THE OWNER, on the Mac, with the board in hand. Read docs/spikes/DEVICES-MAINLINE.md first.
#   start.sh pi5 [soft|safe]        hold the Pi's power button, plug USB-C, run this. Nothing is written to the Pi.
#   start.sh j7 backup              TWRP running: copy every small partition to the Mac, compare checksums (reads only)
#   start.sh j7 flash [318]         TWRP running: WRITES BOOT only (needs the backup), reboots, sends the system
#   start.sh j7 system              only send the system over USB, when stage 1 is already running
#   start.sh j7 install             TWRP running: WRITES SYSTEM: keeps the system there, the phone then starts without the Mac
#   start.sh j7 restore             TWRP running: writes the saved BOOT back
#   start.sh ginkgo SERIAL [full|v2]   fastboot mode: `fastboot boot`, nothing is written
# Every adb/fastboot call names one device (-s): other phones on the Mac are not touched.
set -e
R=$(cd "$(dirname "$0")/../../.." && pwd); D=$R/artifacts/devices
system() {   # stage 1 is up: push the whole system into the board's RAM
  S=unimalade-$1
  echo "waiting for adb device $S (stage 1) ..."; adb -s $S wait-for-device
  adb -s $S shell 'echo >/tmp/host'   # or stage 1 goes back to recovery after 90 s
  adb -s $S push $D/$1/rootfs.cpio.gz /tmp/rootfs.gz
  adb -s $S shell 'echo >/tmp/go'
  echo "sent. Android starts now (a few minutes); watch with: adb -s $S wait-for-device shell logcat"
}
case $1 in
pi5)
  dir=$D/pi5/rpiboot; [ -z "$2" ] || dir=$dir-$2; [ -f $dir/boot.img ] || { echo "no $dir: run pi5-boot.sh"; exit 1; }
  RB=$(command -v rpiboot || echo $D/src/usbboot/rpiboot)
  if [ ! -x "$RB" ]; then cat <<C
rpiboot is not built yet. Once, on this Mac:
  brew install libusb pkg-config
  make -C $D/src/usbboot INSTALL_PREFIX=/usr/local
C
    exit 1; fi
  echo "Card slot EMPTY. Hold the power button, plug the USB-C cable into the Mac, then let go."
  "$RB" -d $dir
  echo "files sent. Waiting for adb (serial unimalade-pi5) ..."
  adb -s unimalade-pi5 wait-for-device shell uname -a ;;
j7)
  case $2 in
  backup) sh $R/scripts/device/j7-backup.sh ;;
  flash)   # BOOT only, from TWRP; RECOVERY stays TWRP.  flash [318]: the 3.18 kernel image
    REBOOT=1 sh $R/scripts/device/j7-write-boot.sh $D/j7/unimalade-j7${3:+-$3}.img
    system j7 ;;
  system) system j7 ;;
  install) sh $R/scripts/device/j7-install-system.sh ;;
  restore) sh $R/scripts/device/j7-write-boot.sh restore ;;
  *) sed -n 2,10p "$0"; exit 2 ;;
  esac ;;
ginkgo)
  [ -n "$2" ] || { echo "start.sh ginkgo SERIAL [full|v2]   (fastboot devices)"; exit 2; }
  img=$D/ginkgo/unimalade-ginkgo${3:+-$3}.img
  fastboot -s $2 boot $img
  [ "$3" = full ] || system ginkgo ;;
*) sed -n 2,10p "$0"; exit 2 ;;
esac
