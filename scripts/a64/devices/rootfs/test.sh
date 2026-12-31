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
  case $($b uname -r) in 3.*)   # after SurfaceFlinger set its mode (with a stored boot image nothing else takes time here)
    n=0; while [ $n -lt 60 ] && ! service check SurfaceFlinger | $b grep -q ": found"; do $b sleep 1; n=$((n+1)); done
    [ ! -e /dev/graphics/fb0 ] || /sbin/jbrtool fb /dev/graphics/fb0 order;;
  esac
  n=0; while [ ! -e /dev/devsetup-done ] && [ $n -lt 60 ]; do $b sleep 1; n=$((n+1)); done   # a stored boot image: no wait here
  $b touch /dev/go; say "boot image ready, starting Android"
  # KMS: the kernel's text console would show at every restart of SurfaceFlinger; off once it has had the screen
  if $b ls /sys/class/drm 2>/dev/null | $b grep -q 'card.-'; then
    (n=0; while [ $n -lt 90 ] && ! service check SurfaceFlinger | $b grep -q ": found"; do $b sleep 1; n=$((n+1)); done
     [ $n -lt 90 ] || exit 0
     for v in /sys/class/vtconsole/vtcon*; do ! $b grep -q "frame buffer" $v/name || echo 0 >$v/bind; done
     [ ! -e /dev/graphics/fb0 ] || $b dd if=/dev/zero of=/dev/graphics/fb0 bs=65536 2>/dev/null) &
  fi
else say "BOOT IMAGE FAILED: adb shell logcat -d"; exit 1; fi
cache() {   # the J7's CACHE partition on /cache
  ! $b grep -q " /cache " /proc/mounts || return 0   # still mounted: a second mount fails and no logs would be saved
  d=$(arg part_CACHE)   # QEMU names no partitions (stage1.sh)
  for u in /sys/class/block/*/uevent; do ! $b grep -qx PARTNAME=CACHE $u 2>/dev/null || d=${u%/uevent}; done
  [ -n "$d" ] || return 1
  $b mkdir -p /cache; $b mount -t ext4 /dev/block/${d##*/} /cache || $b mount -t ext4 /dev/${d##*/} /cache
}
keep_logs() {   # on the J7 only: logs and a screenshot to CACHE, then TWRP
  [ "$(arg device)" = j7 ] || return 0
  if cache; then
    logcat -d -v time >/cache/system-logcat.log; dmesg >/cache/system-dmesg.log; screencap -p /cache/screen.png
    dumpsys SurfaceFlinger >/cache/surfaceflinger.txt; $b umount /cache
  fi
  /sbin/jbrtool recovery
}
# the GPU did not bring a home screen: the same start goes on with software drawing (the next ones too, see devsetup.sh)
software() {
  say "no home screen with the Mali library: software drawing now"
  if cache; then logcat -d -v time >/cache/mali-logcat.log; dmesg >/cache/mali-dmesg.log; $b umount /cache; fi
  stop zygote; stop surfaceflinger
  $b umount -l /system/lib/egl/libGLES_mali.so 2>/dev/null
  $b umount -l /system/lib/egl/egl.cfg; $b umount -l /system/lib/hw/gralloc.default.so
  setprop mesa.android.no.kms.swrast true
  start surfaceflinger
  n=0; while [ $n -lt 60 ] && ! service check SurfaceFlinger | $b grep -q ": found"; do $b sleep 1; n=$((n+1)); done
  case $($b uname -r) in 3.*) /sbin/jbrtool fb /dev/graphics/fb0 order;; esac
  logcat -c -b events; start zygote
}
mali=; ! $b grep -q " /system/lib/egl/egl.cfg " /proc/mounts || mali=1
# n: seconds of wall time (logcat is slow while something crashes in a loop)
up() { $b cut -d. -f1 /proc/uptime; }
t0=$(up); n=0; while [ $n -lt 900 ]; do
  if [ -n "$mali" ] && [ $n -ge 240 ]; then mali=; software; t0=$(up); fi
  [ -z "$(arg exp)" ] || [ $n -lt 300 ] || break
  if logcat -d -v brief -b events 2>/dev/null | $b grep -q "am_activity_launch_time.*com.android.launcher"; then
    say "HOME reached after $n s"
    [ -z "$mali" ] || $b rm -f /data/jbr-gfx-trying
    # stage 1's mark: this start is good
    if [ "$(arg device)" = j7 ] && cache; then $b rm -f /cache/unimalade-starting; $b umount /cache; fi
    [ "$(arg device)" = j7 ] || settings put system screen_off_timeout 2147483647   # a phone's AMOLED is not held on
    if [ -n "$(arg exp)" ]; then $b sleep 30; keep_logs; fi
    $b killall jbrtool 2>/dev/null; exit 0; fi
  $b sleep 5; n=$(($(up)-t0))
done
say "no home screen after $n s: adb shell logcat -d"
keep_logs
