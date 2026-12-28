#!/bin/sh
# Host script: the ROM initramfs built with A64_GFX=1 + Mesa -> OUT/initrd-rom.gz in volume jbr-a64. Then boot it with
#   OUT_DIR=/work/gfx/out GKI=<build>/kernel_aarch64 VM=-gfx scripts/a64/rom/run-rom.sh   (corpus.py the same way)
# env: BASE=/work/gfx/rom-out (A64_GFX=1 build)  OUT=/work/gfx/out
#      ARCH=x86_64: BASE and OUT default to /work/x64/gfx/{rom-out,out}; 1280x800 and a navigation bar
#      GFX_DRIVER=zink (default, the VM: Zink on VROOOM, needs vrooom.sh; DRM dumb buffers) or llvmpipe (ashmem, 340 MB less)
#      GFX_PROPS="name=value ..." extra system properties
R=$(cd "$(dirname "$0")/../../.." && pwd)
S=; W=/work/gfx; [ "${ARCH:-arm64}" != x86_64 ] || { S=-x86_64; W=/work/x64/gfx
  # a PC: 1280x800, and a navigation bar on screen (no hardware Back/Home keys)
  # windows with title bar, split screen and taskbar (AC251) are on for this target
  GFX_PROPS="ro.jbr.drm.mode=1280x800 qemu.hw.mainkeys=0 persist.sys.jbr_windows=1 $GFX_PROPS"; }
case "${GFX_DRIVER:-zink}" in
  zink) GFX_PROPS="ro.jbr.gralloc.dmabuf=1 mesa.gallium.driver=zink mesa.libgl.always.software=true $GFX_PROPS" ;;
  llvmpipe) ;;
  *) echo "GFX_DRIVER is zink or llvmpipe"; exit 1 ;;
esac
exec docker run --rm -i --name "jbr-a64-gfx-image$VM" --platform linux/arm64 --ulimit core=0 -v jbr-a64:/work -v "$R:/w:ro" \
  -e S="$S" -e BASE="${BASE:-$W/rom-out}" -e OUT="${OUT:-$W/out}" -e GFX_PROPS="$GFX_PROPS" jbr-a64-gfx sh -es <<'IN'
M=/work/gfx/mesa-dest$S/system/lib; T=$(mktemp -d /tmp/gfx.XXXXXX); chmod 755 $T; cd $T
zcat $BASE/initrd-rom.gz | cpio -idm --quiet
mkdir -p system/lib/egl $OUT
# the kernel drivers this Mesa can draw for (pc/stage1.sh)
# pc/gpu.sh: the drivers whose GPU may draw, after jbr-gltest. i915 only: gralloc's buffers are dumb buffers, plain memory there;
# virtio-gpu (virgl) wants them in the right shape, nouveau is untried. jbr.gl=hw forces the others.
G=; ! grep -q iris $M/../../drivers 2>/dev/null || G=i915; ! grep -q radeonsi $M/../../drivers 2>/dev/null || G=$G,amdgpu
[ -z "$G" ] || GFX_PROPS="$GFX_PROPS ro.jbr.mesa.gpu=$G"
for f in $M/*.so; do case $f in *_mesa.so) d=system/lib/egl;; *) d=system/lib;; esac; cp $f $d/; llvm-strip-19 $d/$(basename $f); done
# the zink driver's Vulkan library, when built (scripts/a64/gfx/vrooom.sh)
case "$GFX_PROPS" in *zink*) cp /work/gfx/vk-dest$S/*.so system/lib/;; esac   # not by default: apps would find a libvulkan.so without WSI
[ -z "$S" ] || cp /w/artifacts/scratch/a64/gfx/out/glbench$S system/bin/jbr-gltest   # gfx/glbench.sh: the PC's GPU test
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
