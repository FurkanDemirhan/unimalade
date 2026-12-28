#!/bin/sh
# Host script: J7 2016 boot image for S-Boot -> artifacts/devices/j7/unimalade-j7.img (uniLoader + mainline kernel + DT +
# stage 1). Built, never flashed. Needs: j7-kernel.sh, mkimage.sh j7, and in artifacts/devices/src shallow clones of
# github.com/ivoszbg/uniLoader, dsankouski/dtbtool-exynos and osm0sis/mkbootimg. docker image jbr-a64-devtools (Dockerfile here).
set -e
R=$(cd "$(dirname "$0")/../../.." && pwd)
# EXP=1: a test start, which saves logs to CACHE and goes back to TWRP by itself (no USB and no keys needed)
exec docker run --rm -i --name jbrdev-j7boot -e EXP="$EXP" --platform linux/arm64 --ulimit core=0 --network none \
  -v "$R/artifacts/devices/src:/src:ro" -v "$R/scripts/a64/devices:/s:ro" -v "$R/artifacts/devices/j7:/o" jbr-a64-devtools sh -es <<'IN'
W=$(mktemp -d); cp -r /src/uniLoader /src/dtbtool-exynos /src/mkbootimg $W/; cd $W
dtb=$W/kernel.dtb; cp /o/kernel/exynos7870-j7xelte.dtb $dtb
usb=$(fdtget -l $dtb /soc@0/usb@13600000 | grep '^usb@' | head -n 1); [ -n "$usb" ]
fdtput -t s $dtb /soc@0/usb@13600000/$usb dr_mode peripheral
fdtput -t s $dtb /chosen bootargs "console=ttySAC2,115200 console=tty0 loglevel=7 panic=5 clk_ignore_unused pd_ignore_unused androidboot.hardware=unimalade androidboot.console=ttySAC2 androidboot.jbr.device=j7 androidboot.jbr.serial=unimalade-j7 androidboot.jbr.gfx=auto ${EXP:+androidboot.jbr.exp=1}"
# the DT table S-Boot picks from (as U-Boot's exynos7870 dtsi: chip 7870, any board revision); the kernel never sees it
cp /o/kernel/exynos7870-j7xelte.dtb stub.dtb; truncate -s +4096 stub.dtb; fdtput -t i stub.dtb / model_info-chip 7870
fdtput -t i stub.dtb / model_info-hw_rev 0; fdtput -t i stub.dtb / model_info-hw_rev_end 255
cp /s/j7-uniloader/board-j7xelte.c uniLoader/board/samsung/
cd uniLoader
cat >board/Kconfig.j7 <<'K'
	config SAMSUNG_J7XELTE
		bool "Support for Samsung Galaxy J7 (2016)"
		default n
		depends on EXYNOS_7870
K
sed -i '/^\tconfig SAMSUNG_ON7XELTE$/{
h
r board/Kconfig.j7
d
}' board/Kconfig
sed -i '/^\tconfig SAMSUNG_J7XELTE$/,/depends on/{/depends on EXYNOS_7870/a\
\
	config SAMSUNG_ON7XELTE
}' board/Kconfig
echo 'lib-$(CONFIG_SAMSUNG_J7XELTE) += samsung/board-j7xelte.o' >>board/Makefile
sed 's/ON7XELTE/J7XELTE/' configs/on7xelte_defconfig >configs/j7xelte_defconfig; echo CONFIG_LIBFDT=y >>configs/j7xelte_defconfig
mkdir -p blob; cp /o/kernel/Image blob/Image; cp $dtb blob/dtb; cp /o/stage1.cpio.gz blob/ramdisk
# Wi-Fi: brcmfmac loads at probe time, so its files travel as a second archive behind stage 1. The vendor's firmware and
# board text (git-ignored, artifacts/devices/j7/wifi), under both names the chip can ask for (not tried with brcmfmac)
if [ -f /o/wifi/nvram.txt_3s ]; then
  F=$(mktemp -d); mkdir -p $F/lib/firmware/brcm; chmod 755 $F $F/lib $F/lib/firmware $F/lib/firmware/brcm
  for r in a0 a1; do cp /o/wifi/bcmdhd_sta.bin_3s $F/lib/firmware/brcm/brcmfmac43430$r-sdio.bin; cp /o/wifi/nvram.txt_3s $F/lib/firmware/brcm/brcmfmac43430$r-sdio.txt; done
  chmod 644 $F/lib/firmware/brcm/*; (cd $F; find . | cpio -o -H newc -R 0:0 --quiet | gzip -9) >>blob/ramdisk
fi
make -s ARCH=aarch64 CROSS_COMPILE= j7xelte_defconfig
make -s ARCH=aarch64 CROSS_COMPILE= -j4 >make.log 2>&1 || { tail -20 make.log; exit 1; }
grep -E "^CONFIG_(SAMSUNG|EXYNOS_7870|LIBFDT|RAMDISK_ENTRY|PAYLOAD|FDT)" .config
cd ..; gcc -O2 -w -o dtbtool-exynos/tool dtbtool-exynos/dtbtool-exynos.c -lfdt; gcc -O2 -w -I mkbootimg -o mkbootimg/mkbootimg mkbootimg/mkbootimg.c mkbootimg/libmincrypt/*.c
mkdir in; cp stub.dtb in/; ./dtbtool-exynos/tool -o dt.img in/stub.dtb
[ -s dt.img ]
./mkbootimg/mkbootimg --kernel uniLoader/uniLoader --dt dt.img --base 0x10000000 --pagesize 2048 -o /o/unimalade-j7.img
printf SEANDROIDENFORCE >>/o/unimalade-j7.img; cp dt.img /o/dt.img; cp $dtb /o/kernel.dtb
s=$(stat -c %s /o/unimalade-j7.img); echo "unimalade-j7.img $s bytes (RECOVERY 39845888, BOOT 33554432)"; [ $s -le 39845888 ]
IN
