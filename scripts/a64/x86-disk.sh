#!/bin/sh
# Host script: one bootable x86_64 disk image FILE (never a real disk) for a USB stick or a VM: GPT with an EFI system partition
# holding one unified kernel image (mainline bzImage + the system as initramfs + command line, systemd's EFI stub) and an ext4
# /data partition that grows to the end of the disk at the first start. Also the initramfs alone, for QEMU -kernel.
# docs/spikes/X64-port.md; the PC start: scripts/a64/pc/.
# usage: scripts/a64/x86-disk.sh [INITRD]     INITRD = path in volume jbr-a64 (default /work/x64/gfx/out/initrd-rom.gz)
# env: ADB=1 keeps adbd on TCP 5555 (VM tests only: ro.secure=0, anyone on the network gets a root shell); default off.
# OUT = image name in artifacts/scratch/x64 (unimalade-x86_64.img; the initramfs: OUT without .img + -initrd.gz, its command
# line: + -cmdline.txt), DATA_MB (512; the first start grows it). MODS = kernel module tree in the volume (/work/k74/mods; "-" = none).
# FIRMWARE = host directory with linux-firmware's layout: the files the image's modules ask for are copied in (none are in this
# repository; licences: docs/spikes/X64-port.md). NOMODS="name ..." modules left out; without FIRMWARE that is amdgpu and
# nouveau, which would take the screen from the firmware framebuffer and then fail. EXTRA_MODULES="name ..." loaded at boot (tests).
R=$(cd "$(dirname "$0")/../.." && pwd); O=$R/artifacts/scratch/x64; I=${1:-/work/x64/gfx/out/initrd-rom.gz}
[ -f "$O/out/bzImage-7.4" ] || { echo "no kernel: ARCH=x86_64 MODULES=1 scripts/a64/build-kernel74.sh"; exit 1; }
F=; [ -z "$FIRMWARE" ] || F="-v $(cd "$FIRMWARE" && pwd):/fw:ro"
exec docker run --rm -i --name jbr-x64-disk --platform linux/amd64 --ulimit core=0 -v jbr-a64:/work:ro -v "$O:/o" \
  -v "$R/scripts/a64/pc:/pc-src:ro" -v "$R/aosp-art/external/dhcpcd:/dhcpcd:ro" $F \
  -e I="$I" -e ADB="$ADB" -e TEST_IP="$TEST_IP" -e OUT="${OUT:-unimalade-x86_64.img}" -e DATA_MB="${DATA_MB:-512}" -e MODS="${MODS:-/work/k74/mods}" \
  -e NOMODS="${NOMODS-$([ -n "$FIRMWARE" ] || echo amdgpu nouveau)}" -e EXTRA_MODULES="$EXTRA_MODULES" debian:trixie-slim bash -es <<'IN'
set -e
apt-get update -qq; DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends \
  systemd-ukify systemd-boot-efi python3-pefile dosfstools mtools e2fsprogs fdisk util-linux cpio kmod >/dev/null
T=$(mktemp -d); mkdir $T/root; cd $T/root; chmod 755 .; zcat $I | cpio -idm --quiet
mkdir -p pc/bin pc/lib mnt/esp system/etc/dhcpcd/dhcpcd-hooks lib/firmware

