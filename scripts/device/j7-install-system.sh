#!/bin/sh
# Owner: keep the system on the Galaxy J7 2016, so that it starts without the Mac. TWRP running. WRITES SYSTEM only: a new
# file system with rootfs.cpio.gz on it (the old ROM is gone). BOOT (j7-write-boot.sh) uses it when no host answers.
# Needs the verified backup. usage: scripts/device/j7-install-system.sh [rootfs.cpio.gz]
set -e
. "$(dirname "$0")/j7-common.sh"
img=${1:-$R/artifacts/devices/j7/rootfs.cpio.gz}   # not f: verified_backup uses that
[ -s "$img" ] || die "no file $img: run scripts/a64/devices/mkimage.sh j7"
find_j7
verified_backup
[ $STATE = recovery ] || die "boot the phone into TWRP first (Volume Up + Home + Power)"
p=$(root "readlink -f $BYNAME/SYSTEM")
[ "$(root "grep PARTNAME /sys/class/block/${p##*/}/uevent")" = PARTNAME=SYSTEM ] || die "$BYNAME/SYSTEM is not the partition named SYSTEM"
root "umount /system 2>/dev/null; umount /system_root 2>/dev/null"
[ -z "$(root "grep '^$p \|/by-name/SYSTEM ' /proc/mounts")" ] || die "SYSTEM is still mounted; nothing written"
echo "new file system on SYSTEM ($p) ..."
root "mke2fs -F -q -t ext4 -b 4096 $p >/dev/null 2>&1; mkdir -p /tmp/sysimg; mount -t ext4 $p /tmp/sysimg; mkdir -p /tmp/sysimg/unimalade"
[ -n "$(root "grep ' /tmp/sysimg ext4 ' /proc/mounts")" ] || die "SYSTEM does not mount"
a push "$img" /tmp/sysimg/unimalade/rootfs.cpio.gz >/dev/null || die "push failed"
[ "$(root 'sync; sha256sum /tmp/sysimg/unimalade/rootfs.cpio.gz' | cut -d' ' -f1)" = "$(hsum "$img")" ] || die "the stored file differs"
root "umount /tmp/sysimg"
echo "system stored. It starts with BOOT = unimalade-j7-318.img when no Mac answers."
