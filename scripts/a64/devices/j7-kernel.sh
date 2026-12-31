#!/bin/sh
# Host script: mainline 7.4 for the J7 2016 -> artifacts/devices/j7/kernel/ (Image, exynos7870-j7xelte.dtb, config).
# Uses the source scripts/a64/build-kernel74.sh unpacked into volume jbr-a64 (/work/k74/linux-7.4). J=jobs (4).
set -e
# DAILY=1: without the test-only options (THERMAL_EMULATION) -> artifacts/devices/j7/kernel-daily/
R=$(cd "$(dirname "$0")/../../.." && pwd); o=$R/artifacts/devices/j7/kernel${DAILY:+-daily}; mkdir -p "$o"
exec docker run --rm -i --name jbrdev-j7kernel --platform linux/arm64 --ulimit core=0 --cpus ${J:-4} -e J="${J:-4}" \
  -v jbr-a64:/work -v "$R/scripts/a64:/s:ro" -e DAILY="$DAILY" -v "$o:/o" debian:trixie-slim sh -es <<'IN'
apt-get update -qq >/dev/null; DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends gcc libc6-dev make patch device-tree-compiler bc xz-utils flex bison libssl-dev libelf-dev clang lld llvm kmod rustc rust-src bindgen >/dev/null 2>&1
S=/work/k74/linux-7.4; O=/work/k74/out-j7; export LLVM=1; cd $S; mkdir -p $O
# our driver changes, taken out again at the end: the source tree in the volume is shared
# (copies: a patch file edited while this builds must not change what is taken out)
Q=$(mktemp -d); cp /s/devices/j7-74-*.patch $Q/
PATCHES="ffs thermal cpufreq panel usbpower sound"
applied() { patch -R -s -f -p1 -d $S --dry-run <$Q/j7-74-$1.patch >/dev/null 2>&1; }
unpatch() { rev=; for p in $PATCHES; do rev="$p $rev"; done; for p in $rev; do if applied $p; then patch -R -s -p1 -d $S <$Q/j7-74-$p.patch; fi; done; }
trap unpatch EXIT; trap 'exit 130' HUP INT TERM
for p in $PATCHES; do applied $p || { patch -s -f -p1 --dry-run <$Q/j7-74-$p.patch >/dev/null && patch -s -p1 <$Q/j7-74-$p.patch; }; done
make -s O=$O defconfig
./scripts/kconfig/merge_config.sh -m -O $O $O/.config /s/kernel74.fragment /s/kernel74-phones.fragment /s/devices/j7.fragment >/dev/null
for a in $(sed -n 's/^config \(ARCH_\w*\)$/\1/p' arch/arm64/Kconfig.platforms); do [ $a = ARCH_EXYNOS ] || ./scripts/config --file $O/.config -d $a; done
[ -z "$DAILY" ] || ./scripts/config --file $O/.config -d THERMAL_EMULATION
make -s O=$O olddefconfig; make -s O=$O rustavailable
for o in RESET_GPIO FUSE_FS NETFILTER_XTABLES IP_NF_FILTER IP6_NF_FILTER NF_CONNTRACK BATTERY_S2MU005 S3C2410_WATCHDOG I2C_CHARDEV BRCMFMAC BRCMFMAC_SDIO RUST ANDROID_BINDER_IPC_RUST ARCH_EXYNOS DRM_SIMPLEDRM DRM_PANFROST USB_DWC3 USB_DWC3_EXYNOS PHY_EXYNOS5_USBDRD USB_CONFIGFS_F_FS TOUCHSCREEN_MELFAS_MIP4 REGULATOR_S2MPS11 MMC_DW_EXYNOS SERIAL_SAMSUNG \
  DRM_EXYNOS DRM_EXYNOS7_DECON DRM_EXYNOS_DSI DRM_SAMSUNG_DSIM DRM_PANEL_SAMSUNG_EA8061S_J7XELTE BACKLIGHT_CLASS_DEVICE EXYNOS_IOMMU PHY_EXYNOS_MIPI_VIDEO CHARGER_S2MU005_STATE RESET_SIMPLE \
  THERMAL_OF CPU_THERMAL CPU_FREQ_THERMAL EXYNOS_THERMAL POWER_RESET_SYSCON_POWEROFF ARM_EXYNOS7870_CPUFREQ CPU_FREQ_DEFAULT_GOV_SCHEDUTIL; do
  grep -q "^CONFIG_$o=y" $O/.config || { echo "missing CONFIG_$o"; exit 1; }