# first stage (scripts/a64/pc/stage1.sh), then Android's init
mv init init.android; ln -sf ../init.android sbin/ueventd; ln -sf busybox sbin/modprobe
cp /pc-src/stage1.sh init; cp /pc-src/gpu.sh /pc-src/start.sh /pc-src/hotplug.sh pc/; chmod 755 init pc/hotplug.sh
[ -z "$EXTRA_MODULES" ] || echo $EXTRA_MODULES > pc/modules
for x in sfdisk partx findfs e2fsck resize2fs; do cp -L "$(command -v $x)" pc/bin/; done
for l in $(for x in pc/bin/*; do ldd $x; done | awk '/=>/{print $3}' | sort -u); do cp -L $l pc/lib/; done
cp -L /lib64/ld-linux-x86-64.so.2 pc/lib/

# init.rc: the harness's test services go, /data is mounted already, what dies is started again, the PC services come
awk -v adb="$ADB" '
  /^service m2test / || (!adb && /^service adbd /) { skip = 1 }
  skip { if ($0 ~ /^[[:space:]]*$/) skip = 0; else if (!($0 ~ /^service / && $2 != "m2test" && $2 != "adbd")) next; else skip = 0 }
  /mount ext4 \/dev\/block\/vda / { next }
  /^service / { svc = $2 }
  svc == "installd" && /^[[:space:]]*oneshot$/ { next }
  { print }
  /^service servicemanager / { print "    onrestart restart surfaceflinger"; print "    onrestart restart zygote" }
  /^service surfaceflinger / { print "    onrestart restart zygote" }
  /^service zygote / { print "    onrestart restart netd" }
' init.rc > init.rc.pc; mv init.rc.pc init.rc; cat /pc-src/pc.rc >> init.rc
rm test.sh
! grep -qE 'm2test|test\.sh|block/vda' init.rc || { echo "test harness still in init.rc"; exit 1; }
if [ -z "$ADB" ]; then
  sed -i '/^service\.adb\.tcp\.port=/d; s/^ro.secure=0/ro.secure=1/; s/^ro.debuggable=1/ro.debuggable=0/' default.prop
  rm sbin/adbd
  if grep -q adbd init.rc || grep -q adb.tcp default.prop; then echo 'adb still on'; exit 1; fi
fi
# VM tests of an image without the network stack: a fixed address for adb (never in a real image)
[ -z "$ADB" ] || [ -z "$TEST_IP" ] || sed -i '1a /sbin/busybox ifconfig eth0 10.0.2.15 netmask 255.255.255.0 up' pc/start.sh
# the display's own mode, not the test VM's fixed one (windows and taskbar are on already, gfx/image.sh)
sed -i '/^ro\.jbr\.drm\.mode=/d; /^system_init\.startnetd=/d' system/build.prop
# fb.bgra: the framebuffer in KMS's own XRGB8888 (patches/gfx-flip.patch, gfx/mesa.patch)
printf 'ro.jbr.pc=1\nro.jbr.fb.bgra=1\nsystem_init.startnetd=1\nnet.hostname=unimalade\n' >> system/build.prop

# network: dhcpcd's configuration and its hooks (they set the dhcp.<interface>.* properties)
cp /pc-src/dhcpcd.conf system/etc/dhcpcd/
cp /dhcpcd/dhcpcd-run-hooks system/etc/dhcpcd/; cp /dhcpcd/dhcpcd-hooks/20-dns.conf /dhcpcd/dhcpcd-hooks/95-configured system/etc/dhcpcd/dhcpcd-hooks/
chmod 755 system/etc/dhcpcd/dhcpcd-run-hooks
# Wi-Fi: the file the framework copies to /data/misc/wifi at the first use
mkdir -p system/etc/wifi
printf 'ctrl_interface=wlan0\nupdate_config=1\n' > system/etc/wifi/wpa_supplicant.conf
echo wifi.interface=wlan0 >> system/build.prop
for x in system/bin/netd system/bin/dhcpcd system/bin/wpa_supplicant; do [ -x $x ] || { echo "no $x in the image"; exit 1; }; done

# kernel modules by hardware, and the firmware they name
if [ "$MODS" != - ]; then
  V=$(ls $MODS/lib/modules); M=lib/modules/$V; mkdir -p $M
  (cd $MODS/$M && find . -name '*.ko' -o -name 'modules.order' -o -name 'modules.builtin*' | cpio -pdm --quiet $T/root/$M)
  for n in $NOMODS; do find $M -name "$n.ko" -delete; done
  depmod -b $T/root $V; echo "modules: $(find $M -name '*.ko' | wc -l), $(du -sh $M | cut -f1)"
  if [ -d /fw ]; then
    n=0; miss=0
    for f in $(find $M -name '*.ko' -exec modinfo -F firmware {} + | sort -u); do
      s=; for c in $f $f.zst $f.xz; do [ -e /fw/$c ] && s=$c && break; done
      if [ -n "$s" ]; then mkdir -p lib/firmware/$(dirname $f); cp -L /fw/$s lib/firmware/$s; n=$((n+1)); else miss=$((miss+1)); fi
    done
    echo "firmware: $n files, $(du -sh lib/firmware | cut -f1); $miss named by modules and not in FIRMWARE"
  fi
fi

# /system is RAM: without a boot image in the initramfs, dex2oat runs at every boot (x86-bootimage.sh)
if [ -f /o/boot/boot.oat ] && (cd system && sha256sum --quiet -c /o/boot/inputs.sha256 >/dev/null 2>&1); then
  mkdir -p system/framework/x86_64; cp /o/boot/boot.art /o/boot/boot.oat system/framework/x86_64/; chmod 644 system/framework/x86_64/boot.*
  echo "boot image: precompiled"
else echo "boot image: NONE (or stale): compiled at every boot. Run scripts/a64/x86-bootimage.sh first"; fi
B=${OUT%.img}
find . | cpio -o -H newc -R 0:0 --quiet | gzip -1 > /o/$B-initrd.gz

# the image: a random partition id for /data, so that only the disk made from this file is ever grown or written
ID=$(cat /proc/sys/kernel/random/uuid)
CMD="console=ttyS0 console=tty0 androidboot.hardware=jbrqemu androidboot.console=ttyS0 panic=10 quiet androidboot.d2o=1800 raid=noautodetect efi_pstore.pstore_disable=1 jbr.data=$ID"
echo "$CMD" > /o/$B-cmdline.txt
ukify build --linux=/o/out/bzImage-7.4 --initrd=/o/$B-initrd.gz --stub=/usr/lib/systemd/boot/efi/linuxx64.efi.stub --output=$T/BOOTX64.EFI \
  --cmdline="$CMD" >/dev/null
ESP=$(( ($(stat -c %s $T/BOOTX64.EFI) >> 20) + 64 ))
truncate -s ${ESP}M $T/esp; mkfs.vfat -F 32 -n UNIMALADE $T/esp >/dev/null
mmd -i $T/esp ::EFI ::EFI/BOOT ::logs; mcopy -i $T/esp $T/BOOTX64.EFI ::EFI/BOOT/BOOTX64.EFI
# switches a user can change from any computer (pc/stage1.sh)
printf '%s\r\n' '# Unimalade switches, one per line without the # sign. Black or broken screen: jbr.gl=soft' '# jbr.gl=soft     draw with the CPU' \
  '# jbr.gl=hw       use the GPU without testing it' '# jbr.slow=4      time limits of Android times 4 (1 to 8)' '# jbr.res=1280x720  screen mode, if the screen lists it' > $T/jbr.txt
mcopy -i $T/esp $T/jbr.txt ::jbr.txt
truncate -s ${DATA_MB}M $T/data; mke2fs -q -t ext4 -L unimalade-data -m 1 -F $T/data
img=$T/disk; truncate -s $((ESP + DATA_MB + 2))M $img
printf 'label: gpt\nstart=2048, size=%d, type=uefi, name=esp\nsize=%d, type=linux, name=data, uuid=%s\n' $((ESP * 2048)) $((DATA_MB * 2048)) $ID | sfdisk -q $img
dd if=$T/esp of=$img bs=1M seek=1 conv=notrunc,sparse status=none
dd if=$T/data of=$img bs=1M seek=$((1 + ESP)) conv=notrunc,sparse status=none
cp --sparse=always $img /o/$OUT
sfdisk -l /o/$OUT; ls -l /o/$OUT /o/$B-initrd.gz; du -h /o/$OUT; sha256sum /o/$OUT
IN
