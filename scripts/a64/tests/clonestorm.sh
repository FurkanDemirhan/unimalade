#!/bin/sh
# Host script: tests/clonestorm.c, static, against the arm64 bionic in volume jbr-a64 (/work/out), run on the container host's
# kernel (no VM). usage: clonestorm.sh [NAME] [N]   NAME = output name in artifacts/scratch/a64/clonestorm (default: new)
# LIBS=/work/out.pre-gki/lib links against another libc.a (the unfixed one)
R=$(cd "$(dirname "$0")/../../.." && pwd); O=$R/artifacts/scratch/a64/clonestorm; mkdir -p "$O"
docker run --rm --name jbr-a64-clonestorm --platform linux/amd64 --ulimit core=0 -e LIBS -v jbr-a64:/work -v "$R:/w:ro" -v "$O:/o" jbr-builder sh -ec '
  B=/work/tree/bionic/libc; L=${LIBS:-/work/out/lib}
  /work/gcc/bin/aarch64-linux-android-gcc -O2 -static -nostdlib -isystem $B/include -isystem $B/kernel/uapi -isystem $B/kernel/uapi/asm-arm64 \
    $L/crtbegin_static.o /w/scripts/a64/tests/clonestorm.c $L/libc.a -lgcc $L/crtend_android.o -o /o/'"${1:-new}" &&
exec docker run --rm --name jbr-a64-clonestorm --platform linux/arm64 --network none --ulimit core=0 -v "$O:/o:ro" alpine /o/${1:-new} ${2:-200000}
