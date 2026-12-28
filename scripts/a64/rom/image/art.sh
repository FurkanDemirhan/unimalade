# Sourced in the guest: boot class path and the arm64 boot image (compiled once per boot by the on-target dex2oat).
export PATH=/sbin:/system/bin LD_LIBRARY_PATH=/system/lib ANDROID_ROOT=/system ANDROID_DATA=/data
. /bcp.sh
# A full machine: the kernel's default overcommit heuristic refuses ART's big reservation and 64-bit ART then searches below
# 4 GB for ever (am and input at 100 % on the J7). Always overcommit; compressed swap where the kernel has zram.
echo 1 >/proc/sys/vm/overcommit_memory
if [ -e /sys/block/zram0 ] && ! /sbin/busybox grep -q zram /proc/swaps; then
  z=/dev/block/zram0; [ -e $z ] || z=/dev/zram0
  echo lz4 >/sys/block/zram0/comp_algorithm 2>/dev/null
  echo 768M >/sys/block/zram0/disksize 2>/dev/null && /sbin/busybox mkswap $z >/dev/null && /sbin/busybox swapon $z
fi
boot_image() {
  # app code compiled ahead (rom/precompile.sh): linked, so that it is not in RAM twice; installd replaces a stale one
  for f in /system/dalvik-cache/arm64/*; do [ ! -e $f ] || /sbin/busybox ln -sf $f /data/dalvik-cache/arm64/; done
  F=/system/framework; [ -s $F/arm64/boot.art ] && return 0
  A=""; for j in $(echo $BOOTCLASSPATH | /sbin/busybox tr : ' '); do A="$A --dex-file=$j --dex-location=$j"; done
  # One try, no retry: the old SIGSEGV (kernel heap under the stack) and hang (ART lost wakeup) are fixed, docs/spikes/A64-corpus.md.
  t0=$(/sbin/busybox date +%s)
  # androidboot.d2o=SECONDS: emulated CPUs (x86_64 without KVM) need far longer
  L=$(/sbin/busybox sed -n 's/.*androidboot.d2o=\([0-9]*\).*/\1/p' /proc/cmdline)
  /sbin/busybox timeout ${L:-120} dex2oat $A $IMAGE_CLASSES --oat-file=$F/arm64/boot.oat --oat-location=$F/arm64/boot.oat --image=$F/arm64/boot.art --base=0x70000000 \
    --instruction-set=arm64 --instruction-set-features=default --runtime-arg -Xms64m --runtime-arg -Xmx512m
  rc=$?; echo "dex2oat rc=$rc $(($(/sbin/busybox date +%s) - t0)) s $(/sbin/busybox ls -l $F/arm64/boot.oat)"
  [ $rc = 0 ] && return 0
  echo "!!!!! BOOT IMAGE COMPILE FAILED rc=$rc (139 = crash, 143 = hang) - this is a bug, not a flake !!!!!"
  /sbin/busybox rm -f $F/arm64/boot.*
  /sbin/busybox dmesg | /sbin/busybox grep -A30 "fatal signal" | /sbin/busybox tail -n 32
  /system/bin/logcat -d -v brief -b main | /sbin/busybox grep dex2oat | /sbin/busybox grep -v "Skipping class" | /sbin/busybox tail -n 30 | /sbin/busybox cut -c1-250
  return 1
}
