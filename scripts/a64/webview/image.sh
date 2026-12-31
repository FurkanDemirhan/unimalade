#!/bin/sh
# Host script: an arm64 image that hosts Cromite's SystemWebView. Takes a ROM image built with A64_WEBVIEW=1 (and A64_GFX=1,
# through gfx/image.sh), adds the linker and libc of build-bionic.sh, libjbrdlext for zygote and the WebView package.
# usage: scripts/a64/webview/image.sh        env: IN=/work/wv/gfx-out OUT=/work/wv/out (volume jbr-a64), WV_OFF=1: property off
# The APK is Cromite's official arm64_SystemWebView.apk (GPL-3.0, docs/CROMITE.md) in artifacts/cromite-webview/dl; it goes
# into images only, never into the repository. Its lib/ entries are dropped (4.2.2 extracts no libraries of system apps)
# and it is signed again with the AOSP test key: the release has only a v2 signature, and 4.2.2 reads only v1 (JAR).
# Then zipalign: ICU maps icudtl.dat out of the APK and fails on an unaligned one (no line breaking, crashes).
R=$(cd "$(dirname "$0")/../../.." && pwd); APK=$R/artifacts/cromite-webview/dl/arm64_SystemWebView.apk
echo "dcb233a86d58ca922f8aa08dd4216c9158450866286d727a1358e502e935baa3  $APK" | shasum -a 256 -c - || exit 1
S=$R/artifacts/cromite-webview/signed
if [ ! -f "$S/webview.apk" ]; then
  mkdir -p "$S"
  python3 -I - "$APK" "$S/nolib.apk" <<'PY' || exit 1
import sys, zipfile
src, dst = zipfile.ZipFile(sys.argv[1]), zipfile.ZipFile(sys.argv[2], "w")
for i in src.infolist():
    if not i.filename.startswith("lib/"):
        dst.writestr(i, src.read(i.filename))
PY
  docker run --rm --name "jbr-a64-wv-sign$VM" --platform linux/amd64 --ulimit core=0 --network none -v jbr-out-art:/o:ro \
    -v "$R/tools/j1:/opt/j1:ro" -v "$R/aosp-art/build/target/product/security:/keys:ro" -v "$S:/s" jbr-builder \
    sh -c 'LD_LIBRARY_PATH=/o/host/linux-x86/lib /opt/j1/jdk17-x64/bin/java -jar /o/host/linux-x86/framework/signapk.jar /keys/testkey.x509.pem /keys/testkey.pk8 /s/nolib.apk /s/unaligned.apk && /o/host/linux-x86/bin/zipalign -f 16 /s/unaligned.apk /s/webview.apk && rm /s/unaligned.apk' || exit 1
  rm "$S/nolib.apk"
fi
exec docker run --rm -i --name "jbr-a64-wv-image$VM" --platform linux/arm64 --ulimit core=0 --network none -v jbr-a64:/work \
  -v "$R:/w:ro" -e IN="${IN:-/work/wv/gfx-out}" -e OUT="${OUT:-/work/wv/out}" -e WV_OFF="$WV_OFF" jbr-a64-gfx sh -es <<'IN'
T=$(mktemp -d /tmp/wv.XXXXXX); chmod 755 $T; cd $T
zcat $IN/initrd-rom.gz | cpio -idm --quiet
cp /work/wv/user/bin/linker64 system/bin/linker64
cp /work/wv/user/lib/libc.so system/lib/libc.so
grep -q LD_PRELOAD zygote.sh || sed -i 's|^exec /system/bin/app_process|export LD_PRELOAD=/system/lib/libjbrdlext.so\nexec /system/bin/app_process|' zygote.sh
cp /w/artifacts/cromite-webview/signed/webview.apk system/app/webview.apk
# the small browser that needs this web view (rom/apps-apks.sh)
[ ! -f /work/apps/apks/Browser.apk ] || cp /work/apps/apks/Browser.apk system/app/
python3 -c 'import sys, zipfile
z = zipfile.ZipFile(sys.argv[1])
for n in z.namelist():
    if n.startswith("lib/arm64-v8a/"):
        open("system/lib/" + n.split("/")[-1], "wb").write(z.read(n))' /w/artifacts/cromite-webview/dl/arm64_SystemWebView.apk
chmod 644 system/app/webview.apk system/lib/libwebviewchromium.so system/lib/libcrashpad_handler_trampoline.so
echo persist.sys.jbr_webview=$([ -n "$WV_OFF" ] && echo 0 || echo true) >> system/build.prop   # AC272: unset means on
mkdir -p $OUT; find . | cpio -o -H newc -R 0:0 --quiet | gzip -1 > $OUT/initrd-rom.gz
ls -l $OUT/initrd-rom.gz system/app/webview.apk
IN
