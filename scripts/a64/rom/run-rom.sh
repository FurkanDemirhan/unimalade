#!/bin/sh
# Host script: boot the arm64 ROM initramfs under Apple's hypervisor and print the serial log. usage: run-rom.sh [TIMEOUT_S]
# /data = a fresh 2 GB ext4 disk (KEEP_DATA=1 keeps the last one), network = qemu user mode, adbd on 127.0.0.1:${ADB_PORT:-6555}
# (adb connect 127.0.0.1:6555, then adb -s 127.0.0.1:6555 ...). SECONDS_Z = how long zygote runs before the guest powers off.
# KERNEL = a file in artifacts/scratch/a64/out: Image (3.18, build-kernel.sh, default) or Image-7.4 (build-kernel74.sh), same initramfs.
# ARCH=x86_64: q35 + virtio-pci on the KVM machine (scripts/a64/kvm.sh) with KVM=1, else emulated here (slow); KERNEL=bzImage-7.4.
R=$(cd "$(dirname "$0")/../../.." && pwd); . "$R/scripts/a64/arch.sh"; O=$R/artifacts/scratch/$D/out
# GKI=<build>/kernel_aarch64[_16k]: Google's kernel from artifacts/scratch/a64/gki (gki/fetch.py, gki/mkmods.py) instead of KERNEL.
# VM=-name: own initrd/log/data file names; A64_SUB: see build.sh
V="-v jbr-a64:/work"; [ -z "$A64_SUB" ] || V="--mount type=volume,src=jbr-a64,dst=/work,volume-subpath=$A64_SUB"
mkdir -p "$O"
docker run --rm --name jbr-$D-copy$VM --platform linux/amd64 $V -v "$O:/o" alpine cp ${OUT_DIR:-/work/rom-out}/initrd-rom.gz /o/initrd-rom$VM.gz || exit 1
: > "$O/vm-rom$VM.log"
mkfs_img() { docker run --rm --name jbr-$D-mkfs$VM --ulimit core=0 --platform linux/amd64 --network none \
  -v "$O:/o" jbr-builder sh -c "truncate -s 2G /o/$1 && mke2fs -q -t ext4 -F /o/$1"; }
APPEND="androidboot.hardware=jbrqemu panic=-1 quiet androidboot.zsec=${SECONDS_Z:-40} print-fatal-signals=1"
if [ $ARCH = x86_64 ]; then
  K=$O/${KERNEL:-bzImage-7.4}; A="console=ttyS0 androidboot.console=ttyS0 androidboot.d2o=1800 $APPEND"; T=${1:-$((${SECONDS_Z:-40} + 200))}
  GPU="-vga none -device virtio-gpu-pci,xres=1280,yres=800 -device virtio-keyboard-pci -device virtio-mouse-pci"
  [ -f "$O/data.pristine.img" ] || mkfs_img data.pristine.img || exit 1
  if [ -n "$KVM" ]; then
    DATA="$O/data.pristine.img" ADB=${ADB_PORT:-6555} QMP=${QMP_PORT:-6655} VMNAME=rom$VM "$R/scripts/a64/kvm.sh" "$K" "$O/initrd-rom$VM.gz" "$A" $T $GPU > "$O/vm-rom$VM.log" 2>&1
  else
    [ -n "$KEEP_DATA" ] && [ -f "$O/data$VM.img" ] || cp -c "$O/data.pristine.img" "$O/data$VM.img"
    qemu-system-x86_64 -M q35 -accel tcg,thread=multi -cpu max -smp ${CPUS:-4} -m ${MEM:-2048} -nographic -no-reboot \
      -drive file="$O/data$VM.img",if=none,id=d0,format=raw -device virtio-blk-pci,drive=d0 \
      -netdev user,id=n0,restrict=on,hostfwd=tcp:127.0.0.1:${ADB_PORT:-6555}-:5555 -device virtio-net-pci,netdev=n0 \
      $GPU -qmp unix:"$O/qmp$VM.sock",server=on,wait=off -kernel "$K" -initrd "$O/initrd-rom$VM.gz" -append "$A" </dev/null > "$O/vm-rom$VM.log" 2>&1 & P=$!
    n=0; while kill -0 $P 2>/dev/null && [ $n -lt $T ]; do sleep 1; n=$((n+1)); done; kill $P 2>/dev/null; wait $P 2>/dev/null
  fi
  tr -d '\r' < "$O/vm-rom$VM.log"; grep -q '^WINTEST PASS' "$O/vm-rom$VM.log"; exit
fi
K=$O/${KERNEL:-Image}; GPU=
if [ -n "$GKI" ]; then   # virtio drivers are modules (appended cpio); no vfb there: virtio-gpu (needs modern virtio-mmio)
  G=$R/artifacts/scratch/a64/gki/$GKI; K=$G/Image; cat "$G/modules.cpio.gz" >> "$O/initrd-rom$VM.gz" || exit 1
  GPU="-global virtio-mmio.force-legacy=false -device virtio-gpu-device,xres=640,yres=480 -qmp unix:$O/qmp$VM.sock,server=on,wait=off"
fi
[ -n "$KEEP_DATA" ] && [ -f "$O/data$VM.img" ] || { rm -f "$O/data$VM.img"; docker run --rm --name jbr-a64-mkfs$VM --ulimit core=0 --platform linux/amd64 --network none \
  -v "$O:/o" jbr-builder sh -c "truncate -s 2G /o/data$VM.img && mke2fs -q -t ext4 -F /o/data$VM.img" || exit 1; }
qemu-system-aarch64 -M virt,gic-version=3 -accel ${ACCEL:-hvf} -cpu ${CPU:-host} -smp ${CPUS:-4} -m ${MEM:-2048} -nographic -no-reboot \
  -drive file="$O/data$VM.img",if=none,id=d0,format=raw -device virtio-blk-device,drive=d0 \
  -netdev user,id=n0,restrict=on,hostfwd=tcp:127.0.0.1:${ADB_PORT:-6555}-:5555 -device virtio-net-device,netdev=n0 \
  $GPU -kernel "$K" -initrd "$O/initrd-rom$VM.gz" \
  -append "console=ttyAMA0 androidboot.hardware=jbrqemu androidboot.console=ttyAMA0 panic=-1 quiet fbcon=map:1 video=vfb:640x480-16 vfb.videomemorysize=8388608 video=640x480-16 androidboot.zsec=${SECONDS_Z:-40} print-fatal-signals=1" \
  </dev/null > "$O/vm-rom$VM.log" 2>&1 & P=$!
n=0; while kill -0 $P 2>/dev/null && [ $n -lt ${1:-$((${SECONDS_Z:-40} + 200))} ]; do sleep 1; n=$((n+1)); done
kill $P 2>/dev/null; wait $P 2>/dev/null
tr -d '\r' < "$O/vm-rom$VM.log"
grep -q '^WINTEST PASS' "$O/vm-rom$VM.log"
