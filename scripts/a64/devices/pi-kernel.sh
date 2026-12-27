#!/bin/sh
# Host script: Raspberry Pi's kernel for the Pi 5 -> artifacts/devices/pi5/kernel/ (Image, dtbs, overlays, config, test modules).
# Source: https://github.com/raspberrypi/linux branch rpi-6.18.y, cloned into volume jbr-a64 /work/rpi/linux. J=jobs (4).
set -e
R=$(cd "$(dirname "$0")/../../.." && pwd); mkdir -p "$R/artifacts/devices/pi5/kernel"
exec docker run --rm -i --name jbrdev-pikernel --platform linux/arm64 --ulimit core=0 --cpus ${J:-4} -e J="${J:-4}" \
  -v jbr-a64:/work -v "$R/scripts/a64/devices:/s:ro" -v "$R/artifacts/devices/pi5/kernel:/o" debian:trixie-slim sh -es <<'IN'
apt-get update -qq >/dev/null; DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends gcc libc6-dev make bc flex bison libssl-dev libelf-dev python3 git ca-certificates >/dev/null 2>&1
S=/work/rpi/linux; O=/work/rpi/out
[ -d $S ] || git clone -q --depth 1 --single-branch -b rpi-6.18.y https://github.com/raspberrypi/linux.git $S
cd $S; git config --global --add safe.directory $S; git log -1 --format='raspberrypi/linux %H %cd'
make -s O=$O bcm2712_defconfig
./scripts/kconfig/merge_config.sh -m -O $O $O/.config /s/pi5.fragment >/dev/null
make -s O=$O olddefconfig
for o in $(sed -n 's/^\(CONFIG_\w*\)=\([ym]\)$/\1=\2/p' /s/pi5.fragment); do grep -qx "$o" $O/.config || { echo "not as asked: $o ($(grep -m1 "^${o%=*}=" $O/.config))"; exit 1; }; done
make -s O=$O -j$J Image dtbs > /o/build.log 2>&1 || { grep -m20 -E "error|Error" /o/build.log; exit 1; }
M="drivers/virtio/virtio_dma_buf.ko drivers/gpu/drm/virtio/virtio-gpu.ko drivers/gpu/drm/vgem/vgem.ko drivers/usb/gadget/udc/dummy_hcd.ko"
# in one call, so that virtio-gpu finds virtio_dma_buf's symbols
make -s O=$O -j$J $M >> /o/build.log 2>&1 || { tail -20 /o/build.log; exit 1; }
for m in $M; do cp $O/$m /o/; done
rm -rf /o/dtb /o/overlays; mkdir -p /o/dtb /o/overlays
cp $O/arch/arm64/boot/Image /o/Image; cp $O/.config /o/config
cp $O/arch/arm64/boot/dts/broadcom/bcm2712*.dtb /o/dtb/
cp $O/arch/arm64/boot/dts/overlays/*.dtb* /o/overlays/; cp $S/arch/arm64/boot/dts/overlays/README /o/overlays/
make -s O=$O kernelrelease | tail -1 > /o/release; cat /o/release; ls -l /o/Image /o/*.ko; ls /o/dtb
IN
