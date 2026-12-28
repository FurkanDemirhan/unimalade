#!/bin/sh
# Host script: Cromite's official SystemWebView APK -> what a 32-bit image needs (docs/CROMITE.md section 0):
#   OUT/webview.apk  -> /system/app/        lib/ entries dropped, signed (v1) with OUR key, zipaligned
#   OUT/lib/*.so     -> /system/lib/        4.2.2 extracts no libraries of system apps
#   OUT/webview-update.apk                  installs over an image's provider as a normal app update (same key only)
# usage: scripts/webview/package.sh [APK]   env: OUT (default artifacts/cromite-webview/phone), OUTV (jbr-out-art, read-only:
#        host signapk and zipalign), KEYS (artifacts/keys)
# The key KEYS/webview.{pk8,x509.pem} is made on first use (git-ignored, never printed, never commit it). Every later
# provider must be signed with the SAME key, so the owner keeps a copy outside this disk. Not the AOSP test key.
# The APK is GPL-3.0: it goes into images only, never into the repository; shipping it means offering its source.
set -e
R=$(cd "$(dirname "$0")/../.." && pwd)
APK=${1:-$R/artifacts/cromite-webview/dl/arm64_SystemWebView.apk}
OUT=${OUT:-$R/artifacts/cromite-webview/phone}; KEYS=${KEYS:-$R/artifacts/keys}
echo "dcb233a86d58ca922f8aa08dd4216c9158450866286d727a1358e502e935baa3  $APK" | shasum -a 256 -c - >/dev/null
git -C "$R" check-ignore -q "$KEYS/webview.pk8" || { echo "REFUSED: $KEYS is not git-ignored"; exit 1; }
mkdir -p "$OUT/lib" "$KEYS"; chmod 700 "$KEYS"
docker run --rm -i --platform linux/amd64 --ulimit core=0 --network none -v "${OUTV:-jbr-out-art}:/o:ro" \
  -v "$R/tools/j1:/opt/j1:ro" -v "$APK:/in.apk:ro" -v "$KEYS:/keys" -v "$OUT:/s" jbr-builder sh -es <<'IN'
umask 077
K=/keys/webview
if [ ! -f $K.pk8 ] || [ ! -f $K.x509.pem ]; then
  openssl req -x509 -newkey rsa:2048 -sha256 -nodes -days 10950 -subj /CN=Unimalade-WebView -keyout /tmp/k.pem -out $K.x509.pem 2>/dev/null
  openssl pkcs8 -topk8 -nocrypt -in /tmp/k.pem -outform DER -out $K.pk8
  rm /tmp/k.pem
  echo "new signing key made"
fi
umask 022
python3 -I - /in.apk /tmp/nolib.apk /s/lib /tmp/upd.apk <<'PY'
import copy, sys, zipfile
src, dst = zipfile.ZipFile(sys.argv[1]), zipfile.ZipFile(sys.argv[2], "w")
upd = zipfile.ZipFile(sys.argv[4], "w")
for i in src.infolist():
    data, v7 = src.read(i.filename), i.filename.startswith("lib/armeabi-v7a/")
    if v7:
        open(sys.argv[3] + "/" + i.filename.split("/")[-1], "wb").write(data)
    # copy.copy: writestr changes the ZipInfo it is given
    if not i.filename.startswith("lib/"):
        dst.writestr(copy.copy(i), data)
    if v7 or not i.filename.startswith("lib/"):
        upd.writestr(copy.copy(i), data)
PY
LD_LIBRARY_PATH=/o/host/linux-x86/lib /opt/j1/jdk17-x64/bin/java -jar /o/host/linux-x86/framework/signapk.jar $K.x509.pem $K.pk8 /tmp/nolib.apk /tmp/signed.apk
# 16: ICU maps icudtl.dat out of the APK; unaligned = no line breaking and crashes
/o/host/linux-x86/bin/zipalign -f 16 /tmp/signed.apk /s/webview.apk
/o/host/linux-x86/bin/zipalign -c 16 /s/webview.apk
test -s /s/lib/libwebviewchromium.so
# jbr [AC253]: the update for a phone whose image already has the provider ("adb install -r", or a browser
# download): a data app's libraries are extracted from the APK, so this one keeps the ARMv7 ones
LD_LIBRARY_PATH=/o/host/linux-x86/lib /opt/j1/jdk17-x64/bin/java -jar /o/host/linux-x86/framework/signapk.jar $K.x509.pem $K.pk8 /tmp/upd.apk /tmp/upd-signed.apk
/o/host/linux-x86/bin/zipalign -f 16 /tmp/upd-signed.apk /s/webview-update.apk
IN
ls -l "$OUT/webview.apk" "$OUT/webview-update.apk" "$OUT"/lib/*.so
