#!/bin/bash
# Inside the container, after setup.sh: build the native modules of the arm64 system with the 4.2.2 build system.
# usage: inner-build.sh [make args]   (default: the module names in goals.txt)   J=jobs
ulimit -c 0
ARCH=${ARCH:-arm64}; P=qemu_$ARCH
export BUILD_HOST_64bit=1 WITH_HOST_DALVIK=false WITH_DEXPREOPT=false DISABLE_DEXPREOPT=true LC_ALL=C.UTF-8 OUT_DIR=${OUT_DIR:-/work/rom-out}
# host acp is not built here: copied from the 32-bit build (see docs/spikes/A64-boot.md)
mkdir -p $OUT_DIR/host/linux-x86/bin; [ -x $OUT_DIR/host/linux-x86/bin/acp ] || cp /work/rom-out/host/linux-x86/bin/acp $OUT_DIR/host/linux-x86/bin/
MODS=$(sed 's/#.*//' /w/scripts/a64/rom/modules.txt)
[ -z "$A64_GFX" ] || MODS="$MODS frameworks/base/libs/hwui"
WV="external/jbr-dlext frameworks/base/native/webview/plat_support"
[ -z "$A64_WEBVIEW" ] || MODS="$MODS $WV"
MODS="$MODS system/core/libnl_2 jbr-a64/wifi"   # wpa_supplicant (phones and PCs)
# A64_BT=j7: Broadcom Bluetooth for the board jbr-a64/bt/j7 (bluedroid, its vendor library, the app's native part)
if [ -n "$A64_BT" ]; then
  MODS="$MODS external/tinyxml2 external/bluetooth/bluedroid device/common/libbt packages/apps/Bluetooth/jni frameworks/base/cmds/bootanimation"
  export BOARD_HAVE_BLUETOOTH_BCM=true BOARD_BLUETOOTH_BDROID_BUILDCFG_INCLUDE_DIR=jbr-a64/bt/$A64_BT BOARD_CUSTOM_BT_CONFIG=jbr-a64/bt/$A64_BT/vnd.txt
fi
cd /aosp && . build/envsetup.sh >/dev/null 2>&1 && lunch jbr_$P-eng >/dev/null || exit 1
export ONE_SHOT_MAKEFILE="$(for d in $MODS; do printf '%s ' $d/Android.mk; done)"
GOALS=$(sed 's/#.*//' /w/scripts/a64/rom/goals.txt)
[ -z "$A64_GFX" ] || GOALS="$GOALS system/lib/libhwui.so"
[ -z "$A64_WEBVIEW" ] || for l in jbrdlext binder_ndk aaudio mediandk webviewchromium_plat_support; do GOALS="$GOALS system/lib/lib$l.so"; done
for g in bin/wpa_supplicant bin/wpa_cli; do GOALS="$GOALS system/$g"; done
[ -z "$A64_BT" ] || for g in lib/hw/bluetooth.default.so vendor/lib/libbt-vendor.so lib/libbluetooth_jni.so lib/libbt-hci.so lib/libbt-utils.so lib/libpower.so \
  bin/iptables bin/ip6tables bin/mdnsd bin/bootanimation; do GOALS="$GOALS system/$g"; done   # the phone's set: Bluetooth, netd's tools, start screen
[ $# -gt 0 ] || set -- $(for g in $GOALS; do echo $OUT_DIR/target/product/$P/$g; done)
make -k -j${J:-4} "$@" > $OUT_DIR/build.log 2>&1
rc=$?
grep -E " error:|Error [0-9]|: undefined reference|No rule to make|\*\*\*" $OUT_DIR/build.log | cut -c1-250 | head -${H:-30}
python3 /w/scripts/a64/rom/truncation.py $OUT_DIR/build.log /aosp || rc=1
echo "make rc=$rc"; exit $rc
