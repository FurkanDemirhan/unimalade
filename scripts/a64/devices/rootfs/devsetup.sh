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
# the J7's sensors on 3.18 (sensors.exynos7870), switched by system_server
for i in /sys/class/input/input*; do
  case $($b cat $i/name 2>/dev/null) in accelerometer_sensor|proximity_sensor)
    for f in $i/enable $i/poll_delay; do [ ! -e $f ] || $b chown 1000:1000 $f; done;; esac
done
# the J7's backlight, touch key lights and vibrator, for system_server
for f in /sys/class/backlight/panel/brightness /sys/class/sec/sec_touchkey/brightness /sys/class/timed_output/vibrator/enable; do
  [ ! -e $f ] || $b chown 1000:1000 $f
done
# data counting (Android kernels), as AOSP's init.rc: system_server (net_bw_acct) sets the counter sets, apps read their tags
$b chown 0:3007 /proc/net/xt_qtaguid/ctrl 2>/dev/null; $b chown 0:3006 /proc/net/xt_qtaguid/stats 2>/dev/null
$b chmod 644 /dev/xt_qtaguid 2>/dev/null
# A full phone (the system sits in RAM): the kernel's default heuristic then refuses ART's big reservations, and 64-bit ART
# searches below 4 GB for ever (am and input spun at 100 % on the J7). Always overcommit, and give it compressed swap.
echo 1 >/proc/sys/vm/overcommit_memory
if [ -x /system/bin/wpa_supplicant ]; then   # 1010 wifi, 1014 dhcp
  $b mkdir -p /data/misc/wifi/sockets /data/misc/dhcp /data/system
  $b chown 1010:1010 /data/misc/wifi /data/misc/wifi/sockets; $b chmod 770 /data/misc/wifi /data/misc/wifi/sockets
  $b chown 1014:1014 /data/misc/dhcp
  # mainline's brcmfmac makes up a new MAC at every start: keep one random, locally administered one (not the factory's).
  # Here, before the framework: its own randomisation (WifiStateMachine.jbrApplyMacPolicy) takes this one as the base.
  if [ -d /sys/module/brcmfmac ]; then
    n=0; while [ ! -e /sys/class/net/wlan0 ] && [ $n -lt 10 ]; do $b sleep 1; n=$((n+1)); done
    f=/data/misc/wifi/jbr-mac
    [ -s $f ] || (umask 077; $b od -An -N5 -tx1 /dev/urandom | $b awk '{print "02:"$1":"$2":"$3":"$4":"$5}' >$f)
    $b ip link set wlan0 address "$($b cat $f)"
  fi
fi
# Bluetooth (1002 bluetooth, 3008 net_bt_stack): its data, the chip's power switch (rfkill) and serial port
if [ -f /system/lib/hw/bluetooth.default.so ]; then
  $b mkdir -p /data/misc/bluedroid /data/misc/bluetooth
  $b chown 1002:3008 /data/misc/bluedroid /data/misc/bluetooth; $b chmod 770 /data/misc/bluedroid /data/misc/bluetooth
  for r in /sys/class/rfkill/rfkill*; do
    [ "$($b cat $r/type)" != bluetooth ] || { $b chown 1002:1002 $r/state; $b chmod 660 $r/state; }
  done
  [ ! -e /dev/ttySAC0 ] || { $b chown 1002:1002 /dev/ttySAC0; $b chmod 660 /dev/ttySAC0; }
fi
# another system version than at /data's last start: its compiled app code is of the old boot image (user data stays)
v=$($b sed -n 's/^ro.jbr.version=//p' /system/build.prop)
if [ -n "$v" ] && [ "$v" != "$($b cat /data/jbr-version 2>/dev/null)" ]; then
  $b find /data/dalvik-cache -type f -exec $b rm {} +; echo $v >/data/jbr-version
