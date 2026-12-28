#!/sbin/sh
# adb over the USB cable: configfs gadget + FunctionFS for the image's adbd (4.2.2, legacy descriptors).
# usage: gadget.sh [stage1]    init service on the device image; stage1 starts it itself
. /say.sh
b=/sbin/busybox
export PATH=/sbin:/system/bin
serial=$(arg serial); G=/config/usb_gadget/g1; A=/sys/class/android_usb/android0
if [ -d $A ]; then   # Samsung's and other Android 3.x/4.x kernels: the legacy gadget, adbd's /dev/android_adb
  echo 0 >$A/enable; echo 18d1 >$A/idVendor; echo 4ee7 >$A/idProduct
  # printf: Samsung's android.c keeps the newline of echo, and adb then lists a serial that no -s can name
  $b printf %s "${serial:-unimalade}" >$A/iSerial; $b printf Unimalade >$A/iManufacturer; $b printf Unimalade >$A/iProduct
  echo adb >$A/functions; echo 1 >$A/enable
  [ "$1" != stage1 ] || $b chmod 666 /dev/android_adb /dev/android_adb_enable   # no ueventd yet, adbd runs as shell
  if [ "$1" = stage1 ]; then /sbin/adbd & else setprop ctl.start adbd; fi
  say "adb over USB (android_usb gadget), serial ${serial:-unimalade}"
  [ "$1" = stage1 ] && exit 0
  while true; do $b sleep 3600; done
fi
$b mkdir -p /config; $b grep -q " /config " /proc/mounts || $b mount -t configfs none /config
if [ ! -d $G ]; then
  $b mkdir -p $G/strings/0x409 $G/configs/c.1/strings/0x409 $G/functions/ffs.adb
  echo 0x18d1 >$G/idVendor; echo 0x4ee7 >$G/idProduct
  echo high-speed >$G/max_speed   # adbd 4.2.2 has no SuperSpeed descriptors
  echo ${serial:-unimalade} >$G/strings/0x409/serialnumber
  echo Unimalade >$G/strings/0x409/manufacturer; echo Unimalade >$G/strings/0x409/product
  echo adb >$G/configs/c.1/strings/0x409/configuration
  $b ln -s $G/functions/ffs.adb $G/configs/c.1/f1
fi
$b mkdir -p /dev/usb-ffs/adb; $b mount -t functionfs -o uid=2000,gid=2000 adb /dev/usb-ffs/adb || say "functionfs mount failed"
if [ "$1" = stage1 ]; then /sbin/adbd & else setprop ctl.start adbd; fi
# the kernel unbinds the gadget every time adbd closes ep0 (cable pulled): bind it again
loop() {
  n=0
  while true; do
    if [ -e /dev/usb-ffs/adb/ep1 ] && [ -z "$($b cat $G/UDC)" ]; then
      udc=$($b ls /sys/class/udc | $b head -n 1)
      [ -n "$udc" ] && echo $udc >$G/UDC 2>/dev/null && say "adb over USB ready ($udc), serial ${serial:-unimalade}"
    fi
    n=$((n+1)); [ $n != 20 ] || [ -n "$($b ls /sys/class/udc)" ] || say "no USB device controller: no adb over the cable"
    $b sleep 1
  done
}
if [ "$1" = stage1 ]; then loop & echo $! >/tmp/gadget.pid; else loop; fi
