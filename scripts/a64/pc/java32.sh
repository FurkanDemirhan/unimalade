#!/bin/sh
# Host script: the 32-bit qemu_arm Java parts from today's aosp-art, without writing to jbr-out-art. The converter takes
# framework-res, the apps and the unconverted classes from them. Volume jbr-x64-o32 = overlay over jbr-out-art (read), upper
# layer in jbr-a64 (x64/pc/o32). Then: OUT32=jbr-x64-o32 M4=... scripts/a64/rom/java.sh and build.sh.    env J=jobs (4)
# Nobody should be building into jbr-out-art meanwhile (overlayfs: a changing lower layer is undefined; rerun if in doubt).
R=$(cd "$(dirname "$0")/../../.." && pwd); V=/var/lib/docker/volumes
if ! docker volume inspect jbr-x64-o32 >/dev/null 2>&1; then
  docker run --rm -v jbr-a64:/a alpine mkdir -p /a/x64/pc/o32/up /a/x64/pc/o32/wd || exit 1
  docker volume create --driver local --opt type=overlay --opt device=overlay \
    --opt o=lowerdir=$V/jbr-out-art/_data,upperdir=$V/jbr-a64/_data/x64/pc/o32/up,workdir=$V/jbr-a64/_data/x64/pc/o32/wd jbr-x64-o32 >/dev/null || exit 1
fi
exec docker run --rm --platform linux/amd64 --name jbr-x64-java32 --ulimit core=0 --cpus ${J:-4} \
  -v "$R/aosp-art:/work/src:ro" -v jbr-x64-o32:/work/src/out -v "$R/ref:/work/ref:ro" -v "$R/patches:/work/patches:ro" \
  -v "$R/scripts:/work/scripts:ro" -v "$R/kernel:/work/kernel:ro" -v "$R/tools/j1:/opt/j1:ro" jbr-builder sh -c '
  USE_CCACHE=0 JBR_LUNCH=jbr_qemu_arm-eng JBR_JOBS='"${J:-4}"' /work/scripts/jbr-make systemimage > /work/src/out/x64-java32.log 2>&1; rc=$?
  grep -nE ": error|error [0-9]+:|^make: \*\*\*|No rule" /work/src/out/x64-java32.log | cut -c1-260 | head -20; echo "java32 rc=$rc"; exit $rc'
