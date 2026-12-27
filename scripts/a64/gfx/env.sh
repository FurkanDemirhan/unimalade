# Sourced by the build steps: cross toolchain (clang 19 + NDK sysroot, API 22 = bionic 5.1, static libc++) in /work/tc.
# ARCH=x86_64: build directories with the suffix S=-x86_64 next to the arm64 ones; sources and LLVM source tree are shared.
set -e
ulimit -c 0
if [ "$ARCH" = x86_64 ]; then CPU=x86_64; S=-x86_64; CPUF=x86_64; LL=X86; else CPU=aarch64; S=; CPUF=armv8-a; LL=AArch64; fi
T=/work/tc$S; API=22; mkdir -p $T/bin $T/res/lib/linux
cp -a /usr/lib/llvm-19/lib/clang/19/include $T/res/ 2>/dev/null || true
cp -a /opt/ndk/rt/*$CPU* $T/res/lib/linux/
FLAGS="--target=$CPU-linux-android$API --sysroot=/opt/ndk/sysroot -resource-dir=$T/res -rtlib=compiler-rt -unwindlib=libunwind -fuse-ld=lld-19 -Wl,--undefined-version -L$T/res/lib/linux/$CPU"
# (no-unused-arguments: a configure check with -Werror=unused-command-line-argument would else fail on the link flags)
printf '#!/bin/sh\nexec clang-19 --start-no-unused-arguments %s --end-no-unused-arguments "$@"\n' "$FLAGS" > $T/bin/cc
printf '#!/bin/sh\nexec clang++-19 --start-no-unused-arguments %s -static-libstdc++ --end-no-unused-arguments "$@"\n' "$FLAGS" > $T/bin/c++
# only the LLVM libraries Mesa uses are built: asked without components, llvm-config would demand all of them
printf '#!/bin/sh\n[ "$*" = --shared-mode ] && exec echo static\nexec /work/llvm-build%s/bin/llvm-config "$@"\n' "$S" > $T/bin/llvm-config
chmod 755 $T/bin/cc $T/bin/c++ $T/bin/llvm-config
PREFIX=/work/sys$S            # headers and static libraries of the target (libdrm)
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
cpu_family = '$CPU'
cpu = '$CPUF'
endian = 'little'
[properties]
pkg_config_libdir = '$PREFIX/lib/pkgconfig'
needs_exe_wrapper = true
INI
