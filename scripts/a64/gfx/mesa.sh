# Mesa 26.3.3 for the target -> /work/mesa-dest (libraries: /system/lib). Android platform, API 25 code paths (ANativeWindow
# function table, no AHardwareBuffer), stub libs only at link time: at run time 4.2.2's libhardware, libcutils, liblog, libsync.
. /w/scripts/a64/gfx/env.sh
V=26.3.3; S=/work/mesa-$V; D=/work/mesa-dest
[ -d $S ] || { tar -C /work -xf /o/dl/mesa-$V.tar.xz; patch -d $S -p1 < /w/scripts/a64/gfx/mesa.patch; }
if [ ! -x /work/host/bin/panfrost_compile ]; then   # build-machine tools panfrost needs (precompiled OpenCL kernels)
  meson setup /work/mesa-host $S --wipe --prefix=/work/host --buildtype=release -Dplatforms= -Dglx=disabled -Degl=disabled -Dgbm=disabled \
    -Dopengl=false -Dgallium-drivers=panfrost -Dvulkan-drivers= -Dtools=panfrost -Dmesa-clc=enabled -Dinstall-mesa-clc=true \
    -Dprecomp-compiler=enabled -Dinstall-precomp-compiler=true -Dshared-llvm=enabled -Dlibunwind=disabled -Dvalgrind=disabled >/work/mesa-host.log 2>&1 \
    || { tail -30 /work/mesa-host.log; exit 1; }
  ninja -C /work/mesa-host -j$J src/compiler/clc/mesa_clc src/compiler/spirv/vtn_bindgen2 src/panfrost/clc/panfrost_compile >>/work/mesa-host.log 2>&1 \
    || { grep -m20 -E "error|FAILED" /work/mesa-host.log; exit 1; }
  mkdir -p /work/host/bin; cp /work/mesa-host/src/compiler/clc/mesa_clc /work/mesa-host/src/compiler/spirv/vtn_bindgen2 /work/mesa-host/src/panfrost/clc/panfrost_compile /work/host/bin/
fi
export PATH=/work/host/bin:$PATH
CA="-include /w/scripts/a64/gfx/compat.h"
DRIVERS=${DRIVERS:-llvmpipe,softpipe,zink,v3d,vc4,panfrost,virgl}
[ -f /work/mesa-build/build.ninja ] || meson setup /work/mesa-build $S --cross-file $T/cross.ini --prefix=/system --libdir=lib \
  --buildtype=release -Db_ndebug=true -Dplatforms=android -Dplatform-sdk-version=25 -Dandroid-stub=true -Dandroid-libbacktrace=disabled \
  -Dgallium-drivers=$DRIVERS -Dvulkan-drivers= -Degl=enabled -Dgles1=enabled -Dgles2=enabled -Dopengl=true -Dglx=disabled -Dgbm=disabled \
  -Dglvnd=disabled -Degl-lib-suffix=_mesa -Dgles-lib-suffix=_mesa -Dllvm=enabled -Dshared-llvm=disabled -Dcpp_rtti=false \
  -Dmesa-clc=system -Dprecomp-compiler=system -Dshader-cache=disabled -Dzstd=disabled -Dexpat=disabled -Dxmlconfig=disabled \
  -Dlibunwind=disabled -Dvalgrind=disabled -Dlmsensors=disabled -Dbuild-tests=false \
  -Dc_args="$CA" -Dcpp_args="$CA" \
  || { tail -30 /work/mesa-build/meson-logs/meson-log.txt; exit 1; }
ninja -C /work/mesa-build -j$J -k 0 > /work/mesa.log 2>&1 || { grep -E "error:|undefined symbol" /work/mesa.log | sort -u | head -30 | cut -c1-250; exit 1; }
rm -rf $D; DESTDIR=$D meson install -C /work/mesa-build >/dev/null || exit 1
rm -rf /o/out/mesa; mkdir -p /o/out/mesa
find $D/system/lib -name '*.so*' -type f -exec cp {} /o/out/mesa/ \;
for f in /o/out/mesa/*; do llvm-strip-19 $f; echo "$f $(stat -c %s $f) $(llvm-readelf-19 -d $f | grep -E 'NEEDED|SONAME' | sed 's/.*\[\(.*\)\]/\1/' | tr '\n' ' ')"; done
