# init service "jbrfirst", once per /data, after the first boot: Launcher2 drops Gallery from its list when Gallery switches
# its camera parts off (there is no camera), and shows it again after a restart.
b=/sbin/busybox
[ ! -f /data/.jbr-first ] || exit 0
# wait for Gallery to have done it (a slow machine takes minutes)
n=0; while [ $n -lt 120 ] && ! dumpsys package com.android.gallery3d | $b grep -q '^ *com.android.camera.CameraLauncher'; do $b sleep 5; n=$((n+1)); done
$b sleep 5
$b killall com.android.launcher   # not am force-stop: with windows on, AMS looped starting Home
$b touch /data/.jbr-first
