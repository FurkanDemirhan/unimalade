# glbench.c against the NDK's EGL/GLES stubs (at run time: 4.2.2's libEGL) -> /o/out/glbench
. /w/scripts/a64/gfx/env.sh
mkdir -p /o/out; $T/bin/cc -O2 -fPIE -pie /w/scripts/a64/gfx/glbench.c -lEGL -lGLESv2 -o /o/out/glbench && llvm-strip-19 /o/out/glbench