done
for o in SOUND SND SND_SOC SND_SAMSUNG_I2S SND_SIMPLE_CARD SND_SOC_COD3026X_SPK SND_SOC_EXYNOS7870_AUDMIXER PL330_DMA; do
  grep -q "^CONFIG_$o=m" $O/.config || { echo "missing CONFIG_$o=m"; exit 1; }
done
[ -n "$DAILY" ] || grep -q "^CONFIG_THERMAL_EMULATION=y" $O/.config || { echo "missing CONFIG_THERMAL_EMULATION"; exit 1; }
grep -q "^CONFIG_THERMAL_EMERGENCY_POWEROFF_DELAY_MS=10000$" $O/.config || { echo "missing CONFIG_THERMAL_EMERGENCY_POWEROFF_DELAY_MS"; exit 1; }
# in the background: dash runs the trap for a signal only between commands, or from wait
make -s O=$O -j$J Image dtbs > /o/build.log 2>&1 & wait $! || { grep -m20 -E "error|Error" /o/build.log; exit 1; }
cp $O/arch/arm64/boot/Image /o/; cp $O/.config /o/config
# the sound modules, and the order to insmod them in (no depmod on the phone). Only these: defconfig has hundreds more.
KOS="sound/soundcore.ko sound/core/snd.ko sound/core/snd-timer.ko sound/core/snd-pcm.ko sound/core/snd-pcm-dmaengine.ko
  sound/core/snd-compress.ko sound/soc/snd-soc-core.ko sound/soc/samsung/snd-soc-s3c-dma.ko sound/soc/samsung/snd-soc-idma.ko
  sound/soc/samsung/snd-soc-i2s.ko sound/soc/generic/snd-soc-simple-card-utils.ko sound/soc/generic/snd-soc-simple-card.ko
  sound/soc/codecs/snd-soc-cod3026x-spk.ko sound/soc/codecs/snd-soc-exynos7870-audmixer.ko drivers/dma/pl330.ko"
make -s O=$O -j$J $KOS >> /o/build.log 2>&1 & wait $! || { grep -m20 -E "error|Error|undefined" /o/build.log; exit 1; }
mkdir -p /o/modules; : >/o/modules/order
left=$KOS; while [ -n "$left" ]; do
  next=; for k in $left; do
    ok=1; for d in $(modinfo -F depends $O/$k | tr , ' '); do grep -qx "$d.ko" /o/modules/order || ok=; done
    if [ $ok ]; then cp $O/$k /o/modules/; echo ${k##*/} >>/o/modules/order; else next="$next $k"; fi
  done
  [ "$(echo $next)" != "$(echo $left)" ] || { echo "modules with a missing dependency: $next"; exit 1; }
  left=$(echo $next)
done
# our device tree additions, applied to a copy: the source tree in the volume is shared
T=$(mktemp -d); mkdir -p $T/arch/arm64/boot/dts/exynos; cp arch/arm64/boot/dts/exynos/exynos7870-j7xelte.dts $T/arch/arm64/boot/dts/exynos/
patch -s -p1 -d $T <$Q/j7-74-dt.patch
cpp -nostdinc -I arch/arm64/boot/dts/exynos -I scripts/dtc/include-prefixes -undef -D__DTS__ -x assembler-with-cpp $T/arch/arm64/boot/dts/exynos/exynos7870-j7xelte.dts |
  dtc -q -I dts -O dtb -o /o/exynos7870-j7xelte.dtb -
ls -l /o
IN
