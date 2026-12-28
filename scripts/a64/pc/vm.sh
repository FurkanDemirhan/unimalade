#!/bin/sh
# Host script: the PC disk image (x86-disk.sh) as a USB stick in a UEFI VM on the KVM machine, with what a PC has: a second,
# internal disk (NVMe, its own ext4 labelled like ours; it must stay byte for byte: the script compares), Intel e1000e
# Ethernet, HDA sound (recorded to a WAV), virtio VGA, USB keyboard and mouse. usage: vm.sh [TIMEOUT_S]
# env: IMG (artifacts/scratch/x64/unimalade-x86_64.img), NAME (pc), GROW (stick size, 4G), KEEP_DATA=1 (the same stick again),
# ADB (6580), QMP (6680), NET (off = may reach the internet, the default here), NIC (e1000e), MEM (3072), EXTRA (qemu args),
# REBOOT=" " to let the guest restart (default: a restart ends QEMU). Serial console on stdout.
R=$(cd "$(dirname "$0")/../../.." && pwd); O=$R/artifacts/scratch/x64; L=$R/artifacts/loq.sh; N=${NAME:-pc}
SSH=$("$L" --rsh); H=$("$L" --host)
if [ -z "$KEEP_DATA" ]; then
  docker run --rm --ulimit core=0 --platform linux/amd64 --network none -v "$O:/o" jbr-builder sh -c \
    "cd /o && rm -f $N.internal && truncate -s 64M $N.internal && mke2fs -q -t ext4 -L unimalade-data -F $N.internal" || exit 1
  rsync -qz --sparse -e "$SSH" "$O/$N.internal" "$H:unimalade/$N.internal" || exit 1
  "$L" "cd ~/unimalade && sha256sum $N.internal | cut -d' ' -f1 > $N.internal.sha"
fi
STICK=${IMG:-$O/unimalade-x86_64.img} GROW=${GROW:-4G} NET=${NET:-off} NIC=${NIC:-e1000e} ADB=${ADB:-6580} QMP=${QMP:-6680} \
  VMNAME=$N MEM=${MEM:-3072} "$R/scripts/a64/kvm.sh" - - - ${1:-600} -vga none -device virtio-vga,xres=1280,yres=800 \
  -device usb-kbd,bus=xhci.0 -device usb-mouse,bus=xhci.0 -drive file=$N.internal,if=none,id=int,format=raw -device nvme,drive=int,serial=internal \
  -audiodev wav,id=a0,path=$N.wav -device intel-hda -device hda-duplex,audiodev=a0 $EXTRA
rc=$?
"$L" "cd ~/unimalade && [ \$(sha256sum $N.internal | cut -d' ' -f1) = \$(cat $N.internal.sha) ] && echo 'internal disk: UNTOUCHED' || echo 'internal disk: CHANGED'"
exit $rc
