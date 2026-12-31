#!/sbin/sh
# First stage of a two-stage start (the whole system does not fit the phone's 32/38 MB boot partitions): USB gadget + adbd,
# wait for the host to push the system, unpack it into RAM and hand over. Host: push FILE /tmp/rootfs.gz, shell 'echo >/tmp/go'.
export PATH=/sbin
b=/sbin/busybox
$b mount -t proc proc /proc; $b mount -t sysfs sysfs /sys; $b mount -t devtmpfs devtmpfs /dev; $b mount -t tmpfs tmpfs /tmp
$b mkdir -p /dev/pts; $b mount -t devpts devpts /dev/pts; $b chmod 1777 /tmp   # adb shell needs devpts
. /say.sh
echo 5 >/proc/sys/kernel/panic   # a panic restarts, and the next start ends in recovery unless the host is there
# The way back without keys (static, so nothing below can block it): TWRP unless the host said it is there (/tmp/host)
# within wait=90 s, at once on /tmp/recovery, and in any case when no system came within 15 minutes. proof=1: after wait, always.
w=$(arg wait); keep=/tmp/host; [ -z "$(arg proof)" ] || keep=-
$b mkdir -p /cache
/sbin/jbrtool guard ${w:-90} $keep /tmp/recovery /cache/stage1.log &
/sbin/jbrtool guard 900 - - &
part() {   # part NAME: the device node of the partition with that name (QEMU's 3.18 names none: androidboot.jbr.part_NAME)
  v=$(arg part_$1); [ -z "$v" ] || { echo $v; return; }
  for u in /sys/class/block/*/uevent; do
    $b grep -qx PARTNAME=$1 $u 2>/dev/null && { d=${u%/uevent}; echo /dev/${d##*/}; return; }
  done
}
stored=
packed=/sysimg/unimalade/rootfs.cpio.gz
if [ "$(arg device)" = j7 ]; then
  /sbin/jbrtool dog 30 &   # the hardware watchdog: a kernel hang resets the phone (docs/spikes/DEVICES-MAINLINE.md)
  n=0; while [ -z "$(part CACHE)" ] && [ $n -lt 10 ]; do $b sleep 1; n=$((n+1)); done   # mainline finds the eMMC late
  # the log of this start stays on CACHE (TWRP: /cache/stage1.log)
  if [ -n "$(part CACHE)" ] && $b mount -t ext4 -o noatime $(part CACHE) /cache; then
    [ ! -f /cache/stage1.log ] || $b mv /cache/stage1.log /cache/stage1.prev.log
    say "log on CACHE"
  fi
  # The mark says "a start is under way"; test.sh removes it at home. Still there: the last start hung (the watchdog
  # reset the board) or was cut off, so back to TWRP, once. Without this a system that hangs the kernel loops for ever.
  if [ -f /cache/unimalade-starting ]; then
    $b rm /cache/unimalade-starting; say "the last start did not reach home"; /sbin/jbrtool recovery
  fi
  : >/cache/unimalade-starting; $b sync
  # a system kept on SYSTEM (start.sh j7 install), for starts without a host
  $b mkdir -p /sysimg
  [ -z "$(part SYSTEM)" ] || $b mount -t ext4 -o ro $(part SYSTEM) /sysimg 2>/dev/null
  # the tree itself on SYSTEM (mkext4.sh) runs from there; else the packed file on it is unpacked into RAM
  if [ -n "$(arg proof)" ]; then :
  elif [ -x /sysimg/init ]; then stored=tree
  elif [ -f /sysimg/unimalade/rootfs.cpio.gz ]; then stored=$packed; fi
