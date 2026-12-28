#!/bin/sh
# Host script: the decisions of gpu.sh (hardware or software drawing) with a fake /sys and GPU test, in a busybox container.
R=$(cd "$(dirname "$0")" && pwd)
exec docker run --rm -i --network none -v "$R:/pc:ro" busybox:latest sh -s <<'IN'
mkdir -p /f/sys/class/drm/card1-eDP-1 /f/sys/class/drm/card1/device /f/drv/i915 /f/drv/other
echo connected > /f/sys/class/drm/card1-eDP-1/status; ln -s /f/drv/i915 /f/sys/class/drm/card1/device/driver
printf '#!/bin/sh\necho "GL_RENDERER Mesa Intel(R) UHD Graphics 600"\n' > /f/good
printf '#!/bin/sh\necho "GL_RENDERER llvmpipe (LLVM)"\n' > /f/sw
printf '#!/bin/sh\nexit 1\n' > /f/bad
printf '#!/bin/sh\nexec sleep 20\n' > /f/hang
chmod 755 /f/good /f/sw /f/bad /f/hang
fail=0
run() {   # expected-GL test cmdline tries
  rm -rf /f/data /f/prop; mkdir -p /f/data/jbr; printf 'ro.jbr.mesa.gpu=i915\nmesa.gallium.driver=zink\n' > /f/prop
  [ -z "$4" ] || echo $4 > /f/data/jbr/gpu-tries
  echo "$3" > /f/cmdline
  got=$(SYS=/f/sys DATA=/f/data P=/f/prop GLTEST=$2 LIMIT=3 b=/bin/busybox CMDLINE=/f/cmdline sh -c 'say() { echo "$*"; }; disk=; . /pc/gpu.sh' 2>&1)
  case $got in "GL: $1 "*) echo "ok   $1: $got";; *) echo "FAIL want $1: $got"; fail=1;; esac
  if [ $1 = hw ]; then grep -q '^ro.jbr.fb.flip=1' /f/prop && ! grep -q zink /f/prop || { echo "FAIL hw properties"; fail=1; }
  else grep -q '^mesa.android.no.kms.swrast=true' /f/prop && ! grep -q zink /f/prop || { echo "FAIL soft properties"; fail=1; }; fi
}
run hw /f/good ""
run soft /f/sw ""
run soft /f/bad ""
run soft /f/hang ""
run soft /f/good "jbr.gl=soft"
run hw /f/bad "jbr.gl=hw"
run soft /f/good "" 2
rm /f/sys/class/drm/card1/device/driver; ln -s /f/drv/other /f/sys/class/drm/card1/device/driver
run soft /f/good ""
exit $fail
IN
