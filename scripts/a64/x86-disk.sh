#!/bin/sh
# Host script: one bootable x86_64 disk image FILE (never a real disk): GPT with an EFI system partition holding one unified kernel
# image (mainline bzImage + the ROM initramfs + command line, systemd's EFI stub) and an ext4 data partition "unimalade-data".
# Boots in QEMU with OVMF and from a USB stick on a UEFI PC with Secure Boot off. docs/spikes/X64-port.md.
# usage: scripts/a64/x86-disk.sh [INITRD]     INITRD = path in volume jbr-a64 (default /work/x64/gfx/out/initrd-rom.gz)
# env: ADB=1 keeps adbd on TCP 5555 and the VM's static address (VM tests only: ro.secure=0, anyone on the network gets a root
# shell); default off. OUT = image file name in artifacts/scratch/x64 (unimalade-x86_64.img), DATA_MB (4096).
R=$(cd "$(dirname "$0")/../.." && pwd); O=$R/artifacts/scratch/x64; I=${1:-/work/x64/gfx/out/initrd-rom.gz}
[ -f "$O/out/bzImage-7.4" ] || { echo "no kernel: ARCH=x86_64 scripts/a64/build-kernel74.sh"; exit 1; }
exec docker run --rm -i --name jbr-x64-disk --platform linux/amd64 --ulimit core=0 -v jbr-a64:/work:ro -v "$O:/o" \
  -e I="$I" -e ADB="$ADB" -e OUT="${OUT:-unimalade-x86_64.img}" -e DATA_MB="${DATA_MB:-4096}" debian:trixie-slim bash -es <<'IN'
set -e
apt-get update -qq; DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends \
  systemd-ukify systemd-boot-efi python3-pefile dosfstools mtools e2fsprogs fdisk cpio >/dev/null
T=$(mktemp -d); mkdir $T/root; cd $T/root; zcat $I | cpio -idm --quiet
# first stage: mount the data partition by label wherever it is, then Android's init (which keeps the mount)
mv init init.android; ln -sf ../init.android sbin/ueventd
cat > init <<'INIT'
#!/sbin/busybox sh
b=/sbin/busybox
$b mount -t devtmpfs dev /dev
n=0; while [ $n -lt 20 ]; do d=$($b findfs LABEL=unimalade-data 2>/dev/null) && break; $b sleep 1; n=$((n+1)); done
if [ -n "$d" ]; then $b mount -t ext4 -o nosuid,nodev "$d" /data; else echo "no unimalade-data partition: /data is in RAM" > /dev/kmsg; fi
$b umount /dev
exec /init.android
INIT
chmod 755 init
if [ -z "$ADB" ]; then
  sed -i '/^service\.adb\.tcp\.port=/d' default.prop
  sed -i '/ifconfig eth0 10\.0\.2\.15/d' test.sh
  sed -i '/^service adbd /,+1d' init.rc
  rm sbin/adbd
  if grep -q adbd init.rc || grep -q adb.tcp default.prop; then echo 'adb still on'; exit 1; fi
fi
# /system is RAM: without a boot image in the initramfs, dex2oat runs at every boot (x86-bootimage.sh)
if [ -f /o/boot/boot.oat ] && (cd system && sha256sum --quiet -c /o/boot/inputs.sha256 >/dev/null 2>&1); then
  mkdir -p system/framework/x86_64; cp /o/boot/boot.art /o/boot/boot.oat system/framework/x86_64/; chmod 644 system/framework/x86_64/boot.*
  echo "boot image: precompiled"
else echo "boot image: NONE (or stale): compiled at every boot. Run scripts/a64/x86-bootimage.sh first"; fi
find . | cpio -o -H newc -R 0:0 --quiet | gzip -1 > $T/initrd.gz
# zsec: test.sh powers the machine off after that many seconds (it is the test harness's script); here never
ukify build --linux=/o/out/bzImage-7.4 --initrd=$T/initrd.gz --stub=/usr/lib/systemd/boot/efi/linuxx64.efi.stub --output=$T/BOOTX64.EFI \
  --cmdline="console=ttyS0 console=tty0 androidboot.hardware=jbrqemu androidboot.console=ttyS0 panic=10 quiet androidboot.d2o=1800 androidboot.zsec=1000000000" >/dev/null
ESP=$(( ($(stat -c %s $T/BOOTX64.EFI) >> 20) + 64 ))
truncate -s ${ESP}M $T/esp; mkfs.vfat -F 32 -n UNIMALADE $T/esp >/dev/null
mmd -i $T/esp ::EFI ::EFI/BOOT; mcopy -i $T/esp $T/BOOTX64.EFI ::EFI/BOOT/BOOTX64.EFI
truncate -s ${DATA_MB}M $T/data; mke2fs -q -t ext4 -L unimalade-data -F $T/data
img=$T/disk; truncate -s $((ESP + DATA_MB + 2))M $img
printf 'label: gpt\nstart=2048, size=%d, type=uefi, name=esp\nsize=%d, type=linux, name=data\n' $((ESP * 2048)) $((DATA_MB * 2048)) | sfdisk -q $img
dd if=$T/esp of=$img bs=1M seek=1 conv=notrunc,sparse status=none
dd if=$T/data of=$img bs=1M seek=$((1 + ESP)) conv=notrunc,sparse status=none
cp --sparse=always $img /o/$OUT
sfdisk -l /o/$OUT; ls -l /o/$OUT; du -h /o/$OUT; sha256sum $T/BOOTX64.EFI
IN
