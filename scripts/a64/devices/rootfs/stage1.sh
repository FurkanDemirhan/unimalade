#!/sbin/sh
# First stage of a two-stage start (the whole system does not fit the phone's 32/38 MB boot partitions): USB gadget + adbd,
# wait for the host to push the system, unpack it into RAM and hand over. Host: push FILE /tmp/rootfs.gz, shell 'echo >/tmp/go'.
export PATH=/sbin
b=/sbin/busybox
$b mount -t proc proc /proc; $b mount -t sysfs sysfs /sys; $b mount -t devtmpfs devtmpfs /dev; $b mount -t tmpfs tmpfs /tmp
$b mkdir -p /dev/pts; $b mount -t devpts devpts /dev/pts; $b chmod 1777 /tmp   # adb shell needs devpts
. /say.sh
say "stage 1: kernel $($b uname -r); waiting for the system over adb"
case $($b uname -r) in 3.*)   # no text console on these: a band of noise on the screen says "the ramdisk runs"
  [ ! -r /sys/class/graphics/fb0/dev ] || { $b mknod /dev/fb0 c $($b tr : ' ' </sys/class/graphics/fb0/dev) 2>/dev/null; $b dd if=/dev/urandom of=/dev/fb0 bs=65536 count=8 2>/dev/null; };;
esac
if [ -n "$(arg test)" ]; then   # QEMU without a USB controller: adbd listens on TCP
  $b ifconfig eth0 10.0.2.15 netmask 255.255.255.0 up; /sbin/adbd &
else
  /sbin/sh /gadget.sh stage1
fi
while [ ! -f /tmp/go ]; do $b sleep 1; done
say "unpacking"
$b mkdir -p /newroot; $b mount -t tmpfs -o size=75% tmpfs /newroot
(cd /newroot && $b zcat /tmp/rootfs.gz | $b cpio -idm 2>/dev/null)
if [ ! -x /newroot/init ]; then say "the pushed file is not the system image"; $b rm /tmp/go; $b umount /newroot; exec /sbin/sh /init; fi
$b sleep 1   # let adb shell finish
$b kill $($b cat /tmp/gadget.pid 2>/dev/null) 2>/dev/null   # its watcher would go on in the old root
$b killall adbd 2>/dev/null
[ -e /config/usb_gadget/g1/UDC ] && echo "" >/config/usb_gadget/g1/UDC 2>/dev/null
$b umount /dev/usb-ffs/adb 2>/dev/null
$b umount -l /config /tmp /dev/pts /dev /sys /proc 2>/dev/null
exec $b switch_root /newroot /init
