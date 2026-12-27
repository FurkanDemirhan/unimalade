#!/bin/sh
# Owner: write ONE partition, BOOT, of the Galaxy J7 2016 from TWRP. RECOVERY (TWRP, the way back), EFS, modem, PARAM, the
# bootloader and the partition table are never written. Refuses without a verified backup (j7-backup.sh).
# usage: scripts/device/j7-write-boot.sh IMAGE      |  j7-write-boot.sh restore   (the BOOT saved in the backup)
set -e
. "$(dirname "$0")/j7-common.sh"
[ $# = 1 ] || die "usage: j7-write-boot.sh IMAGE | restore"
img=$1
find_j7
verified_backup
[ "$img" != restore ] || img=$BACKUP/boot.img
[ -s "$img" ] || die "no file $img"
[ "$(head -c 8 "$img")" = "ANDROID!" ] || die "$img is not an Android boot image"
[ $STATE = recovery ] || die "boot the phone into TWRP first (Volume Up + Home + Power)"
size=$(wc -c <"$img" | tr -d ' ')
room=$(root "blockdev --getsize64 $BYNAME/BOOT")
[ "$size" -le "$room" ] 2>/dev/null || die "image of $size bytes does not fit BOOT ($room)"
want=$(hsum "$img")
a push "$img" /tmp/unimalade-boot.img >/dev/null || die "push to the phone's /tmp failed"
[ "$(root 'sha256sum /tmp/unimalade-boot.img' | cut -d' ' -f1)" = "$want" ] || die "the pushed file differs; nothing written"
echo "writing BOOT ($size bytes) ..."
root "dd if=/tmp/unimalade-boot.img of=$BYNAME/BOOT bs=1048576 2>/dev/null; sync"
got=$(root "dd if=$BYNAME/BOOT bs=1048576 2>/dev/null | head -c $size | sha256sum" | cut -d' ' -f1)
[ "$got" = "$want" ] || die "BOOT does not read back as written. DO NOT REBOOT: run  j7-write-boot.sh restore"
root "rm /tmp/unimalade-boot.img"
[ -z "$REBOOT" ] || { a reboot; echo "rebooting into it"; }
echo "BOOT written and read back. Start it:  adb reboot (from TWRP: Reboot > System)."
echo "Way back: Volume Down + Power until dark, then Volume Up + Home + Power (TWRP), then  j7-write-boot.sh restore"
