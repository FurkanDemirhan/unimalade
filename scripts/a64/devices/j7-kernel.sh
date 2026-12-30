#!/bin/sh
# Host script: mainline 7.4 for the J7 2016 -> artifacts/devices/j7/kernel/ (Image, exynos7870-j7xelte.dtb, config).
# Uses the source scripts/a64/build-kernel74.sh unpacked into volume jbr-a64 (/work/k74/linux-7.4). J=jobs (4).
set -e
R=$(cd "$(dirname "$0")/../../.." && pwd); mkdir -p "$R/artifacts/devices/j7/kernel"
exec docker run --rm -i --name jbrdev-j7kernel --platform linux/arm64 --ulimit core=0 --cpus ${J:-4} -e J="${J:-4}" \
  -v jbr-a64:/work -v "$R/scripts/a64:/s:ro" -v "$R/artifacts/devices/j7/kernel:/o" debian:trixie-slim sh -es <<'IN'
apt-get update -qq >/dev/null; DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends gcc libc6-dev make patch device-tree-compiler bc xz-utils flex bison libssl-dev libelf-dev clang lld llvm rustc rust-src bindgen >/dev/null 2>&1
S=/work/k74/linux-7.4; O=/work/k74/out-j7; export LLVM=1; cd $S; mkdir -p $O
# our driver fix, taken out again at the end: the source tree in the volume is shared
P=/s/devices/j7-74-ffs.patch
patch -R -s -f -p1 --dry-run <$P >/dev/null 2>&1 || patch -s -p1 <$P
trap 'patch -R -s -p1 -d $S <$P' EXIT
make -s O=$O defconfig
./scripts/kconfig/merge_config.sh -m -O $O $O/.config /s/kernel74.fragment /s/kernel74-phones.fragment /s/devices/j7.fragment >/dev/null
for a in $(sed -n 's/^config \(ARCH_\w*\)$/\1/p' arch/arm64/Kconfig.platforms); do [ $a = ARCH_EXYNOS ] || ./scripts/config --file $O/.config -d $a; done
make -s O=$O olddefconfig; make -s O=$O rustavailable
for o in RESET_GPIO FUSE_FS NETFILTER_XTABLES IP_NF_FILTER IP6_NF_FILTER NF_CONNTRACK BATTERY_S2MU005 S3C2410_WATCHDOG I2C_CHARDEV BRCMFMAC BRCMFMAC_SDIO RUST ANDROID_BINDER_IPC_RUST ARCH_EXYNOS DRM_SIMPLEDRM DRM_PANFROST USB_DWC3 USB_DWC3_EXYNOS PHY_EXYNOS5_USBDRD USB_CONFIGFS_F_FS TOUCHSCREEN_MELFAS_MIP4 REGULATOR_S2MPS11 MMC_DW_EXYNOS SERIAL_SAMSUNG; do
  grep -q "^CONFIG_$o=y" $O/.config || { echo "missing CONFIG_$o"; exit 1; }
done
make -s O=$O -j$J Image dtbs > /o/build.log 2>&1 || { grep -m20 -E "error|Error" /o/build.log; exit 1; }
cp $O/arch/arm64/boot/Image /o/; cp $O/.config /o/config
# our device tree additions, applied to a copy: the source tree in the volume is shared
T=$(mktemp -d); mkdir -p $T/arch/arm64/boot/dts/exynos; cp arch/arm64/boot/dts/exynos/exynos7870-j7xelte.dts $T/arch/arm64/boot/dts/exynos/
patch -s -p1 -d $T </s/devices/j7-74-dt.patch
cpp -nostdinc -I arch/arm64/boot/dts/exynos -I scripts/dtc/include-prefixes -undef -D__DTS__ -x assembler-with-cpp $T/arch/arm64/boot/dts/exynos/exynos7870-j7xelte.dts |
  dtc -q -I dts -O dtb -o /o/exynos7870-j7xelte.dtb -
ls -l /o
IN
