#!/bin/sh
# Host script: the ROM initramfs built with A64_GFX=1 + Mesa -> OUT/initrd-rom.gz in volume jbr-a64. Then boot it with
#   OUT_DIR=/work/gfx/out GKI=<build>/kernel_aarch64 VM=-gfx scripts/a64/rom/run-rom.sh   (corpus.py the same way)
# env: BASE=/work/gfx/rom-out (A64_GFX=1 build)  OUT=/work/gfx/out
#      GFX_DRIVER=zink (default, the VM: Zink on VROOOM, needs vrooom.sh; DRM dumb buffers) or llvmpipe (ashmem, 340 MB less)
#      GFX_PROPS="name=value ..." extra system properties
R=$(cd "$(dirname "$0")/../../.." && pwd)
case "${GFX_DRIVER:-zink}" in
  zink) GFX_PROPS="ro.jbr.gralloc.dmabuf=1 mesa.gallium.driver=zink mesa.libgl.always.software=true $GFX_PROPS" ;;
  llvmpipe) ;;
  *) echo "GFX_DRIVER is zink or llvmpipe"; exit 1 ;;
esac
exec docker run --rm -i --name "jbr-a64-gfx-image$VM" --platform linux/arm64 --ulimit core=0 -v jbr-a64:/work -v "$R:/w:ro" \
  -e BASE="${BASE:-/work/gfx/rom-out}" -e OUT="${OUT:-/work/gfx/out}" -e GFX_PROPS="$GFX_PROPS" jbr-a64-gfx sh -es <<'IN'
M=/work/gfx/mesa-dest/system/lib; T=$(mktemp -d /tmp/gfx.XXXXXX); chmod 755 $T; cd $T
zcat $BASE/initrd-rom.gz | cpio -idm --quiet
mkdir -p system/lib/egl $OUT
for f in $M/*.so; do case $f in *_mesa.so) d=system/lib/egl;; *) d=system/lib;; esac; cp $f $d/; llvm-strip-19 $d/$(basename $f); done
# the zink driver's Vulkan library, when built (scripts/a64/gfx/vrooom.sh)
case "$GFX_PROPS" in *zink*) cp /work/gfx/vk-dest/*.so system/lib/;; esac   # not by default: apps would find a libvulkan.so without WSI
printf '0 0 android\n0 1 mesa\n' > system/lib/egl/egl.cfg
# gles=1: or the 4.2.2 loader picks libagl because of ro.kernel.qemu=1. no.kms.swrast: software rendering into the gralloc
# buffers as they are (ashmem), no DRM device in app processes.
for p in ro.kernel.qemu.gles=1 ro.jbr.gfx=1 ro.opengles.version=131072 mesa.android.no.kms.swrast=true $GFX_PROPS; do
  echo "$p" >> system/build.prop
done
# every symbol Mesa imports must exist in this image (built against API 25 stubs, run on 4.2.2 + bionic 5.1)
L="system/lib/egl/*_mesa.so system/lib/libgallium*.so $(ls system/lib/libvulkan*.so system/lib/libnativewindow.so 2>/dev/null || true)"; miss=0
llvm-nm-19 -D --defined-only $L system/lib/lib[cmz].so system/lib/libdl.so system/lib/liblog.so system/lib/libsync.so system/lib/libhardware.so \
  2>/dev/null | awk 'NF==3{sub(/@.*/,"",$3); print $3}' | sort -u > /tmp/have
for s in $(llvm-nm-19 -D --undefined-only $L | awk '$1=="U"{sub(/@.*/,"",$2); print $2}' | sort -u | comm -23 - /tmp/have); do
  echo "MISSING SYMBOL $s"; miss=1; done
[ $miss = 0 ]
find . | cpio -o -H newc -R 0:0 --quiet | gzip -1 > $OUT/initrd-rom.gz
ls -l $OUT/initrd-rom.gz system/lib/egl system/lib/libgallium*.so
IN
