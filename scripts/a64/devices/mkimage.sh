#!/bin/sh
# Host script: the graphics ROM initramfs -> per device rootfs.cpio.gz (whole system, RAM only) and stage1.cpio.gz (busybox
# + adbd that take the system over USB). Nothing in either mounts or writes a storage device.
# usage: scripts/a64/devices/mkimage.sh pi5|j7|ginkgo ...    BASE=/work/p16/gfx/out/initrd-rom.gz (volume jbr-a64), made by
#   BASE=/work/p16/gfx/rom-out OUT=/work/p16/gfx/out GFX_DRIVER=llvmpipe scripts/a64/gfx/image.sh
# j7 also: JBR_RELEASE=rNNN, and its own configuration from devices/j7-config (APKS=: the overlaid APKs in the volume).
# DEVDIR=: another folder than artifacts/devices/DEV for the inputs (mali, bt, ...) and the output (one device a call).
set -e
R=$(cd "$(dirname "$0")/../../.." && pwd)
for dev in "$@"; do
  case $dev in pi5) dpi=120;; j7) dpi=320;; ginkgo) dpi=440;; *) echo "pi5|j7|ginkgo"; exit 2;; esac   # pi5 at 120: 640 dp wide, so Back/Home/Recents sit at the bottom
  O=${DEVDIR:-$R/artifacts/devices/$dev}; mkdir -p "$O"
  docker run --rm --name jbrdev-tool --platform linux/arm64 --ulimit core=0 --network none -v "$R/scripts/a64/devices:/s:ro" \
    -v "$O:/o" jbr-a64-devtools sh -ec 'gcc -static -Os -s -Wall -o /o/jbrtool /s/jbrtool.c; gcc -static -Os -s -Wall -o /o/debuggerd /s/crashd.c'
  docker run --rm -i --name jbrdev-image-$dev --platform linux/arm64 --ulimit core=0 -v jbr-a64:/work:ro \
    -v "$R/scripts/a64/devices/rootfs:/s:ro" -v "$O:/o" -v "$O/mali:/mali:ro" -v "$O/wifi:/wifi:ro" -v "$O/audio:/audio:ro" -v "$O/net:/net:ro" -v "$O/bt:/bt:ro" \
    -v "$R/scripts/a64/devices/j7-config:/c:ro" -v "$R/aosp-art/vendor/jbr/fonts:/fonts:ro" -v "$R/aosp-art/frameworks/native/data/etc:/feat:ro" -e JBR_RELEASE="$JBR_RELEASE" -e APKS="${APKS:-/work/apps/j7/apks}" \
    -e DPI=$dpi -e CONF="$CONF" -e DEV=$dev -e BASE="${BASE:-/work/p16/gfx/out/initrd-rom.gz}" jbr-a64-gfx sh -es <<'IN'