fi
say "stage 1: kernel $($b uname -r); waiting for the system over adb"
# mainline on the J7: s2mu005-state closes the micro-USB switch (0x3d); usbsw does it if that driver is not there.
# Keep the chip's registers and the kernel log on CACHE
case $(arg device)/$($b uname -r) in j7/3.*) ;; j7/*)
  # the micro-USB switch is open there: connect D+/D- to the SoC, as 3.18's driver does, before the gadget starts
  for d in /dev/i2c-*; do u=$(/sbin/jbrtool usbsw $d) && { say "$u"; break; }; [ -z "$u" ] || say "$u"; done
  if [ -d /cache ] && $b grep -q " /cache " /proc/mounts; then
    for d in /dev/i2c-*; do [ ! -e $d ] || { echo "== $d"; /sbin/jbrtool i2c $d 0x3d; }; done >/cache/muic-regs.txt 2>&1
    $b dmesg >/cache/stage1-dmesg.log; $b sync
  fi;;
esac
case $($b uname -r) in 3.*)   # panel and backlight on, without the colour bars of the first tests
  if [ -e /dev/fb0 ]; then /sbin/jbrtool fb /dev/fb0 on & fi;;
esac
if [ -n "$(arg test)" ]; then   # QEMU without a USB controller: adbd listens on TCP
  $b ifconfig eth0 10.0.2.15 netmask 255.255.255.0 up; /sbin/adbd &
else
  /sbin/sh /gadget.sh stage1
fi
src=/tmp/rootfs.gz
while [ ! -f /tmp/go ]; do
  # USB is up at about 13 s on the J7; a host answers at once (/tmp/host) and then sends its own system
  # a stored system starts at once; "androidboot.jbr.wait=1": a host may send its own first
  if [ -n "$stored" ] && [ ! -f /tmp/host ] && { [ -z "$(arg wait)" ] || [ $($b cut -d. -f1 /proc/uptime) -ge 30 ]; }; then src=$stored; say "no host: the stored system"; break; fi
  $b sleep 1
done
$b mkdir -p /newroot; $b mount -t tmpfs -o size=75% tmpfs /newroot
unpack() { say "unpacking"; (cd /newroot && $b zcat $src | $b cpio -idm 2>/dev/null); }
tree() {   # /system stays on SYSTEM (read-only); the little rest is copied, init writes beside it
  for f in /sysimg/*; do case $f in */system|*/data|*/unimalade|*/lost+found) ;; *) $b cp -a $f /newroot/ || return 1;; esac; done
  $b mkdir -p /newroot/system /newroot/data && $b mount -o bind /sysimg/system /newroot/system && [ -x /newroot/system/bin/app_process ]
}
if [ $src != tree ]; then unpack
elif tree; then say "the system runs from SYSTEM"
else say "the tree on SYSTEM is not usable"; $b umount /newroot/system 2>/dev/null; src=$packed; unpack
fi
if [ ! -x /newroot/init ]; then say "the file is not the system image"; [ $src = /tmp/rootfs.gz ] || /sbin/jbrtool recovery; $b rm /tmp/go; $b rm -f /cache/unimalade-starting; $b umount /newroot; $b killall jbrtool; exec /sbin/sh /init; fi
# the stored system keeps /data on USERDATA; a pushed one stays in RAM
if [ $src != /tmp/rootfs.gz ] && [ -n "$(part USERDATA)" ] && $b mount -t ext4 -o noatime,nosuid,nodev $(part USERDATA) /newroot/data; then
  $b sed -i '/^    mount tmpfs tmpfs \/data /d' /newroot/init.rc; say "/data on USERDATA"
  $b mkdir -p -m 700 /newroot/data/property   # init reads the saved persist.* properties from it, before init.rc's mkdir lines
fi
# mainline on the J7: this image's devsetup.sh (display and backlight) over the one of the system on SYSTEM
case $(arg device)/$($b uname -r) in j7/3.*) ;; j7/*) $b cp /devsetup.sh /newroot/;; esac
[ ! -d /sound ] || $b cp -a /sound /newroot/   # mainline: the sound modules (devsetup.sh), in a test also the tone
# a test start: the open questions (exp.sh) before the logs are saved
if [ -n "$(arg exp)" ]; then
  $b cp /exp.sh /newroot/
  $b sed -i 's/\$b sleep 30; keep_logs/. \/exp.sh; keep_logs/' /newroot/test.sh
fi
$b umount /sysimg 2>/dev/null
# the watchdog's node comes at about 9 s; after the switch jbrtool dog could not open it any more
if [ "$(arg device)" = j7 ]; then
  n=0; while ! $b ls -l /proc/[0-9]*/fd 2>/dev/null | $b grep -q watchdog0 && [ $n -lt 12 ]; do $b sleep 1; n=$((n+1)); done
fi
$b sleep 1   # let adb shell finish
$b kill $($b cat /tmp/gadget.pid 2>/dev/null) 2>/dev/null   # its watcher would go on in the old root
$b killall adbd 2>/dev/null
[ -e /config/usb_gadget/g1/UDC ] && echo "" >/config/usb_gadget/g1/UDC 2>/dev/null
$b umount /dev/usb-ffs/adb 2>/dev/null
$b killall jbrtool 2>/dev/null
$b umount /cache 2>/dev/null
g=1200; [ -z "$(arg exp)" ] || g=720   # exp=1: a test start, back to TWRP in any case
/sbin/jbrtool guard $g - - &   # the system must reach home in 20 minutes (test.sh stops this)
$b umount -l /config /tmp /dev/pts /dev /sys /proc 2>/dev/null
exec $b switch_root /newroot /init
