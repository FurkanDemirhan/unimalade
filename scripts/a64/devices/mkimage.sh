#!/bin/sh
# Host script: the graphics ROM initramfs -> per device rootfs.cpio.gz (whole system, RAM only) and stage1.cpio.gz (busybox
# + adbd that take the system over USB). Nothing in either mounts or writes a storage device.
# usage: scripts/a64/devices/mkimage.sh pi5|j7|ginkgo ...    BASE=/work/p16/gfx/out/initrd-rom.gz (volume jbr-a64), made by
#   BASE=/work/p16/gfx/rom-out OUT=/work/p16/gfx/out GFX_DRIVER=llvmpipe scripts/a64/gfx/image.sh
set -e
R=$(cd "$(dirname "$0")/../../.." && pwd)
for dev in "$@"; do
  case $dev in pi5) dpi=120;; j7) dpi=320;; ginkgo) dpi=440;; *) echo "pi5|j7|ginkgo"; exit 2;; esac   # pi5 at 120: 640 dp wide, so Back/Home/Recents sit at the bottom
  mkdir -p "$R/artifacts/devices/$dev"
  docker run --rm --name jbrdev-tool --platform linux/arm64 --ulimit core=0 --network none -v "$R/scripts/a64/devices:/s:ro" \
    -v "$R/artifacts/devices/$dev:/o" jbr-a64-devtools gcc -static -Os -s -Wall -o /o/jbrtool /s/jbrtool.c
  docker run --rm -i --name jbrdev-image-$dev --platform linux/arm64 --ulimit core=0 -v jbr-a64:/work:ro \
    -v "$R/scripts/a64/devices/rootfs:/s:ro" -v "$R/artifacts/devices/$dev:/o" \
    -e DPI=$dpi -e CONF="$CONF" -e DEV=$dev -e BASE="${BASE:-/work/p16/gfx/out/initrd-rom.gz}" jbr-a64-gfx sh -es <<'IN'
T=$(mktemp -d); chmod 755 $T; cd $T
zcat $BASE | cpio -idm --quiet
cp /s/say.sh /s/gadget.sh /s/devsetup.sh /s/test.sh .
mkdir -p config
cp /o/jbrtool sbin/jbrtool
printf 'device=%s\nserial=unimalade-%s\n' $DEV $DEV >jbr.conf
for kv in $CONF; do echo $kv; done >>jbr.conf   # e.g. CONF="proof=1 wait=60"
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
sed -i '/^service m2test /,/^$/{/^    console$/d}' init.rc
sed -i -e "s/^ro.sf.lcd_density=.*/ro.sf.lcd_density=$DPI/" -e '/^service.adb.tcp.port=/d' default.prop
sed -i '/^mesa.android.no.kms.swrast=/d' system/build.prop
echo qemu.hw.mainkeys=0 >>system/build.prop
chmod 755 *.sh
find . | cpio -o -H newc -R 0:0 --quiet | gzip -9 >/o/rootfs.cpio.gz
# stage 1
S=$(mktemp -d); chmod 755 $S; mkdir -p $S/sbin $S/system/bin $S/proc $S/sys $S/dev $S/tmp $S/config $S/newroot
cp sbin/busybox sbin/adbd sbin/jbrtool $S/sbin/; ln -s busybox $S/sbin/sh; ln -s ../../sbin/busybox $S/system/bin/sh
cp /s/say.sh /s/gadget.sh jbr.conf $S/; cp /s/stage1.sh $S/init; chmod 755 $S/init $S/*.sh
cd $S; find . | cpio -o -H newc -R 0:0 --quiet | gzip -9 >/o/stage1.cpio.gz
ls -l /o/rootfs.cpio.gz /o/stage1.cpio.gz
IN
done