fi
# mainline on the J7: the sound drivers are modules (stage1.sh brings them). In the background, so that a probe that hangs
# cannot stop the start; init leaves a oneshot service's children running. AudioFlinger opens the card only when it plays.
[ ! -f /sound/order ] || (for m in $($b cat /sound/order); do $b insmod /sound/$m; done) </dev/null >/dev/null 2>&1 &
z=/dev/block/zram0; [ -e $z ] || z=/dev/zram0
if [ -e $z ]; then
  echo lz4 >/sys/block/zram0/comp_algorithm 2>/dev/null
  echo 768M >/sys/block/zram0/disksize && $b mkswap $z >/dev/null && $b swapon $z
fi
n=0; while [ -z "$($b ls /sys/class/drm 2>/dev/null | $b grep 'card.-')" ] && [ ! -e /sys/class/graphics/fb0 ] && [ $n -lt 15 ]; do $b sleep 1; n=$((n+1)); done
case $($b uname -r) in 3.*) [ ! -e /dev/graphics/fb0 ] || /sbin/jbrtool fb /dev/graphics/fb0 on;; esac   # panel on, backlight
kms=$($b ls /sys/class/drm 2>/dev/null | $b grep 'card.-' | $b tr '\n' ' ')
[ -n "$kms" ] || { [ -e /sys/class/graphics/fb0 ] && kms="fbdev only" || say "NO DISPLAY DRIVER: no DRM connector and no fb0, SurfaceFlinger will fail (adb still works)"; }
gpu=; for r in /sys/class/drm/renderD*; do
  d=$($b basename "$($b readlink $r/device/driver)"); case $d in v3d|panfrost|lima) gpu=$d;; esac
done
setprop ro.jbr.drm.mode "$(arg mode)"
# the J7's own display driver: its buffers are write combined (slow to copy from), so flip them, and BGRA needs no swap
for c in /sys/class/drm/card?; do
  [ "$($b basename "$($b readlink $c/device/driver)")" != exynos-drm ] || [ "$gpu" != panfrost ] || [ "$(arg gfx)" = soft ] || {
    setprop ro.jbr.fb.bgra 1; setprop ro.jbr.fb.flip 1
    setprop ro.jbr.fb.dpms 1   # screen off turns the panel off
    setprop drm.gpu.vendor_name panfrost   # exynos-drm has a render node too: Mesa must not take that one
  }
done
# The J7's Mali (mkimage.sh puts the library and its parts into the image). Software drawing instead: kernel line or jbr.conf
# gfx=soft, the file /data/jbr-gfx-soft, or a start with the GPU that did not reach home (/data/jbr-gfx-trying, which
# test.sh removes at home). /data/jbr-gfx-break: a test of that way back.
mali=
if [ -f /system/mali/gralloc.so ] && [ -e /dev/mali0 ] && [ "$(arg gfx)" != soft ] && [ ! -e /data/jbr-gfx-soft ]; then
  if [ -e /data/jbr-gfx-trying ]; then say "the last start with the GPU did not reach home: software drawing (rm /data/jbr-gfx-trying to try again)"
  else : >/data/jbr-gfx-trying; $b sync; mali=1; fi
fi
if [ -n "$mali" ]; then
  $b chmod 666 /dev/mali0 /dev/ion /dev/sw_sync
  $b mount -o bind /system/mali/egl.cfg /system/lib/egl/egl.cfg
  $b mount -o bind /system/mali/gralloc.so /system/lib/hw/gralloc.default.so
  [ ! -e /data/jbr-gfx-break ] || $b mount -o bind /system/mali/egl.cfg /system/lib/egl/libGLES_mali.so
  setprop ro.zygote.disable_gl_preload true   # the library opens the GPU: not in zygote, before the fork
  say "Mali draws (software instead: touch /data/jbr-gfx-soft); connectors: $kms"
elif [ "$(arg gfx)" != soft ] && [ -n "$gpu" ]; then
  setprop ro.jbr.gralloc.dmabuf 1
  say "GPU driver $gpu: Mesa draws with the hardware; connectors: $kms"
else
  setprop mesa.android.no.kms.swrast true
  say "$([ -n "$gpu" ] && echo "software drawing asked for" || echo "no GPU driver came up") : software drawing (llvmpipe); connectors: $kms"
fi
setprop ctl.start surfaceflinger
: >/dev/devsetup-done   # test.sh lets zygote go after this
