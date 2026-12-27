# Sourced by the build steps: cross toolchain (clang 19 + NDK sysroot, API 22 = bionic 5.1, static libc++) in /work/tc.
set -e
ulimit -c 0
T=/work/tc; API=22; mkdir -p $T/bin $T/res/lib/linux
cp -a /usr/lib/llvm-19/lib/clang/19/include $T/res/ 2>/dev/null || true
cp -a /opt/ndk/rt/*aarch64* $T/res/lib/linux/
FLAGS="--target=aarch64-linux-android$API --sysroot=/opt/ndk/sysroot -resource-dir=$T/res -rtlib=compiler-rt -unwindlib=libunwind -fuse-ld=lld-19 -Wl,--undefined-version -L$T/res/lib/linux/aarch64"
# (no-unused-arguments: a configure check with -Werror=unused-command-line-argument would else fail on the link flags)
printf '#!/bin/sh\nexec clang-19 --start-no-unused-arguments %s --end-no-unused-arguments "$@"\n' "$FLAGS" > $T/bin/cc
printf '#!/bin/sh\nexec clang++-19 --start-no-unused-arguments %s -static-libstdc++ --end-no-unused-arguments "$@"\n' "$FLAGS" > $T/bin/c++
# only the LLVM libraries Mesa uses are built: asked without components, llvm-config would demand all of them
printf '#!/bin/sh\n[ "$*" = --shared-mode ] && exec echo static\nexec /work/llvm-build/bin/llvm-config "$@"\n' > $T/bin/llvm-config
chmod 755 $T/bin/cc $T/bin/c++ $T/bin/llvm-config
PREFIX=/work/sys            # headers and static libraries of the target (libdrm)
cat > $T/cross.ini <<INI
[binaries]
c = '$T/bin/cc'
cpp = '$T/bin/c++'
ar = 'llvm-ar-19'
strip = 'llvm-strip-19'
pkg-config = 'pkg-config'
llvm-config = '$T/bin/llvm-config'
[host_machine]
system = 'android'
cpu_family = 'aarch64'
cpu = 'armv8-a'
endian = 'little'
[properties]
pkg_config_libdir = '$PREFIX/lib/pkgconfig'
needs_exe_wrapper = true
INI
