#!/bin/sh
# Host script: the APKs of the 64-bit images, once (and after a change to aosp-art's apps). The 32-bit Java build of the apps and
# framework-res again with every screen density (the qemu product keeps mdpi only; old resource ids stay), into the overlay volume
# jbr-apps-o32 over jbr-out-art (read only). Plus our small browser (arm64: it needs the modern web view). About 15 minutes (COLLECT_ONLY=1: only the
# copy and the browser).
# Result: apps/apks and x64/apps/apks in volume jbr-a64 (rom/apps.sh puts them into the images).
# OVERLAY=DIR (in scripts/) OUT=DIR (in the volume) N=name: only framework-res and the launcher, with a device's resource
# overlay (the J7: scripts/a64/devices/j7-config/overlay, OUT=apps/j7/apks, which mkimage.sh takes).
R=$(cd "$(dirname "$0")/../../.." && pwd); V=/var/lib/docker/volumes
# N=name: another overlay (a new one after a full 32-bit build: the old upper layer would hide newer files)
N=${N:-o32}
if ! docker volume inspect jbr-apps-$N >/dev/null 2>&1; then
  docker run --rm --name jbr-apps-mkdir --network none -v jbr-a64:/a alpine mkdir -p /a/apps/$N/up /a/apps/$N/wd || exit 1
  docker volume create --driver local --opt type=overlay --opt device=overlay \
    --opt o=lowerdir=$V/jbr-out-art/_data,upperdir=$V/jbr-a64/_data/apps/$N/up,workdir=$V/jbr-a64/_data/apps/$N/wd jbr-apps-$N >/dev/null || exit 1
fi
M="framework-res BackupRestoreConfirmation Development SharedStorageBackup SpeechRecorder VpnDialogs Gallery2 Music LatinIME OpenWnn PinyinIME Email Exchange2 DocumentsUI ExternalStorageProvider DownloadProviderUi SoundRecorder LiveWallpapers LiveWallpapersPicker Galaxy4 HoloSpiralWallpaper MagicSmokeWallpapers NoiseField PhaseBeam VisualizationWallpapers PhotoTable BasicDreams MusicFX QuickSearchBox Provision PicoTts Calculator Calendar Contacts DeskClock Launcher2 Settings SystemUI HTMLViewer CertInstaller PackageInstaller DownloadProvider"
OVL=
if [ -n "$OVERLAY" ]; then
  [ -n "$OUT" ] || { echo "OVERLAY= needs OUT= (the other images take apps/apks)"; exit 1; }
  M="framework-res Launcher2"; OVL=DEVICE_PACKAGE_OVERLAYS=/work/scripts/${OVERLAY#scripts/}
fi
[ -n "$COLLECT_ONLY" ] || docker run --rm --platform linux/amd64 --name jbr-apps-apks --ulimit core=0 --cpus ${J:-2} \
  -v "$R/aosp-art:/work/src:ro" -v jbr-apps-$N:/work/src/out -v "$R/ref:/work/ref:ro" -v "$R/patches:/work/patches:ro" \
  -v "$R/scripts:/work/scripts:ro" -v "$R/kernel:/work/kernel:ro" -v "$R/tools/j1:/opt/j1:ro" -e M="$M" -e OVL="$OVL" jbr-builder sh -c '
  for m in $M; do rm -rf /work/src/out/target/common/obj/APPS/${m}_intermediates /work/src/out/target/product/qemu_arm/obj/APPS/${m}_intermediates; done
  USE_CCACHE=0 JBR_LUNCH=jbr_qemu_arm-eng JBR_JOBS='"${J:-2}"' /work/scripts/jbr-make $M PRODUCT_AAPT_CONFIG= PRODUCT_AAPT_PREF_CONFIG= $OVL > /work/src/out/apps-build.log 2>&1; rc=$?
  grep -nE ": error|error [0-9]+:|^make: \*\*\*|No rule|No such" /work/src/out/apps-build.log | cut -c1-260 | head -20; tail -5 /work/src/out/apps-build.log; echo "apps rc=$rc"; exit $rc' || exit 1
exec docker run --rm -i --platform linux/amd64 --name jbr-apps-collect --ulimit core=0 --network none -v jbr-a64:/work \
  -v jbr-apps-$N:/a:ro -e OUT="$OUT" -e M="$M" -v jbr-out-art:/o:ro -v "$R:/w:ro" -v "$R/tools/j1:/opt/j1:ro" jbr-builder bash -es <<'IN'
export LD_LIBRARY_PATH=/o/host/linux-x86/lib
J=/opt/j1/jdk17-x64/bin; H=/o/host/linux-x86; C=/o/target/common/obj/JAVA_LIBRARIES; B=/w/scripts/a64/rom/browser; T=$(mktemp -d)
CP=$C/framework_intermediates/classes.jar:$C/core_intermediates/classes.jar
mkdir -p $T/cls $T/res/drawable-mdpi $T/res/drawable-hdpi $T/res/drawable-xhdpi $T/res/drawable-xxhdpi
for d in mdpi hdpi xhdpi xxhdpi; do cp /w/aosp-art/packages/apps/Browser/res/mipmap-$d/ic_launcher_browser.png $T/res/drawable-$d/icon.png; done
$J/javac --release 8 -nowarn -Xlint:none -cp $CP -d $T/cls $(find $B/src -name '*.java')
(cd $T/cls && $J/jar cf $T/classes.jar .)
$J/java -cp /opt/j1/r8.jar com.android.tools.r8.D8 --min-api 17 --lib /opt/j1/jdk17-x64 --classpath $C/framework_intermediates/classes.jar --lib $C/core_intermediates/classes.jar --output $T $T/classes.jar
$H/bin/aapt package -f -M $B/AndroidManifest.xml -S $T/res -I /a/target/product/qemu_arm/system/framework/framework-res.apk -F $T/a.apk
(cd $T && $H/bin/aapt add a.apk classes.dex >/dev/null)
$J/java -jar $H/framework/signapk.jar /w/aosp-art/build/target/product/security/testkey.x509.pem /w/aosp-art/build/target/product/security/testkey.pk8 $T/a.apk $T/Browser.apk
if [ -n "$OUT" ]; then
  mkdir -p /work/$OUT
  for m in $M; do f=app/$m.apk; [ $m != framework-res ] || f=framework/$m.apk; cp /a/target/product/qemu_arm/system/$f /work/$OUT/; done
  ls -l /work/$OUT; exit 0
fi
for d in /work/apps/apks /work/x64/apps/apks; do
  rm -rf $d; mkdir -p $d
  for m in $(sed -n 's/^M="\(.*\)"$/\1/p' /w/scripts/a64/rom/apps-apks.sh); do
    [ $m = framework-res ] && continue
    cp /a/target/product/qemu_arm/system/app/$m.apk $d/
  done
  cp /a/target/product/qemu_arm/system/framework/framework-res.apk $d/framework-res.apk; cp $T/Browser.apk $d/
done
ls /work/apps/apks | wc -l; du -sh /work/apps/apks
IN
