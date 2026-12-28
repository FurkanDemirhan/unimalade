# Mesa 26.3.3 for the target -> /work/mesa-dest (libraries: /system/lib). Android platform, API 25 code paths (ANativeWindow
# function table, no AHardwareBuffer), stub libs only at link time: at run time 4.2.2's libhardware, libcutils, liblog, libsync.
. /w/scripts/a64/gfx/env.sh
V=26.3.3; SRC=/work/mesa-$V; D=/work/mesa-dest$S; B=/work/mesa-build$S
[ -d $SRC ] || { tar -C /work -xf /o/dl/mesa-$V.tar.xz; patch -d $SRC -p1 < /w/scripts/a64/gfx/mesa.patch; }
if [ -n "$S" ] && [ ! -f /work/host-x86/.done ]; then   # build-machine tools iris needs
  meson setup /work/mesa-host-intel $SRC --wipe --prefix=/work/host-x86 --buildtype=release -Dplatforms= -Dglx=disabled -Degl=disabled -Dgbm=disabled \
    -Dopengl=false -Dgallium-drivers=iris -Dvulkan-drivers= -Dmesa-clc=enabled -Dinstall-mesa-clc=true -Dprecomp-compiler=enabled \
    -Dinstall-precomp-compiler=true -Dshared-llvm=enabled -Dlibunwind=disabled -Dvalgrind=disabled >/work/mesa-host-intel.log 2>&1 \
    || { tail -30 /work/mesa-host-intel.log; exit 1; }
  ninja -C /work/mesa-host-intel -j$J install >>/work/mesa-host-intel.log 2>&1 || { grep -m20 -E "error:|FAILED" /work/mesa-host-intel.log; exit 1; }
  touch /work/host-x86/.done
fi
if [ -z "$S" ] && [ ! -x /work/host/bin/panfrost_compile ]; then   # build-machine tools panfrost needs (precompiled OpenCL kernels)
  meson setup /work/mesa-host $SRC --wipe --prefix=/work/host --buildtype=release -Dplatforms= -Dglx=disabled -Degl=disabled -Dgbm=disabled \
    -Dopengl=false -Dgallium-drivers=panfrost -Dvulkan-drivers= -Dtools=panfrost -Dmesa-clc=enabled -Dinstall-mesa-clc=true \
    -Dprecomp-compiler=enabled -Dinstall-precomp-compiler=true -Dshared-llvm=enabled -Dlibunwind=disabled -Dvalgrind=disabled >/work/mesa-host.log 2>&1 \
    || { tail -30 /work/mesa-host.log; exit 1; }
  ninja -C /work/mesa-host -j$J src/compiler/clc/mesa_clc src/compiler/spirv/vtn_bindgen2 src/panfrost/clc/panfrost_compile >>/work/mesa-host.log 2>&1 \
    || { grep -m20 -E "error|FAILED" /work/mesa-host.log; exit 1; }
  mkdir -p /work/host/bin; cp /work/mesa-host/src/compiler/clc/mesa_clc /work/mesa-host/src/compiler/spirv/vtn_bindgen2 /work/mesa-host/src/panfrost/clc/panfrost_compile /work/host/bin/
fi
export PATH=/work/host/bin:$PATH; [ -z "$S" ] || export PATH=/work/host-x86/bin:$PATH
CA="-include /w/scripts/a64/gfx/compat.h"
DRIVERS=${DRIVERS:-llvmpipe,softpipe,zink,v3d,vc4,panfrost,virgl}; CLC="-Dmesa-clc=system -Dprecomp-compiler=system"
# x86_64 has no panfrost/v3d/vc4; iris (Intel Gen8 and later), crocus (Gen4 to 7) and nouveau (older NVIDIA) for real PCs. radeonsi (AMD) needs a libelf for the
# target, which this cross build does not have (LLVM's AMDGPU back end and libdrm_amdgpu are built).
[ -z "$S" ] || DRIVERS=llvmpipe,softpipe,zink,virgl,iris,crocus,nouveau
[ -f $B/build.ninja ] || meson setup $B $SRC --cross-file $T/cross.ini --prefix=/system --libdir=lib \
  --buildtype=release -Db_ndebug=true -Dplatforms=android -Dplatform-sdk-version=25 -Dandroid-stub=true -Dandroid-libbacktrace=disabled \
  -Dgallium-drivers=$DRIVERS -Dvulkan-drivers= -Degl=enabled -Dgles1=enabled -Dgles2=enabled -Dopengl=true -Dglx=disabled -Dgbm=disabled \
  -Dglvnd=disabled -Degl-lib-suffix=_mesa -Dgles-lib-suffix=_mesa -Dllvm=enabled -Dshared-llvm=disabled -Dcpp_rtti=false \
  $CLC -Dshader-cache=disabled -Dzstd=disabled -Dexpat=disabled -Dxmlconfig=disabled \
  -Dlibunwind=disabled -Dvalgrind=disabled -Dlmsensors=disabled -Dbuild-tests=false \
  -Dc_args="$CA" -Dcpp_args="$CA" \
  || { tail -30 $B/meson-logs/meson-log.txt; exit 1; }
meson configure $B -Dgallium-drivers=$DRIVERS || exit 1   # a tree set up with another list
ninja -C $B -j$J -k 0 > /work/mesa$S.log 2>&1 || { grep -E "error:|undefined symbol" /work/mesa$S.log | sort -u | head -30 | cut -c1-250; exit 1; }
rm -rf $D; DESTDIR=$D meson install -C $B >/dev/null || exit 1
echo $DRIVERS > $D/drivers   # image.sh: whether there is a driver for a real GPU
rm -rf /o/out/mesa$S; mkdir -p /o/out/mesa$S
find $D/system/lib -name '*.so*' -type f -exec cp {} /o/out/mesa$S/ \;
for f in /o/out/mesa$S/*; do llvm-strip-19 $f; echo "$f $(stat -c %s $f) $(llvm-readelf-19 -d $f | grep -E 'NEEDED|SONAME' | sed 's/.*\[\(.*\)\]/\1/' | tr '\n' ' ')"; done
