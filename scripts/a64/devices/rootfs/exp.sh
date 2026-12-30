# Sourced by test.sh on a test start (exp=1) once HOME is there: answers to the open questions go to CACHE, then 200 s for
# adb over the cable (to stay longer: busybox killall jbrtool, then start a new "jbrtool guard SECONDS - -").
if cache; then
  $b mount -t debugfs none /sys/kernel/debug 2>/dev/null
  {
    echo "== kernel"; $b uname -r; $b head -n 5 /proc/meminfo
    echo "== deferred"; $b cat /sys/kernel/debug/devices_deferred
    echo "== modules"; $b cat /proc/modules
    echo "== power"; for f in /sys/class/power_supply/*; do echo "$f"; $b cat $f/uevent; done
    echo "== input"; $b grep -E "^N|^H" /proc/bus/input/devices
    echo "== sound"; $b cat /proc/asound/cards
    echo "== net"; $b ls /sys/class/net /sys/class/udc /sys/class/watchdog /sys/class/backlight
    echo "== thermal"; $b cat /sys/class/thermal/thermal_zone*/type /sys/class/thermal/thermal_zone*/temp
    echo "== cpufreq"; $b cat /sys/devices/system/cpu/online /sys/devices/system/cpu/cpu*/cpufreq/scaling_cur_freq
  } >/cache/exp.txt 2>&1
  getevent -l -c 60 >/cache/getevent.txt 2>&1 & ge=$!   # -c: it ends by itself after 60 events and then writes them out
  # Wi-Fi: scan with an empty configuration, so nothing is joined; only the number of networks is kept
  {
    echo "== wifi"; $b ifconfig wlan0 up && echo "wlan0 up"
    echo "ctrl_interface=wlan0" >/dev/wpaexp.conf; $b chmod 666 /dev/wpaexp.conf
    setprop ctl.start wpa_off; $b sleep 3   # stage1.sh: Android's supplicant service, with this configuration
    wpa_cli -iwlan0 scan; $b sleep 10
    echo "networks seen: $(wpa_cli -iwlan0 scan_results | $b sed 1,2d | $b grep -c :)"
    setprop ctl.stop wpa_off
    echo "== brcm"; dmesg | $b grep -iE "brcm|cfg80211|mmc1|pwrseq" | $b sed 's/\([0-9a-fA-F]\{2\}:\)\{5\}[0-9a-fA-F]\{2\}/xx/g'
  } >>/cache/exp.txt 2>&1
  $b sync
  $b sleep 200
  { echo "== interrupts"; $b cat /proc/interrupts; } >>/cache/exp.txt
  kill $ge 2>/dev/null; $b umount /cache
fi
