#!/sbin/sh
# Device version of the VM's test.sh: compile the boot image, let zygote go, report. Never powers off.
. /say.sh
b=/sbin/busybox
export PATH=/sbin:/system/bin
[ -z "$(arg test)" ] || $b ifconfig eth0 10.0.2.15 netmask 255.255.255.0 up   # QEMU test
say "Unimalade on $(arg device): kernel $($b uname -r), page size $($b sed -n 's/^KernelPageSize: *//p' /proc/self/smaps | $b head -n 1)"
. /art.sh
say "compiling the boot image (every start; some minutes on a small core)"
if boot_image; then $b touch /dev/go; say "boot image ready, starting Android"
else say "BOOT IMAGE FAILED: adb shell logcat -d"; exit 1; fi
n=0; while [ $n -lt 900 ]; do
  if logcat -d -v brief -b events 2>/dev/null | $b grep -q "am_activity_launch_time.*com.android.launcher"; then
    say "HOME reached after $n s"; settings put system screen_off_timeout 2147483647; exit 0; fi
  $b sleep 5; n=$((n+5))
done
say "no home screen after $n s: adb shell logcat -d"
