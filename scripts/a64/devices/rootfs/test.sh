#!/sbin/sh
# Device version of the VM's test.sh: compile the boot image, let zygote go, report. Never powers off.
. /say.sh
b=/sbin/busybox
export PATH=/sbin:/system/bin
[ -z "$(arg test)" ] || $b ifconfig eth0 10.0.2.15 netmask 255.255.255.0 up   # QEMU test
say "Unimalade on $(arg device): kernel $($b uname -r), page size $($b sed -n 's/^KernelPageSize: *//p' /proc/self/smaps | $b head -n 1)"
. /art.sh
say "compiling the boot image (every start; some minutes on a small core)"
if boot_image; then
  case $($b uname -r) in 3.*) [ ! -e /dev/graphics/fb0 ] || /sbin/jbrtool fb /dev/graphics/fb0 order;; esac   # SurfaceFlinger is up
  $b touch /dev/go; say "boot image ready, starting Android"
else say "BOOT IMAGE FAILED: adb shell logcat -d"; exit 1; fi
keep_logs() {   # on the J7 only: logs and a screenshot to CACHE, then TWRP
  [ "$(arg device)" = j7 ] || return 0
  for u in /sys/class/block/*/uevent; do
    $b grep -qx PARTNAME=CACHE $u 2>/dev/null || continue
    d=${u%/uevent}; $b mkdir -p /cache; $b mount -t ext4 /dev/block/${d##*/} /cache || $b mount -t ext4 /dev/${d##*/} /cache || continue
    logcat -d -v time >/cache/system-logcat.log; dmesg >/cache/system-dmesg.log; screencap -p /cache/screen.png
    dumpsys SurfaceFlinger >/cache/surfaceflinger.txt; $b umount /cache
  done
  /sbin/jbrtool recovery
}
n=0; while [ $n -lt 900 ]; do
  [ -z "$(arg exp)" ] || [ $n -lt 300 ] || break
  if logcat -d -v brief -b events 2>/dev/null | $b grep -q "am_activity_launch_time.*com.android.launcher"; then
    say "HOME reached after $n s"
    [ "$(arg device)" = j7 ] || settings put system screen_off_timeout 2147483647   # a phone's AMOLED is not held on
    if [ -n "$(arg exp)" ]; then $b sleep 30; keep_logs; fi
    $b killall jbrtool 2>/dev/null; exit 0; fi
  $b sleep 5; n=$((n+5))
done
say "no home screen after $n s: adb shell logcat -d"
keep_logs
