#!/bin/sh
# Host script: mainline 7.4 for the J7 2016 -> artifacts/devices/j7/kernel/ (Image, exynos7870-j7xelte.dtb, config).
# Uses the source scripts/a64/build-kernel74.sh unpacked into volume jbr-a64 (/work/k74/linux-7.4). J=jobs (4).
set -e
R=$(cd "$(dirname "$0")/../../.." && pwd); mkdir -p "$R/artifacts/devices/j7/kernel"
exec docker run --rm -i --name jbrdev-j7kernel --platform linux/arm64 --ulimit core=0 --cpus ${J:-4} -e J="${J:-4}" \
  -v jbr-a64:/work -v "$R/scripts/a64:/s:ro" -v "$R/artifacts/devices/j7/kernel:/o" debian:trixie-slim sh -es <<'IN'
apt-get update -qq >/dev/null; DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends gcc libc6-dev make bc xz-utils flex bison libssl-dev libelf-dev clang lld llvm rustc rust-src bindgen >/dev/null 2>&1
S=/work/k74/linux-7.4; O=/work/k74/out-j7; export LLVM=1; cd $S; mkdir -p $O
make -s O=$O defconfig
./scripts/kconfig/merge_config.sh -m -O $O $O/.config /s/kernel74.fragment /s/kernel74-phones.fragment /s/devices/j7.fragment >/dev/null
for a in $(sed -n 's/^config \(ARCH_\w*\)$/\1/p' arch/arm64/Kconfig.platforms); do [ $a = ARCH_EXYNOS ] || ./scripts/config --file $O/.config -d $a; done
make -s O=$O olddefconfig; make -s O=$O rustavailable
for o in RUST ANDROID_BINDER_IPC_RUST ARCH_EXYNOS DRM_SIMPLEDRM DRM_PANFROST USB_DWC3 USB_DWC3_EXYNOS PHY_EXYNOS5_USBDRD USB_CONFIGFS_F_FS TOUCHSCREEN_MELFAS_MIP4 REGULATOR_S2MPS11 MMC_DW_EXYNOS SERIAL_SAMSUNG; do
  grep -q "^CONFIG_$o=y" $O/.config || { echo "missing CONFIG_$o"; exit 1; }
done
make -s O=$O -j$J Image dtbs > /o/build.log 2>&1 || { grep -m20 -E "error|Error" /o/build.log; exit 1; }
cp $O/arch/arm64/boot/Image $O/arch/arm64/boot/dts/exynos/exynos7870-j7xelte.dtb /o/; cp $O/.config /o/config; ls -l /o
IN
