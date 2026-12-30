#!/sbin/sh
# J7, powered off with the cable in: S-Boot starts our kernel in charger mode (lpcharge=1) and init runs only "on charger".
# No Android: screen off; Power key: restart into Android; cable out: power off. The kernel charges by itself.
# Test without keys: touch /cache/unimalade-charger-test, then `reboot -p` with the cable in (the script presses Power itself).
# shortcut: no battery picture; add the charger program of system/core/charger if the owner wants one.
b=/sbin/busybox
export PATH=/sbin:/system/bin
$b killall jbrtool 2>/dev/null   # stage 1's 20-minute guard: it would restart into TWRP
# stage 1's mark: this is not a failed start
for u in /sys/class/block/*/uevent; do
  if $b grep -qx PARTNAME=CACHE $u; then
    d=${u%/uevent}; $b mkdir -p /cache; $b mount -t ext4 /dev/block/${d##*/} /cache || $b mount -t ext4 /dev/${d##*/} /cache
  fi
done
$b rm -f /cache/unimalade-starting
for n in /sys/class/input/event*; do ! $b grep -qx gpio_keys $n/device/name || key=/dev/input/${n##*/}; done
echo "charger mode: key device $key, battery $($b cat /sys/class/power_supply/battery/status)" >/cache/charger.log
if [ -f /cache/unimalade-charger-test ]; then
  $b rm /cache/unimalade-charger-test; echo "test: pressing Power in 20 s" >>/cache/charger.log
  ($b sleep 20; sendevent $key 1 116 1; sendevent $key 0 0 0; sendevent $key 1 116 0; sendevent $key 0 0 0
   $b sleep 60; /sbin/jbrtool recovery) &
fi
$b sync
echo 4 >/sys/class/graphics/fb0/blank
gone=0
while :; do
  if $b timeout 5 getevent -c 2 $key 2>/dev/null | $b grep -q '0001 0074 00000001'; then
    echo "Power key: restart" >>/cache/charger.log; $b sync; $b reboot -f
  fi
  if [ "$($b cat /sys/class/power_supply/battery/status)" = Discharging ]; then gone=$((gone+1)); else gone=0; fi
  if [ $gone -ge 2 ]; then echo "cable out: power off" >>/cache/charger.log; $b sync; $b poweroff -f; fi
done