T=$(mktemp -d); chmod 755 $T; cd $T
zcat $BASE | cpio -idm --quiet
cp /s/say.sh /s/gadget.sh /s/devsetup.sh /s/test.sh .
mkdir -p config
cp /o/jbrtool sbin/jbrtool
printf 'device=%s\nserial=unimalade-%s\n' $DEV $DEV >jbr.conf
for kv in $CONF; do echo $kv; done >>jbr.conf   # e.g. CONF="proof=1 wait=60"
# the J7's GPU (scripts/a64/devices/mali/build.sh; libgui, libEGL and libsurfaceflinger built with patches/gfx-mali.patch):
# the newer linker loads the library; devsetup.sh binds egl.cfg and the gralloc over the software ones
if [ -f /mali/libGLES_mali.so ]; then
  cp /mali/linker64 system/bin/linker64
  cp /mali/libnativewindow.so /mali/libgui.so /mali/libEGL.so /mali/libsurfaceflinger.so system/lib/
  cp /mali/libGLES_mali.so system/lib/egl/; chmod 644 system/lib/*.so system/lib/egl/*
  mkdir -p system/mali; cp /mali/gralloc.exynos7870.so system/mali/gralloc.so; echo "0 1 mali" >system/mali/egl.cfg
  chmod 644 system/mali/*; chmod 755 system/bin/linker64
fi
# the J7's sound: the PC's tinyalsa HAL (module audio.primary.jbrqemu of rom/tree/jbr-a64/audio, copied to
# artifacts/devices/j7/audio; NOT the module audio.primary.default, that is AOSP's silent stub) with the
# codec's route from a file instead of "everything on at 80 %"
if [ $DEV = j7 ] && [ -f /audio/audio.primary.jbrqemu.so ]; then
  cp /audio/audio.primary.jbrqemu.so system/lib/hw/audio.primary.default.so; cp /s/j7-audio.route system/etc/jbr-audio.route
  chmod 644 system/lib/hw/audio.primary.default.so system/etc/jbr-audio.route
  sed -i '/^ro\.jbr\.audio\./d' system/build.prop   # the base says pcm=none, and the first line wins
  printf 'ro.jbr.audio.pcm=0,0\nro.jbr.audio.rate=48000\n' >>system/build.prop
fi
# Bluetooth: bluedroid and Broadcom libbt for arm64 (rom/inner-build.sh with A64_BT=j7), the Bluetooth app of the 32-bit
# build, the firmware of the chip (.hcd, git-ignored). ro.jbr.bluetooth=1: an image with ro.kernel.qemu=1 (the VM
# base) starts the service only with it.
# shortcut: a base built before that SystemServer change needs bt/services.jar; delete it after the next framework build
# (and take the services.jar line of bootimg/jars.sha256 again; it is no part of the boot image)
if [ -f /bt/bluetooth.default.so ]; then
  cp /bt/bluetooth.default.so system/lib/hw/; cp /bt/libbt-hci.so /bt/libbt-utils.so /bt/libbt-vendor.so /bt/libbluetooth_jni.so /bt/libpower.so system/lib/
  cp /bt/Bluetooth.apk system/app/; cp /bt/android.hardware.bluetooth.xml system/etc/permissions/
  # libbt looks for files that start with the name the chip reports (4343A0), the project's files start with "bcm"
  mkdir -p vendor/firmware etc; for f in /bt/*.hcd; do n=${f##*/}; cp $f vendor/firmware/${n#bcm}; done; ln -sfn ../system/etc/bluetooth etc/bluetooth
  chmod 755 vendor vendor/firmware; chmod 644 vendor/firmware/* system/lib/hw/bluetooth.default.so system/lib/libbt-*.so system/lib/libbluetooth_jni.so system/lib/libpower.so system/app/Bluetooth.apk system/etc/permissions/android.hardware.bluetooth.xml
  echo ro.jbr.bluetooth=1 >>system/build.prop
  [ ! -f /bt/services.jar ] || cp /bt/services.jar system/framework/services.jar
fi
# native crashes leave /data/tombstones (crashd.c: 4.2.2's debuggerd has no arm64 backtrace)
cp /o/debuggerd system/bin/debuggerd; chmod 755 system/bin/debuggerd
printf '\nservice debuggerd /system/bin/debuggerd\n    class core\n' >>init.rc
# shortcut: libraries and apps rebuilt after the base image (artifacts/devices/DEV/fixlib) until the next base build; delete them then
for f in /o/fixlib/*.so; do [ ! -f $f ] || { cp $f system/lib/; chmod 644 system/lib/${f##*/}; }; done
for f in /o/fixlib/*.apk; do [ ! -f $f ] || { cp $f system/app/; chmod 644 system/app/${f##*/}; }; done
if [ -f /o/fixlib/bin/keystore ]; then
  cp /o/fixlib/bin/keystore system/bin/; mkdir -p system/lib/hw; cp /o/fixlib/hw/*.so system/lib/hw/; chmod 755 system/bin/keystore; chmod 644 system/lib/hw/keystore.default.so
fi
for f in /o/fixlib/framework/*.jar; do [ ! -f $f ] || cp $f system/framework/; done   # then delete BOOTIMG and compile it again
[ ! -d /o/fixlib/soundfx ] || { mkdir -p system/lib/soundfx; cp /o/fixlib/soundfx/*.so system/lib/soundfx/; chmod 755 system/lib/soundfx; chmod 644 system/lib/soundfx/*; }
# a base built before rom/image/framework.rc had the key store
grep -q '^service keystore' init.rc || [ ! -f system/bin/keystore ] || printf '\non init\n    mkdir /data/misc/keystore 0700 keystore keystore\n\nservice keystore /system/bin/keystore /data/misc/keystore\n    class core\n    user keystore\n    group keystore drmrpc\n    socket keystore stream 666\n' >>init.rc
# no disk: /data lives in RAM; SurfaceFlinger and adbd wait for devsetup.sh and gadget.sh
sed -i -e 's|^    mount ext4 /dev/block/vda .*|    mount tmpfs tmpfs /data nosuid nodev|' \
  -e 's|^service surfaceflinger /system/bin/surfaceflinger$|&\n    disabled|' -e 's|^service adbd /sbin/adbd$|&\n    disabled|' init.rc
cat >>init.rc <<'RC'

service devsetup /sbin/busybox sh /devsetup.sh
    class core
    oneshot

service usbgadget /sbin/busybox sh /gadget.sh
    class core
RC
! grep -q '/dev/block' init.rc
[ $(grep -c '^    disabled' init.rc) = 2 ]
# netd's firewall and data counting (iptables, ip6tables) and NSD's daemon (mdnsd, started by netd), from the apps tree
if [ -f /net/iptables ]; then
  cp /net/iptables /net/ip6tables /net/mdnsd system/bin/; chmod 755 system/bin/iptables system/bin/ip6tables system/bin/mdnsd
  printf '\nservice mdnsd /system/bin/mdnsd\n    class core\n    user mdnsr\n    group inet net_raw\n    socket mdnsd stream 0660 mdnsr inet\n    disabled\n    oneshot\n' >>init.rc
fi
# 2 GB at 320 dpi: the base (qemu_arm, 64m) is for a 160 dpi VM, and apps ran out of Java heap (bitmaps live there)
[ $DEV != j7 ] || sed -i 's/^dalvik.vm.heapgrowthlimit=.*/dalvik.vm.heapgrowthlimit=128m/' system/build.prop
# the J7's Wi-Fi: Samsung's firmware (git-ignored, artifacts/devices/j7/wifi), netd (without iptables: no firewall), and
# the services the 4.2.2 framework starts by name
if [ -f /wifi/nvram.txt_3s ]; then
  mkdir -p vendor/etc/wifi system/etc/wifi   # the driver asks for /vendor/etc/wifi/NAME_3s
  for s in "" _3s; do cp /wifi/bcmdhd_sta.bin$s /wifi/nvram.txt$s vendor/etc/wifi/; done
  cp /wifi/wpa_supplicant /wifi/wpa_cli system/bin/; chmod 755 system/bin/wpa_*
  printf 'ctrl_interface=wlan0\nupdate_config=1\n' >system/etc/wifi/wpa_supplicant.conf
  chmod 755 vendor vendor/etc vendor/etc/wifi; chmod 644 vendor/etc/wifi/* system/etc/wifi/*
  sed -i '/^system_init.startnetd=/d' system/build.prop
  echo wifi.interface=wlan0 >>system/build.prop
  cat >>init.rc <<'RC'

service netd /system/bin/netd
    class core
    socket netd stream 0660 root system
    socket dnsproxyd stream 0660 root inet
    socket mdns stream 0660 root system

service wpa_supplicant /system/bin/wpa_supplicant -iwlan0 -Dnl80211 -c/data/misc/wifi/wpa_supplicant.conf
    socket wpa_wlan0 dgram 660 wifi wifi
    disabled
    oneshot

service dhcpcd_wlan0 /system/bin/dhcpcd -aABDKL
    disabled
    oneshot
RC
fi
sed -i '/^service m2test /,/^$/{/^    console$/d}' init.rc
sed -i -e "s/^ro.sf.lcd_density=.*/ro.sf.lcd_density=$DPI/" -e '/^service.adb.tcp.port=/d' default.prop
sed -i '/^mesa.android.no.kms.swrast=/d' system/build.prop
if [ $DEV = j7 ]; then
  # Back and Recents (sec_touchkey) beside Home. No Menu key among them: holding Recents is Menu. Key lights:
  # lights.jbrj7 (rom/tree). The properties are in j7-config/.
  cp /s/j7-touchkey.kl system/usr/keylayout/sec_touchkey.kl; chmod 644 system/usr/keylayout/sec_touchkey.kl
  for f in accelerometer proximity; do cp /feat/android.hardware.sensor.$f.xml system/etc/permissions/; chmod 644 system/etc/permissions/android.hardware.sensor.$f.xml; done
  [ ! -f system/lib/hw/lights.jbrj7.so ] || { mv system/lib/hw/lights.jbrj7.so system/lib/hw/lights.default.so; chmod 644 system/lib/hw/lights.default.so; }
  # powered off with the cable in, S-Boot starts us in charger mode (lpcharge=1); without this init does nothing there
  cp /s/charger.sh .
  printf '\non charger\n    class_start charger\n\nservice charger /sbin/busybox sh /charger.sh\n    class charger\n    oneshot\n' >>init.rc
else
  echo qemu.hw.mainkeys=0 >>system/build.prop
fi
[ $DEV != j7 ] || . /c/config.sh
chmod 755 *.sh
find . | cpio -o -H newc -R 0:0 --quiet | gzip -9 >/o/rootfs.cpio.gz
# stage 1
S=$(mktemp -d); chmod 755 $S; mkdir -p $S/sbin $S/system/bin $S/proc $S/sys $S/dev $S/tmp $S/config $S/newroot
cp sbin/busybox sbin/adbd sbin/jbrtool $S/sbin/; ln -s busybox $S/sbin/sh; ln -s ../../sbin/busybox $S/system/bin/sh
cp /s/say.sh /s/gadget.sh /s/exp.sh /s/devsetup.sh jbr.conf $S/; cp /s/stage1.sh $S/init; chmod 755 $S/init $S/*.sh
cd $S; find . | cpio -o -H newc -R 0:0 --quiet | gzip -9 >/o/stage1.cpio.gz
ls -l /o/rootfs.cpio.gz /o/stage1.cpio.gz
IN
done
