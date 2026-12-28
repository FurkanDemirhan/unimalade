#!/bin/sh
# Host script: glprobe + stand-in libnativewindow.so + the gralloc for the Mali library + the newer linker/libc (scripts/a64/webview/build-bionic.sh) into
# artifacts/devices/j7/mali (git-ignored). The Mali library itself: artifacts/devices/src/exynos-vendor/mali (see docs).
R=$(cd "$(dirname "$0")/../../../.." && pwd); O=$R/artifacts/devices/j7/mali; mkdir -p "$O"
docker run --rm -i --name jbr-apps-mali --platform linux/arm64 --ulimit core=0 --network none -v jbr-a64:/work:ro \
  -v "$R/scripts/a64/devices/mali:/s:ro" -v "$O:/o" \
  -v "$R/aosp-4.2.2/hardware/libhardware/include:/hw:ro" -v "$R/aosp-4.2.2/system/core/include:/core:ro" -v "$R/aosp-4.2.2/frameworks/native/opengl/include:/gl:ro" jbr-a64-gfx sh -es <<'IN'
L=/work/out/lib
gcc -O2 -w -fPIC -fno-builtin -ffreestanding -fno-stack-protector -nostdlib -shared -Wl,-soname,libnativewindow.so -Wl,--hash-style=both -o /o/libnativewindow.so /s/shim.c $L/libc.so   # DT_NEEDED libc: the linker looks only there
gcc -O2 -w -fPIE -pie -fno-builtin -ffreestanding -fno-stack-protector -nostdlib -Wl,--hash-style=both -Wl,--allow-shlib-undefined \
  -Wl,--dynamic-linker=/data/local/tmp/mali/linker64 -o /o/glprobe $L/crtbegin_dynamic.o /s/glprobe.c $L/libc.so $L/libdl.so $L/crtend_android.o
# -idirafter: the C library headers are the container's, AOSP's only for HAL types
gcc -O2 -Wall -Wno-unused-parameter -fPIC -fno-builtin -ffreestanding -fno-stack-protector -nostdlib -shared -Wl,-soname,gralloc.exynos7870.so \
  -Wl,--hash-style=both -Wl,--no-undefined -idirafter /hw -idirafter /core -o /o/gralloc.exynos7870.so /s/gralloc_exynos.c $L/libc.so /work/out/lib/liblog.so $(gcc -print-libgcc-file-name)
gcc -O2 -w -fPIE -pie -fno-builtin -ffreestanding -fno-stack-protector -nostdlib -Wl,--hash-style=both -Wl,--allow-shlib-undefined \
  -DANDROID -idirafter /hw -idirafter /core -idirafter /gl -Wl,--dynamic-linker=/system/bin/linker64 -o /o/winprobe $L/crtbegin_dynamic.o /s/winprobe.c \
  $L/libc.so $L/libdl.so /o/libhardware.so /o/libEGL.so $L/crtend_android.o
cp /work/wv/user/bin/linker64 /work/wv/user/lib/libc.so /o/
ls -l /o
IN
