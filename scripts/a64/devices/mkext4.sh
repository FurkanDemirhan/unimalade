#!/bin/sh
# Host script: a device's rootfs.cpio.gz -> an ext4 image for its SYSTEM partition, so the system runs from storage instead
# of being unpacked into RAM. In it: the tree, the compiled boot image, and the cpio.gz itself (stage 1's way back to
# "unpack into RAM"). usage: scripts/a64/devices/mkext4.sh IN.cpio.gz BOOTIMG OUT.img
# BOOTIMG: the boot image is compiled on a device (dex2oat needs ashmem, a plain container has none). Once per set of jars:
#   adb -s S pull /system/framework/arm64 BOOTIMG/; adb -s S shell 'cd /system/framework && /sbin/busybox sha256sum *.jar' \
#     | tr -d '\r' >BOOTIMG/jars.sha256
set -e
[ $# = 3 ] || { echo "usage: mkext4.sh IN.cpio.gz BOOTIMG OUT.img"; exit 2; }
boot=$(cd "$2" && pwd); set -- "$1" "$3"
in=$(cd "$(dirname "$1")" && pwd)/$(basename "$1"); out=$(cd "$(dirname "$2")" && pwd)/$(basename "$2")
docker run --rm -i --name jbrdev-ext4 --platform linux/arm64 --ulimit core=0 --network none \
  -v "$in:/in.cpio.gz:ro" -v "$boot:/boot:ro" -v "$(dirname "$out"):/o" -e OUT="$(basename "$out")" jbr-a64-devtools bash -es <<'IN'
T=/tmp/tree; mkdir $T; cd $T
zcat /in.cpio.gz | cpio -idm --quiet
[ -x init ] && [ -d system/framework ]
# a boot image of other jars would not start: refuse it here
(cd system/framework && sha256sum --quiet -c /boot/jars.sha256) || { echo "the boot image is of other jars"; exit 1; }
mkdir -p system/framework/arm64; cp /boot/arm64/boot.art /boot/arm64/boot.oat system/framework/arm64/
chmod 644 system/framework/arm64/*
mkdir -p unimalade; cp /in.cpio.gz unimalade/rootfs.cpio.gz
mb=$(( $(du -sm . | cut -f1) * 115 / 100 + 64 ))
rm -f /o/$OUT
# 3.18 reads no orphan_file and no metadata_csum_seed
mke2fs -q -F -t ext4 -b 4096 -O '^orphan_file,^metadata_csum_seed,^metadata_csum' -m 0 -L unimalade -d $T /o/$OUT ${mb}M
ls -l /o/$OUT system/framework/arm64
IN
