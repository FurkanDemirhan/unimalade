#!/bin/sh
# Host script: glprobe + stand-in libnativewindow.so + the newer linker/libc (scripts/a64/webview/build-bionic.sh) into
# artifacts/devices/j7/mali (git-ignored). The Mali library itself: artifacts/devices/src/exynos-vendor/mali (see docs).
R=$(cd "$(dirname "$0")/../../../.." && pwd); O=$R/artifacts/devices/j7/mali; mkdir -p "$O"
docker run --rm -i --name jbr-apps-mali --platform linux/arm64 --ulimit core=0 --network none -v jbr-a64:/work:ro \
  -v "$R/scripts/a64/devices/mali:/s:ro" -v "$O:/o" jbr-a64-gfx sh -es <<'IN'
L=/work/out/lib
gcc -O2 -w -fPIC -fno-builtin -ffreestanding -fno-stack-protector -nostdlib -shared -Wl,-soname,libnativewindow.so -Wl,--hash-style=both -o /o/libnativewindow.so /s/shim.c $L/libc.so   # DT_NEEDED libc: the linker looks only there
gcc -O2 -w -fPIE -pie -fno-builtin -ffreestanding -fno-stack-protector -nostdlib -Wl,--hash-style=both -Wl,--allow-shlib-undefined \
  -Wl,--dynamic-linker=/data/local/tmp/mali/linker64 -o /o/glprobe $L/crtbegin_dynamic.o /s/glprobe.c $L/libc.so $L/libdl.so $L/crtend_android.o
cp /work/wv/user/bin/linker64 /work/wv/user/lib/libc.so /o/
ls -l /o
IN
