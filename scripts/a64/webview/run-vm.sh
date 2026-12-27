#!/bin/sh
# Host script: one arm64 VM with the WebView image, left running (adb connect 127.0.0.1:${ADB_PORT}). Prints the qemu PID.
# usage: run-vm.sh [NAME]     env: ADB_PORT (6950), NET=1: the guest may reach the network (default: no, restrict=on),
# MEM (2560), IMAGE (/work/wv/out), GKI (17326263/kernel_aarch64). Stop it with: kill <pid>.
R=$(cd "$(dirname "$0")/../../.." && pwd); N=${1:-wv}; O=$R/artifacts/cromite-webview/vm; mkdir -p "$O"
G=$R/artifacts/scratch/a64/gki/${GKI:-17326263/kernel_aarch64}; P=${ADB_PORT:-6950}
docker run --rm --name "jbr-a64-wv-vmprep-$N" --platform linux/amd64 --ulimit core=0 --network none -v jbr-a64:/work:ro -v "$O:/o" jbr-builder \
  sh -c "cp ${IMAGE:-/work/wv/out}/initrd-rom.gz /o/initrd-$N.gz && rm -f /o/data-$N.img && truncate -s 2G /o/data-$N.img && mke2fs -q -t ext4 -F /o/data-$N.img" || exit 1
cat "$G/modules.cpio.gz" >> "$O/initrd-$N.gz"; rm -f "$O/qmp-$N.sock"
RS=on; [ -z "$NET" ] || RS=off
nohup qemu-system-aarch64 -M virt,gic-version=3 -accel hvf -cpu host -smp ${CPUS:-4} -m ${MEM:-2560} -nographic -no-reboot \
  -drive file="$O/data-$N.img",if=none,id=d0,format=raw -device virtio-blk-device,drive=d0 \
  -netdev user,id=n0,restrict=$RS,hostfwd=tcp:127.0.0.1:$P-:5555 -device virtio-net-device,netdev=n0 \
  -global virtio-mmio.force-legacy=false -device virtio-gpu-device,xres=640,yres=480 -qmp unix:"$O/qmp-$N.sock",server=on,wait=off \
  -kernel "$G/Image" -initrd "$O/initrd-$N.gz" \
  -append "console=ttyAMA0 androidboot.hardware=jbrqemu androidboot.console=ttyAMA0 panic=-1 quiet androidboot.zsec=100000 print-fatal-signals=1" \
  </dev/null > "$O/vm-$N.log" 2>&1 &
echo $!
