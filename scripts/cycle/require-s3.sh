#!/bin/sh
# Refuses to go on unless exactly one adb device is attached and it is the GT-I8200 (goldenve3g). Source it: `. scripts/cycle/require-s3.sh`
# recovery.sh sets S3_RECOVERY=1: a phone in Unimalade recovery counts too
# the J7 with Unimalade (its adb serial is its name) and simulators (emulator-N, 127.0.0.1:PORT) do not count; the phone's serial goes into ANDROID_SERIAL, so every later adb call means the phone
s=$(adb devices | awk -v r="$S3_RECOVERY" '($2=="device" || (r && $2=="recovery")) && $1!="unimalade-j7" && $1!~/^(emulator-|127[.]0[.]0[.]1:|localhost:)/{print $1}')
n=$(printf '%s' "$s" | grep -c .)
[ "$n" = "1" ] || { echo "REFUSED: need exactly one adb device, found $n"; exit 3; }
ANDROID_SERIAL=$s; export ANDROID_SERIAL
d=$(adb shell getprop ro.product.device 2>/dev/null | tr -d '\r')
case "$d" in *golden*|*i8200*|*I8200*) ;; *) echo "REFUSED: attached device is not the GT-I8200 (ro.product.device='$d')"; exit 3;; esac
