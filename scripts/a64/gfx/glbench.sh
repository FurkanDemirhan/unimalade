# glbench.c against the NDK's EGL/GLES stubs (at run time: 4.2.2's libEGL) -> /o/out/glbench (x86_64: glbench-x86_64, the PC image's jbr-gltest)
. /w/scripts/a64/gfx/env.sh
mkdir -p /o/out; $T/bin/cc -O2 -fPIE -pie /w/scripts/a64/gfx/glbench.c -lEGL -lGLESv2 -o /o/out/glbench$S && llvm-strip-19 /o/out/glbench$S
