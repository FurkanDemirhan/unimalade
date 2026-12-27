#!/bin/sh
# Host script: linker64 + libc with what a Chromium WebView needs (patch-bionic-wv.py) -> jbr-a64 /work/wv/user. usage: build-bionic.sh
R=$(cd "$(dirname "$0")/../../.." && pwd)
exec docker run --rm -i --name "jbr-a64-wv-user$VM" --cpus "${J:-4}" --ulimit core=0 --network none -v jbr-a64:/work -v "$R:/w:ro" jbr-builder sh -es <<'IN'
/w/scripts/art/fix-libcxx-headers.sh >/dev/null
T=/work/wv/tree; rm -rf $T; mkdir -p $T; for d in /w/ref/android-5.1/*; do ln -s $d $T/; done
rm $T/bionic; cp -a /w/ref/android-5.1/bionic $T/bionic
python3 -I /w/scripts/a64/patch-bionic-a64.py $T/bionic
awk '/^diff /{p=index($0," a/bionic/libc/arch-arm64/")>0} p' /w/scripts/a64/patches/bionic-clone.patch | patch -d $T -p1 -s --no-backup-if-mismatch
python3 -I /w/scripts/a64/webview/patch-bionic-wv.py $T/bionic
rm -rf /work/wv/user/obj/linker /work/wv/user/bin/linker64
cd $T
M="bionic/libc/Android.mk bionic/libm/Android.mk bionic/libdl/Android.mk external/libcxx/Android.mk external/libcxxabi/Android.mk system/core/liblog/Android.mk"
make -s -k -j${J:-4} -f /w/scripts/a64/mk/build.mk ARCH=arm64 OUT=/work/wv/user MK=/w/scripts/a64/mk MKFILES="$M" \
  /work/wv/user/bin/linker64 /work/wv/user/lib/libc.so > /work/wv/userspace.log 2>&1 || { grep -E "error:|Error |undefined reference|\*\*\*" /work/wv/userspace.log | cut -c1-250 | head -30; exit 1; }
ls -l /work/wv/user/bin/linker64 /work/wv/user/lib/libc.so
IN
