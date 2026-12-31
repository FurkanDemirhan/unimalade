# Sourced by test.sh on a test start (exp=1) once HOME is there: answers to the open questions go to CACHE, then 100 s for
# adb over the cable (to stay longer: busybox killall jbrtool, then start a new "jbrtool guard SECONDS - -").
# Mainline: the display, its backlight and off/on, frame times, the cable state; does nothing without the cpufreq policies.
# With /sound/tone.wav (the sound test image, j7-boot.sh SOUND=1): the loudspeaker test instead of those.
pol=/sys/devices/system/cpu/cpufreq/policy; tz=/sys/class/thermal/thermal_zone0
mc() { $b cat $tz/temp; }
secs() { $b cut -d. -f1 /proc/uptime; }
state() { echo "$(mc) mC, cpu $($b cat ${pol}0/cpuinfo_cur_freq)/$($b cat ${pol}4/cpuinfo_cur_freq) kHz, gpu $($b cat /sys/kernel/debug/clk/fout_g3d_pll/clk_rate) Hz"; }
bl=/sys/class/backlight/panel
drm() {
  for c in /sys/class/drm/card?; do echo "$c $($b basename "$($b readlink $c/device/driver)")"; done
  for c in /sys/class/drm/card*-*; do echo "$c $($b cat $c/status) $($b cat $c/enabled) dpms $($b cat $c/dpms) $($b head -n 1 $c/modes)"; done
  for f in /sys/kernel/debug/dri/[0-9]/state; do echo "-- $f"; $b cat $f; done
  for f in /sys/class/graphics/fb*; do echo "$f $($b cat $f/name)"; done
  [ -d $bl ] && echo "backlight $($b cat $bl/brightness) of $($b cat $bl/max_brightness), actual $($b cat $bl/actual_brightness) power $($b cat $bl/bl_power)"
  $b grep -iE "decon|dsim" /proc/interrupts; $b grep -E "vclk|eclk|mipiphy" /sys/kernel/debug/clk/clk_summary
  $b grep -E "LCD|ldo29|ldo30" /sys/kernel/debug/regulator/regulator_summary
  echo "props: flip $(getprop ro.jbr.fb.flip) bgra $(getprop ro.jbr.fb.bgra)"; logcat -d -s gralloc | $b tail -n 5
}
klog() { dmesg | $b grep -iE "ea8061|dsim|dsi@|14800000|decon|exynos-drm|sysmmu|iommu|simple-?drm|fbcon|panel|vblank|flip_done" | $b tail -n ${1:-60}; }
backlight() {   # 100, 50, 10, 100 %, 3 s each
  [ -d $bl ] || { echo "NO BACKLIGHT"; return; }
  for v in 40 102 255; do echo $v >$bl/brightness; echo "set $v: $($b cat $bl/brightness)"; $b sleep 3; done
  echo 162 >$bl/brightness
}
offon() {   # Android's power key twice: what reaches the kernel
  for i in 1 2; do
    dmesg -c >/dev/null
    echo "-- off $i"; input keyevent 26; $b sleep 5; dumpsys power | $b grep -E "mScreenOn|mWakefulness"; drm | $b grep -E "dpms|backlight"
    echo "-- on $i"; input keyevent 26; $b sleep 5; input keyevent 82; dumpsys power | $b grep -E "mScreenOn|mWakefulness"; drm | $b grep -E "dpms|backlight"
    klog 20
  done
}
panelcycle() {   # the panel's own off and on (display off, sleep in, reset, init), which needs SurfaceFlinger out of the way
  [ -d $bl ] || return 0
  stop zygote; stop surfaceflinger; $b sleep 5
  for i in 1 2; do
    dmesg -c >/dev/null
    echo "-- blank $i"; echo 4 >/sys/class/graphics/fb0/blank; $b sleep 5; $b cat /sys/class/drm/card*-DSI-*/dpms
    echo "-- unblank $i"; echo 0 >/sys/class/graphics/fb0/blank; $b sleep 5; $b cat /sys/class/drm/card*-DSI-*/dpms
    klog 30
  done
  start surfaceflinger; start zygote; $b sleep 15; n=0; while [ "$(getprop init.svc.bootanim)" != stopped ] && [ $n -lt 90 ]; do $b sleep 2; n=$((n+2)); done
  echo "system up again after ${n} s of waiting"; $b sleep 10
}
port() { for f in /sys/class/power_supply/*; do [ ! -e $f/online ] || printf '%s=%s ' ${f##*/} $($b cat $f/online); [ ! -e $f/status ] || printf '%s,%s%% ' "$($b cat $f/status)" $($b cat $f/capacity); done; }
cable() {   # 60 s: the wall charger in place of the computer; a line per change
  am start -a android.intent.action.POWER_USAGE_SUMMARY >/dev/null   # the battery screen: the sign to do it
  t0=$(secs); last=
  while s=$(($(secs) - t0)); [ $s -lt 60 ]; do
    now="$(port) udc=$($b cat /sys/class/udc/*/state)"
    [ "$now" = "$last" ] || { last=$now; echo "$s s: $now"; $b sync; }
    $b sleep 1
  done
}
ticks() { $b awk '{print $14 + $15}' /proc/$1/stat; }
frames() {   # Settings flung for 20 s: frame intervals and SurfaceFlinger's CPU time
  settings put system screen_off_timeout 600000
  ! dumpsys power | $b grep -qE "mScreenOn=false|mWakefulness=Asleep" || input keyevent 26
  input keyevent 82; am start -a android.settings.SETTINGS >/dev/null; $b sleep 5
  w=com.android.settings/com.android.settings.Settings
  dumpsys SurfaceFlinger --latency-clear $w
  p=$($b pidof surfaceflinger); a=$(ticks $p); t0=$(secs)
  while [ $(($(secs) - t0)) -lt 20 ]; do input swipe 360 1000 360 300; $b sleep 1; input swipe 360 300 360 1000; $b sleep 1; done
  a=$(($(ticks $p) - a)); t=$(($(secs) - t0))
  dumpsys SurfaceFlinger --latency $w >/cache/frames
  echo "surfaceflinger $a ticks (of 100 a second) in $t s"
  # the last 127 frames: intervals between shown ones, pauses between the swipes left out
  $b awk 'NF == 3 && $2 > 0 && $2 < 9e18 { if (q && $2 - q < 1e8) print ($2 - q) / 1e6; q = $2 }' /cache/frames |
    $b sort -n | $b awk '{v[NR] = $1; s += $1} END {if (NR) printf "  %d frames, median %.1f ms, mean %.1f ms, slowest tenth from %.1f ms\n", NR, v[int((NR + 1) / 2)], s / NR, v[int(NR * 0.9)]; else print "  no frames"}'
  input keyevent 3
}
lim() {   # lim SECS COMMAND...: in the background, never waited for without a limit
  n=$1; shift; "$@" & p=$!; i=0
  while kill -0 $p 2>/dev/null && [ $i -lt $n ]; do $b sleep 1; i=$((i+1)); done
  if kill -0 $p 2>/dev/null; then echo "TIMEOUT after $n s: $*"; kill -9 $p; return 1; fi
  wait $p || { echo "FAILED ($?): $*"; return 1; }
}
irqs() { $b grep -iE "dma|i2s|14890000|148a0000" /proc/interrupts || echo "no DMA interrupt line"; }
clocks() { $b grep -E "aud_pll|mi2s|mixer|apb_aud" /sys/kernel/debug/clk/clk_summary; }
dapm() { for f in /sys/kernel/debug/asoc/*/*/dapm/DAC /sys/kernel/debug/asoc/*/*/dapm/SPKDRV /sys/kernel/debug/asoc/*/*/dapm/"Mixer Clocks"; do [ ! -f "$f" ] || $b head -n 1 "$f"; done; }
regs() {   # the audio DMA (PL330), I2S0 and the block's reset bits; only with a card, so the clocks are on
  $b grep -q J7 /proc/asound/cards || return 0
  d=0x1489; echo "-- PL330 CR0 CR1 CR2 CR3 CR4 CRD"; lim 3 /sound/peek ${d}0e00 ${d}0e04 ${d}0e08 ${d}0e0c ${d}0e10 ${d}0e14
  echo "-- PL330 DSR INTEN ES INTSTATUS FSRD FSRC FTRD FTR0 CSR0 CPC0 SAR0 DAR0"
  lim 3 /sound/peek ${d}0000 ${d}0020 ${d}0024 ${d}0028 ${d}0030 ${d}0034 ${d}0038 ${d}0040 ${d}0100 ${d}0104 ${d}0400 ${d}0404
  echo "-- I2S0 CON MOD FIC PSR FICS, reset bits"; lim 3 /sound/peek 0x148a0000 0x148a0004 0x148a0008 0x148a000c 0x148a0018 0x148f1000
}
pcm() { $b cat /proc/asound/card0/pcm0p/sub0/status 2>&1 | $b grep -E "state|hw_ptr|appl_ptr|closed|No such"; }
card() {
  $b cat /proc/asound/cards /proc/asound/pcm; echo "-- deferred"; $b cat /sys/kernel/debug/devices_deferred
  echo "-- mixer"; /sound/tinymix; echo "-- clocks"; clocks; echo "-- interrupts"; irqs
  dmesg | $b grep DBUFF; regs
}
play() {   # play VOLUME: 440 Hz at -30 dBFS for 2 s; 0 only if it ended by itself
  lim 3 /sound/tinymix $vol $1; /sound/tinymix | $b grep "Speaker"
  echo "-- before"; irqs
  /sound/tinyplay /sound/tone.wav & p=$!
  $b sleep 1; echo "-- 1 s"; pcm; dapm; regs; clocks
  $b sleep 1; echo "-- 2 s"; pcm
  i=0; while kill -0 $p 2>/dev/null && [ $i -lt 6 ]; do $b sleep 1; i=$((i+1)); done
  if kill -0 $p 2>/dev/null; then echo "TIMEOUT: tinyplay still running"; pcm; kill -9 $p; return 1; fi
  wait $p; r=$?; echo "tinyplay ended: $r"; echo "-- after"; irqs; return $r
}
androidsound() {   # the system's notification sound once through the framework (media volume 4 of 15), then idle
  $b grep -q " /sys/kernel/debug " /proc/mounts || $b mount -t debugfs debugfs /sys/kernel/debug
  $b cat /proc/asound/cards; echo "volume control: $(dmesg | $b grep -cE "cod3026|audmixer") kernel lines"
  s=/system/media/audio/notifications/$(getprop ro.config.notification_sound); [ -f $s ] || s=$($b ls /system/media/audio/notifications/*.ogg | $b head -n 1)
  v=$(settings get system volume_music_speaker); case $v in [0-9]*) ;; *) v=11;; esac
  service call audio 6 i32 3 i32 4 i32 0   # IAudioService.setStreamVolume(STREAM_MUSIC, 4, 0)
  input keyevent 82   # past the lock screen
  logcat -c; dmesg -c >/dev/null
  am start -a android.intent.action.VIEW -d file://$s -t audio/ogg
  $b sleep 1; echo "-- 1 s: $s"; pcm; dapm; clocks
  $b sleep 12; echo "-- 13 s, idle"; pcm; dapm; clocks
  for f in /sys/devices/platform/*/148a0000.i2s/power/runtime_status /sys/devices/platform/*/14890000.dma-controller/power/runtime_status; do [ ! -f $f ] || echo "$f $($b cat $f)"; done
  logcat -d -s audio_jbrpc AudioFlinger | $b tail -n 10; klogs
  service call audio 6 i32 3 i32 $v i32 0; input keyevent 3
}
klogs() { dmesg | $b grep -iE "audmixer|cod3026|pl330|dma-controller|i2s|asoc|simple-card|simple-audio|snd|alsa|aud_pll|reset|1488|1489|148a|external abort|SError|Internal error" | $b tail -n 80; }
sound() {
  # a hang from here on: the hardware watchdog resets the phone, and with this mark stage 1 goes to TWRP
  : >/cache/unimalade-starting; $b sync
  $b grep -q " /sys/kernel/debug " /proc/mounts || $b mount -t debugfs debugfs /sys/kernel/debug
  for m in $($b cat /sound/order); do
    echo "insmod $m"; $b sync; lim 10 $b insmod /sound/$m; $b sync
  done
  $b sleep 3; echo "== card"; card; echo "== kernel log"; klogs; $b sync
  vol=$(/sound/tinymix | $b awk '/Speaker Playback Volume/ {print $1; exit}')
  if [ -z "$vol" ] || ! $b grep -q J7 /proc/asound/cards; then echo "NO SOUND CARD: nothing is played"; else
    am start -a android.settings.SOUND_SETTINGS >/dev/null   # the sound settings on screen: the tone comes now
    stop media; $b sleep 3
    echo "== tone, volume 1 of 7"; $b sync
    if play 1; then
      $b sync; $b sleep 4; echo "== tone again, volume 1 of 7"; $b sync; play 1   # not louder: the owner is at work
    else echo "the first tone did not end cleanly: no second one"; fi
    echo "== mute and power down"; lim 3 /sound/tinymix $vol 0; $b sleep 8; /sound/tinymix | $b grep "Speaker"; pcm; dapm
    start media
  fi
  echo "== kernel log, after"; klogs
  $b rm -f /cache/unimalade-starting; $b sync
}
if cache; then
  {
    echo "== kernel"; $b uname -r; $b head -n 5 /proc/meminfo
    echo "== deferred"; $b cat /sys/kernel/debug/devices_deferred
    echo "== modules"; $b cat /proc/modules
    echo "== power"; for f in /sys/class/power_supply/*; do echo "$f"; $b cat $f/uevent; done
    echo "== input"; $b grep -E "^N|^H" /proc/bus/input/devices
    echo "== sound"; $b cat /proc/asound/cards
    echo "== net"; $b ls /sys/class/net /sys/class/udc /sys/class/watchdog /sys/class/backlight
    echo "== thermal"
    for z in /sys/class/thermal/thermal_zone*; do
      echo "$z $($b cat $z/type) $($b cat $z/temp)"
      for f in $z/trip_point_*_temp; do echo " trip $($b cat ${f%temp}type) $($b cat $f)"; done
    done
    echo "== cpufreq"; $b cat /sys/devices/system/cpu/online /sys/devices/system/cpu/cpu*/cpufreq/scaling_cur_freq
    dmesg | $b grep -E "exynos-tmu|exynos7870-cpufreq|thermal"
  } >/cache/exp.txt 2>&1
  if [ -f /sound/tone.wav ]; then
    { echo "== sound test ($(state))"; sound; echo "== end: $(state)"; } >>/cache/exp.txt 2>&1
    $b sync; $b sleep 60; $b umount /cache; return 0
  fi
  if [ -d ${pol}0 ] && [ -d ${pol}4 ]; then
    # a hang (the screen back on while the audio clocks are off) ends in TWRP: the watchdog, then this mark
    : >/cache/unimalade-starting; $b sync
    for part in drm androidsound offon backlight drm; do
      { echo "== $part ($(state))"; $part; } >>/cache/exp.txt 2>&1; $b sync
    done
    { echo "== uevent"; for f in /sys/class/power_supply/*; do $b cat $f/uevent; done; } >>/cache/exp.txt 2>&1
    echo "== cable: plug in the wall charger now" >>/cache/exp.txt; cable >>/cache/exp.txt 2>&1
    { echo "== end: $(state)"; klog 40; dmesg | $b grep -E "s2mu005|exynos7870-cpufreq|exynos-tmu"; } >>/cache/exp.txt 2>&1
    $b rm -f /cache/unimalade-starting
  fi
  $b sync; $b sleep 30
  { echo "== interrupts"; $b cat /proc/interrupts; } >>/cache/exp.txt
  $b umount /cache
fi
