#!/bin/sh
# Host script: Redmi Note 8 images for `fastboot boot` (nothing written) -> artifacts/devices/ginkgo/unimalade-ginkgo.img
# (stage 1, the system follows over USB) and -full.img (everything). Needs scripts/a64/build-kernel74.sh PHONES=1 and
# mkimage.sh ginkgo; mkbootimg clone as for j7-boot.sh. Header v0, DT appended to Image.gz, offsets of the stock port.
set -e
R=$(cd "$(dirname "$0")/../../.." && pwd); A=$R/artifacts/scratch/a64/out
exec docker run --rm -i --name jbrdev-ginkgoboot --platform linux/arm64 --ulimit core=0 --network none \
  -v "$R/artifacts/devices/src:/src:ro" -v "$A:/k:ro" -v "$R/artifacts/devices/ginkgo:/o" jbr-a64-devtools sh -es <<'IN'
W=$(mktemp -d); cp -r /src/mkbootimg $W/; cd $W; gcc -O2 -w -I mkbootimg -o mkbootimg/mkbootimg mkbootimg/mkbootimg.c mkbootimg/libmincrypt/*.c
dtb=ginkgo.dtb; cp /k/dtbs74/sm6125-xiaomi-ginkgo.dtb $dtb; truncate -s +4096 $dtb
dwc=$(for n in $(fdtget -l $dtb /soc@0/usb@4ef8800); do echo $n; done | grep '^usb@' | head -n 1); [ -n "$dwc" ]
# peripheral only: no Type-C driver needed to decide the direction
fdtput -t s $dtb /soc@0/usb@4ef8800/$dwc dr_mode peripheral
fdtput -d $dtb /soc@0/usb@4ef8800/$dwc usb-role-switch 2>/dev/null || true
fdtput -t s $dtb /chosen bootargs "console=tty0 loglevel=7 panic=0 clk_ignore_unused pd_ignore_unused androidboot.hardware=unimalade androidboot.jbr.device=ginkgo androidboot.jbr.serial=unimalade-ginkgo androidboot.jbr.gfx=soft"
gzip -9 -c /k/Image-7.4-multi >k.gz; cat k.gz $dtb >k.gz-dtb
for v in stage1: rootfs:-full; do
  ./mkbootimg/mkbootimg --kernel k.gz-dtb --ramdisk /o/${v%:*}.cpio.gz --base 0x0 --kernel_offset 0x00008000 \
    --ramdisk_offset 0x01000000 --tags_offset 0x00000100 --pagesize 4096 -o /o/unimalade-ginkgo${v#*:}.img
done
# the same with the device tree in the header's own field (stock ginkgo images are header v2), in case ABL ignores the appended one
./mkbootimg/mkbootimg --header_version 2 --kernel k.gz --dtb $dtb --ramdisk /o/stage1.cpio.gz --base 0x0 --kernel_offset 0x00008000 \
  --ramdisk_offset 0x01000000 --tags_offset 0x00000100 --dtb_offset 0x01f00000 --pagesize 4096 -o /o/unimalade-ginkgo-v2.img
cp $dtb /o/kernel.dtb; ls -l /o/*.img
IN
