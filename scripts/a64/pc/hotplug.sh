#!/sbin/busybox sh
# one uevent (busybox uevent): load the driver; a disk that is not the boot stick becomes read-only
[ "$ACTION" = add ] || exit 0
[ -z "$MODALIAS" ] || /sbin/busybox modprobe -q "$MODALIAS"
if [ "$SUBSYSTEM" = block ]; then
  d=$(/sbin/busybox cat /pc/disk 2>/dev/null)
  case $DEVNAME in $d|${d}[0-9]*|${d}p[0-9]*) [ -z "$d" ] || exit 0;; loop*|ram*|dm-*) exit 0;; esac
  n=0; while [ ! -b /dev/block/$DEVNAME ] && [ $n -lt 10 ]; do /sbin/busybox sleep 0.2; n=$((n+1)); done
  /sbin/busybox blockdev --setro /dev/block/$DEVNAME
fi
