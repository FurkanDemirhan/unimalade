#!/bin/sh
# Host script: boot kernel + initramfs in QEMU/KVM on the x86_64 machine that artifacts/loq.sh reaches (not part of the repository).
# Only its folder ~/unimalade is touched; one niced process per VMNAME, gone after TIMEOUT or when this script gets SIGTERM.
# usage: kvm.sh KERNEL INITRD APPEND TIMEOUT [qemu args]     serial console on stdout
# env: CPUS (4), MEM MB (1536), VMNAME (vm), ADB=port QMP=port (localhost ports forwarded to here), DATA=image (ext4, attached
# as a virtio disk, a fresh copy per run; KEEP_DATA=1 keeps the last one). Refuses to start with less than MEM + 2000 MB free.
# KERNEL "-" (INITRD "-", APPEND ignored): UEFI (the edk2 in QEMU) boots STICK=disk image as a USB stick, as on a PC
# (GROW=8G: the copy is made that large first; KEEP_DATA=1 keeps it). NET=off: user networking may reach the internet.
# NIC (virtio-net-pci). PIN=CPU list and LIMIT=percent of one CPU (cpulimit, all QEMU threads together): a slow PC.
R=$(cd "$(dirname "$0")/../.." && pwd); L=$R/artifacts/loq.sh; N=${VMNAME:-vm}; M=${MEM:-1536}
[ -x "$L" ] || { echo "no artifacts/loq.sh: no x86_64 machine configured"; exit 1; }
[ $# -ge 4 ] || { sed -n 2,6p "$0"; exit 2; }
SSH=$("$L" --rsh); H=$("$L" --host); K=$1; I=$2; A=$3; T=$4; shift 4
send() { rsync -qz --sparse -e "$SSH" "$1" "$H:unimalade/$2" || exit 1; }
[ "$K" = - ] || { send "$K" $N.kernel; send "$I" $N.initrd; }
ARGS="$*"; FWD=
[ -z "$DATA" ] || { send "$DATA" $N.pristine
  ARGS="$ARGS -drive file=$N.data,if=none,id=d0,format=raw -device virtio-blk-pci,drive=d0"; }
[ -z "$ADB" ] || { FWD="-L 127.0.0.1:$ADB:127.0.0.1:$ADB"
  ARGS="$ARGS -netdev user,id=n0,restrict=${NET:-on},hostfwd=tcp:127.0.0.1:$ADB-:5555 -device ${NIC:-virtio-net-pci},netdev=n0"; }
[ -z "$QMP" ] || { FWD="$FWD -L 127.0.0.1:$QMP:127.0.0.1:$QMP"; ARGS="$ARGS -qmp tcp:127.0.0.1:$QMP,server=on,wait=off"; }
[ -z "$STICK" ] || { send "$STICK" $N.pristine
  ARGS="-device qemu-xhci,id=xhci $ARGS -drive file=$N.data,if=none,id=stick,format=raw$STICKOPTS -device usb-storage,bus=xhci.0,drive=stick,removable=on,bootindex=1"; }
BOOT="-kernel $N.kernel -initrd $N.initrd -append '$A'"; [ "$K" != - ] || BOOT='-drive if=pflash,format=raw,readonly=on,file=$FW'
$SSH -o ExitOnForwardFailure=yes $FWD "$H" 'bash -s' <<REMOTE &
cd ~/unimalade || exit 1
ulimit -c 0
free=\$(awk '/MemAvailable/{print int(\$2/1024)}' /proc/meminfo)
[ \$free -ge $((M + 2000)) ] || { echo "kvm.sh: only \$free MB free, not starting a $M MB VM"; exit 1; }
[ -z "$DATA$STICK" ] || { [ -n "$KEEP_DATA" ] && [ -f $N.data ]; } || { cp --sparse=always $N.pristine $N.data; [ -z "$GROW" ] || truncate -s $GROW $N.data; }
[ "$K" != - ] || FW=\$(nix --extra-experimental-features 'nix-command flakes' shell nixpkgs#qemu_kvm -c sh -c 'echo \$(dirname \$(readlink -f \$(command -v qemu-system-x86_64)))/../share/qemu/edk2-x86_64-code.fd')
echo \$\$ > $N.pid
# QEMU only (the child of timeout): stopping timeout itself ends the run with SIGHUP
[ -z "$LIMIT" ] || { sleep 10; q=\$(pgrep -P \$\$ qemu) && exec nix --extra-experimental-features 'nix-command flakes' shell nixpkgs#cpulimit -c cpulimit -p \$q -z -l $LIMIT; } </dev/null >/dev/null 2>&1 &
exec ${PIN:+taskset -c $PIN} nice -n 19 nix --extra-experimental-features 'nix-command flakes' shell nixpkgs#qemu_kvm -c timeout $T qemu-system-x86_64 -M q35 -accel kvm -cpu host \
  -smp ${CPUS:-4} -m $M -nographic ${REBOOT:--no-reboot} $BOOT $ARGS </dev/null 2>&1
REMOTE
P=$!
# the VM's process group on the other side: timeout passes the signal on to QEMU
trap '"$L" "cd ~/unimalade && kill \$(cat $N.pid) 2>/dev/null; true"; kill $P 2>/dev/null' INT TERM
wait $P; rc=$?
kill -0 $P 2>/dev/null && { wait $P; rc=$?; }
exit $rc
