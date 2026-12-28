# PC image, service pcstart: boot image, zygote's go, then watch the start and keep logs on the stick's EFI partition.
. /art.sh
b=/sbin/busybox
boot_image && $b touch /dev/go
logs() {   # readable on any computer: EFI partition (FAT), folder logs/
  e=$($b cat /pc/esp 2>/dev/null); [ -n "$e" ] || return
  $b mkdir -p /mnt/esp; $b mount -t vfat -o nosuid,nodev,noexec /dev/block/$e /mnt/esp 2>/dev/null || return
  $b mkdir -p /mnt/esp/logs
  $b dmesg > /mnt/esp/logs/kernel.txt
  logcat -d -v time -b main -b system 2>&1 | $b tail -n 4000 > /mnt/esp/logs/android.txt
  { getprop; $b ps; $b ip addr; $b ip route; $b df; $b cat /proc/asound/cards; $b lsmod; } > /mnt/esp/logs/state.txt 2>&1
  $b umount /mnt/esp
}
n=0; while [ "$(getprop sys.boot_completed)" != 1 ] && [ $n -lt 300 ]; do $b sleep 2; n=$((n+2)); done
if [ "$(getprop sys.boot_completed)" != 1 ]; then
  logs
  setprop ctl.stop zygote; setprop ctl.stop surfaceflinger; $b sleep 2
  T=/dev/tty1
  # what was typed while Android had the screen must not reach the shell
  # one open for all three: the settings of a terminal go back to normal when its last user closes it
  { $b stty -icanon -echo min 0 time 3; $b cat >/dev/null; $b stty sane; } <$T
  $b chvt 1
  { echo; echo "Android did not start within 5 minutes. Last errors:"; logcat -d -v brief | $b grep -E "^[EF]/" | $b tail -n 20
    echo "Logs: folder logs/ on the stick's EFI partition. This is a root shell; 'poweroff -f' switches off."; } > $T 2>&1
  exec $b setsid $b sh -c "exec $b sh -i <$T >$T 2>&1"
fi
if [ ! -f /data/.pc-setup ]; then   # once: what a setup wizard would do (the image has none)
  # without these two the 4.2.2 key policy drops Home, Alt+Tab and the window keys
  settings put global device_provisioned 1; settings put secure user_setup_complete 1
  # a PC does not switch its screen off after 30 s
  settings put system screen_off_timeout 1800000 && $b touch /data/.pc-setup
fi
while :; do logs; $b sleep 600; done
