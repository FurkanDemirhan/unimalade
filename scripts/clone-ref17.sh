#!/bin/sh
# Read-only reference of Android 17 QPR2 next to ref/android-10: shallow (depth 1), trimmed, never built (D-046).
# usage: scripts/clone-ref17.sh     run again to go on after a stop. Log: ref/android-17/clone.log
R=$(cd "$(dirname "$0")/.." && pwd)/ref/android-17; T=android-17.0.0_r2; U=https://android.googlesource.com/platform; mkdir -p "$R"; cd "$R" || exit 1
for p in frameworks/base packages/apps/Launcher3 packages/apps/Settings frameworks/native art bionic libcore system/core frameworks/av frameworks/minikin \
  frameworks/libs/systemui packages/modules/Permission packages/modules/Wifi packages/modules/Bluetooth packages/modules/Connectivity \
  packages/modules/adb packages/modules/Virtualization packages/providers/MediaProvider packages/inputmethods/LatinIME system/memory/lmkd system/logging \
  system/vold system/netd frameworks/libs/binary_translation hardware/interfaces; do
  [ $(df -g . | awk 'NR==2{print $4}') -gt 60 ] || { echo "stop: under 60 GB free"; exit 1; }
  [ -f "$p/.git/ref17-done" ] && continue
  if [ -d "$p/.git" ]; then git -C "$p" checkout -q -f $T; else mkdir -p "$(dirname "$p")"; git clone -q --depth 1 -b $T "$U/$p" "$p"; fi 2>>clone.err \
    && touch "$p/.git/ref17-done" && echo "$(date +%T) ok $p $(git -C "$p" rev-parse HEAD) $(du -sm "$p" | cut -f1) MB" >> clone.log || echo "$(date +%T) MISSING $p" >> clone.log
done
echo "finished $(date)" >> clone.log
