# libdrm 2.4.134, static, for the target -> /work/sys
. /w/scripts/a64/gfx/env.sh
[ -d /work/libdrm-2.4.134 ] || tar -C /work -xf /o/dl/libdrm-2.4.134.tar.xz
# open_memstream is API 23 (bionic 5.1 has none); only AMD modifier names use it
sed -i 's/fp = open_memstream(\(&[a-z_]*\), &size);/fp = NULL; size = 0; (void)\1;/' /work/libdrm-2.4.134/xf86drm.c
# x86_64: what radeonsi and nouveau link against (iris needs none; libdrm_intel would want libpciaccess)
GPU="-Damdgpu=disabled -Dnouveau=disabled"; [ -z "$S" ] || GPU="-Damdgpu=enabled -Dnouveau=enabled"
rm -rf /work/libdrm-build$S
meson setup /work/libdrm-build$S /work/libdrm-2.4.134 --cross-file $T/cross.ini --prefix=$PREFIX --libdir=lib --buildtype=release -Ddefault_library=static \
  -Dintel=disabled -Dradeon=disabled $GPU -Dvmwgfx=disabled -Dfreedreno=disabled -Detnaviv=disabled \
  -Dvc4=enabled -Dman-pages=disabled -Dtests=false -Dcairo-tests=disabled -Dvalgrind=disabled -Dudev=false -Dc_args='-include sys/sysmacros.h' || { tail -30 /work/libdrm-build$S/meson-logs/meson-log.txt; exit 1; }
ninja -C /work/libdrm-build$S -j${1:-1} install && ls $PREFIX/lib
