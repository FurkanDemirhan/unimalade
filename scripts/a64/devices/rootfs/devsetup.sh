#!/sbin/sh
# Before SurfaceFlinger: which DRM card shows the picture, and whether a GPU draws or Mesa's software driver does.
# Kernel command line: androidboot.jbr.gfx=auto|soft, androidboot.jbr.mode=WxH (the HDMI mode SurfaceFlinger takes).
. /say.sh
b=/sbin/busybox
export PATH=/sbin:/system/bin
echo unimalade >/sys/power/wake_lock 2>/dev/null   # no suspend: nothing here can wake the board again
# system_server drives these (no vendor init.rc chowns them here). Without them libsuspend 4.2.2 finds no back end, counts itself
# as set up anyway and the first screen-off calls through a null pointer: system_server dies. The wake lock still holds.
$b chown 1000:1000 /sys/power/autosleep /sys/power/wakeup_count /sys/power/state 2>/dev/null
n=0; while [ -z "$($b ls /sys/class/drm 2>/dev/null | $b grep 'card.-')" ] && [ ! -e /sys/class/graphics/fb0 ] && [ $n -lt 15 ]; do $b sleep 1; n=$((n+1)); done
case $($b uname -r) in 3.*) [ ! -e /dev/graphics/fb0 ] || /sbin/jbrtool fb /dev/graphics/fb0 on;; esac   # panel on, backlight
kms=$($b ls /sys/class/drm 2>/dev/null | $b grep 'card.-' | $b tr '\n' ' ')
[ -n "$kms" ] || { [ -e /sys/class/graphics/fb0 ] && kms="fbdev only" || say "NO DISPLAY DRIVER: no DRM connector and no fb0, SurfaceFlinger will fail (adb still works)"; }
gpu=; for r in /sys/class/drm/renderD*; do
  d=$($b basename "$($b readlink $r/device/driver)"); case $d in v3d|panfrost|lima) gpu=$d;; esac
done
setprop ro.jbr.drm.mode "$(arg mode)"
if [ "$(arg gfx)" != soft ] && [ -n "$gpu" ]; then
  setprop ro.jbr.gralloc.dmabuf 1
  say "GPU driver $gpu: Mesa draws with the hardware; connectors: $kms"
else
  setprop mesa.android.no.kms.swrast true
  say "$([ -n "$gpu" ] && echo "software drawing asked for" || echo "no GPU driver came up") : software drawing (llvmpipe); connectors: $kms"
fi
setprop ctl.start surfaceflinger
