#!/bin/sh
# Host script: the directories for `rpiboot -d` (Pi 5 from RAM, no card) -> artifacts/devices/pi5/rpiboot[-soft|-safe]/.
# In each: bootfiles.bin (Raspberry Pi's, from github.com/raspberrypi/usbboot firmware/, the only firmware file), config.txt
# (boot_ramdisk=1) and boot.img (FAT32: kernel, device trees, overlays, initramfs). Unsigned: a Pi without secure boot.
#   rpiboot       V3D if it comes up, else software drawing     rpiboot-soft  vc4 display, software drawing
#   rpiboot-safe  no vc4/v3d at all: the firmware's framebuffer, software drawing
# Needs pi-kernel.sh, mkimage.sh pi5 and the usbboot clone in artifacts/devices/src. MODE=640x480 (or 720x480).
set -e
R=$(cd "$(dirname "$0")/../../.." && pwd)
exec docker run --rm -i --name jbrdev-pi5boot --platform linux/arm64 --ulimit core=0 --network none -e MODE="${MODE:-640x480}" \
  -v "$R/artifacts/devices/pi5:/o" -v "$R/artifacts/devices/src/usbboot/firmware/bootfiles.bin:/bootfiles.bin:ro" jbr-a64-devtools sh -es <<'IN'
W=$(mktemp -d); cd $W; export MTOOLS_SKIP_CHECK=1
for v in default soft safe; do
  D=/o/rpiboot; gfx=auto; [ $v = default ] || D=$D-$v; [ $v = default ] || gfx=soft
  mkdir -p $D; cp /bootfiles.bin $D/
  printf '# rpiboot: the whole boot file system is boot.img, loaded into RAM\nboot_ramdisk=1\nuart_2ndstage=1\nenable_rp1_uart=1\n' >$D/config.txt
  {
    cat <<C
[all]
arm_64bit=1
kernel=kernel_2712.img
initramfs initrd.gz followkernel
# serial console on GPIO 14/15 (pins 8/10), 115200
enable_uart=1
dtparam=uart0_console
uart_2ndstage=1
enable_rp1_uart=1
disable_overscan=1
disable_fw_kms_setup=1
# the USB-C port is the adb cable
dtoverlay=dwc2,dr_mode=peripheral
# power comes from the computer's USB port: not the full 2.4 GHz
arm_freq=1500
C
    if [ $v = safe ]; then printf 'framebuffer_width=%s\nframebuffer_height=%s\nframebuffer_depth=32\nmax_framebuffers=1\n' ${MODE%x*} ${MODE#*x}
    else printf 'max_framebuffers=2\ndtoverlay=vc4-kms-v3d,cma-256\n'; fi
  } >config.txt
  echo "console=tty1 console=serial0,115200 video=HDMI-A-1:${MODE}@60D video=HDMI-A-2:${MODE}@60D loglevel=7 panic=0 androidboot.hardware=unimalade androidboot.console=ttyAMA0 androidboot.jbr.device=pi5 androidboot.jbr.serial=unimalade-pi5 androidboot.jbr.mode=$MODE androidboot.jbr.gfx=$gfx" >cmdline.txt
  rm -f boot.img; truncate -s 160M boot.img; mkfs.vfat -F 32 -n UNIMALADE boot.img >/dev/null
  mcopy -i boot.img config.txt cmdline.txt ::/
  mcopy -i boot.img /o/kernel/Image ::/kernel_2712.img
  mcopy -i boot.img /o/rootfs.cpio.gz ::/initrd.gz
  mcopy -i boot.img /o/kernel/dtb/bcm2712*.dtb ::/
  mcopy -i boot.img -s /o/kernel/overlays ::/
  cp boot.img $D/boot.img; cp config.txt $D/inside-boot.img-config.txt; cp cmdline.txt $D/inside-boot.img-cmdline.txt
  [ $(stat -c %s $D/boot.img) -le 188743680 ]   # the documented limit: 180 MB
  echo "== $D"; mdir -i $D/boot.img ::/ | tail -3
done
ls -l /o/rpiboot
IN
