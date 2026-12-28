#!/bin/sh
# Host script: the x86_64 boot image, compiled once for x86-disk.sh instead of at every boot. ART cannot run dex2oat under
# Rosetta or qemu-user (it finds the wrong main stack), so a VM of the image compiles it as it always does and adb fetches it
# -> artifacts/scratch/x64/boot/{boot.art,boot.oat,inputs.sha256}. x86-disk.sh uses them only while the jars and ART match.
# usage: scripts/a64/x86-bootimage.sh      after scripts/a64/gfx/image.sh. KVM=1: on the KVM machine (about 1 minute), else
# emulated here (about 4). env: ADB_PORT (6579), OUT_DIR (/work/gfx/out)
R=$(cd "$(dirname "$0")/../.." && pwd); O=$R/artifacts/scratch/x64/boot; S=127.0.0.1:${ADB_PORT:-6579}; mkdir -p "$O"
rm -f "$O/boot.art" "$O/boot.oat" "$O/inputs.sha256"
ARCH=x86_64 A64_SUB=x64 VM=-bootimg ADB_PORT=${ADB_PORT:-6579} QMP_PORT=6679 OUT_DIR=${OUT_DIR:-/work/gfx/out} SECONDS_Z=1800 \
  "$R/scripts/a64/rom/run-rom.sh" 900 > "$O/vm.log" 2>&1 & P=$!
n=0; until adb connect $S >/dev/null 2>&1 && [ "$(adb -s $S shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ]; do
  kill -0 $P 2>/dev/null && [ $n -lt 170 ] || { echo "VM did not boot, see $O/vm.log"; kill $P 2>/dev/null; exit 1; }
  sleep 5; n=$((n+1)); done
adb -s $S shell 'cd /system; /sbin/busybox sha256sum framework/*.jar lib/libart.so lib/libart-compiler.so' | tr -d '\r' > "$O/inputs.sha256"
# compressed: adb through ssh to the KVM machine moves a few MB a minute
rc=0; for f in boot.art boot.oat; do
  adb -s $S shell "/sbin/busybox gzip -c /system/framework/x86_64/$f > /data/$f.gz" && adb -s $S pull /data/$f.gz "$O/$f.gz" >/dev/null && gunzip -f "$O/$f.gz" || rc=1; done
adb -s $S shell /sbin/busybox poweroff -f >/dev/null 2>&1; adb disconnect $S >/dev/null; wait $P
[ $rc = 0 ] && [ -s "$O/boot.oat" ] && ls -l "$O" || { echo "no boot image"; exit 1; }
