#!/sbin/busybox sh
# The PC image's /init (x86-disk.sh): drivers, the stick's data partition (grown to the end of the stick), every other disk
# read-only, then Android's init. Nothing here writes to a disk other than the one that holds PARTUUID=jbr.data.
b=/sbin/busybox
export PATH=/sbin
$b mount -t devtmpfs dev /dev; $b mount -t proc proc /proc; $b mount -t sysfs sys /sys
say() { echo "jbr: $*" > /dev/kmsg; echo "jbr: $*" > /dev/console; }
t() { x=$1; shift; /pc/lib/ld-linux-x86-64.so.2 --library-path /pc/lib /pc/bin/$x "$@"; }   # util-linux, e2fsprogs
echo 0 > /proc/sys/kernel/ctrl-alt-del   # else Ctrl+Alt+Del on the keyboard resets without a sync
echo /sbin/modprobe > /proc/sys/kernel/modprobe
# drivers by hardware, twice: a bus driver of the first pass makes new devices
for pass in 1 2; do
  $b find /sys/devices -name modalias | while read f; do $b modprobe -q "$($b cat "$f")" 2>/dev/null; done
  $b sleep 1
done
for m in $($b cat /pc/modules 2>/dev/null); do $b modprobe -q $m; done   # extra modules of a test (none by default)

id=$($b sed -n 's/.*jbr\.data=\([^ ]*\).*/\1/p' /proc/cmdline)
d=; n=0
while [ -n "$id" ] && [ $n -lt 40 ]; do d=$(t findfs PARTUUID=$id 2>/dev/null) && break; $b sleep 1; n=$((n+1)); done
disk=
if [ -n "$d" ]; then
  p=${d#/dev/}; disk=$($b basename $($b dirname $($b readlink -f /sys/class/block/$p))); num=$($b cat /sys/class/block/$p/partition)
  echo $disk > /pc/disk; esp=$disk; case $disk in *[0-9]) esp=${disk}p;; esac; echo ${esp}1 > /pc/esp
fi
# every other disk (the PC's own) is read-only for as long as this system runs
for s in /sys/block/*; do
  x=${s##*/}; [ -e $s/device ] && [ "$x" != "$disk" ] || continue
  for q in $x $($b ls $s | $b grep "^$x"); do $b blockdev --setro /dev/$q 2>/dev/null; done
  say "disk $x is not the boot stick: read-only"
done
if [ -n "$d" ]; then
  # grow to the end of the stick: the partition (GPT backup header moved there first), then the file system
  end=$(( $($b cat /sys/class/block/$p/start) + $($b cat /sys/class/block/$p/size) )); all=$($b cat /sys/class/block/$disk/size)
  if [ $((all - end)) -gt 65536 ]; then
    say "first start: growing $d from $((end / 2048)) to about $((all / 2048)) MiB"
    t sfdisk --no-reread --no-tell-kernel -f --relocate gpt-bak-std /dev/$disk >/dev/kmsg 2>&1
    echo ',+' | t sfdisk --no-reread --no-tell-kernel -f -N $num /dev/$disk >/dev/kmsg 2>&1
    t partx -u /dev/$disk >/dev/kmsg 2>&1
  fi
  t e2fsck -p $d >/dev/kmsg 2>&1; rc=$?; [ $rc -le 1 ] || say "e2fsck of $d: $rc"
  t resize2fs $d >/dev/kmsg 2>&1   # a no-op when the file system already fills the partition
  # under this name: at shutdown android_reboot waits for the read-only remount only of /dev/block/* file systems
  $b mkdir -p /dev/block; $b ln -s ../$p /dev/block/$p; d=/dev/block/$p
  if $b mount -t ext4 -o nosuid,nodev,noatime $d /data; then say "/data is $d"; else say "$d does not mount: /data is in RAM"; fi
else
  say "no data partition PARTUUID=$id: /data is in RAM and lost at power off"
fi
# init reads persistent properties from here; the "SD card" lives on the stick too
$b mkdir -p -m 0700 /data/property
$b mkdir -p /data/media; $b chmod 0777 /data/media; $b mount -o bind /data/media /storage/sdcard0

# a GPU with a Mesa driver draws itself; everything else renders in software into its buffers (the image's default)
gl=soft
for s in /sys/class/drm/card*/device/driver; do
  k=$($b basename $($b readlink -f $s 2>/dev/null) 2>/dev/null)   # only drivers this Mesa was built for
  # and only with its firmware in the image: without it a new Intel GPU shows pictures but cannot draw
  [ -z "$k" ] || [ ! -d /lib/firmware/$k ] || ! $b grep -q "^ro\.jbr\.mesa\.gpu=.*$k" /system/build.prop || gl=hw
done
case $($b cat /proc/cmdline) in *jbr.gl=soft*) gl=soft;; *jbr.gl=hw*) gl=hw;; esac
[ $gl = soft ] || $b sed -i '/^mesa\.gallium\.driver=/d; /^mesa\.libgl\.always\.software=/d; /^mesa\.android\.no\.kms\.swrast=/d' /system/build.prop
say "GL: $gl"
$b umount /sys; $b umount /proc; $b umount /dev
exec /init.android
