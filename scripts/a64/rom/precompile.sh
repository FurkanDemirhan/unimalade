#!/bin/sh
# Host script: put boot.art/boot.oat and the apps' compiled code into an image, so that no start compiles anything.
# ART cannot run dex2oat at build time (x86-bootimage.sh says why), so a running VM of that very image does it.
# usage: precompile.sh SERIAL ISA IN OUT      IN, OUT: initrd .gz files; SERIAL: adb of the VM booted from IN (arm64 | x86_64)
# microG (GmsCore, FakeStore) is compiled interpret-only: full code of GmsCore alone would be 127 MB more in RAM.
set -e
S=$1; isa=$2; IN=$3; OUT=$4; [ -n "$OUT" ] || { sed -n 2,6p "$0"; exit 2; }
R=$(cd "$(dirname "$0")/../../.." && pwd); T=$(mktemp -d "$R/artifacts/scratch/a64/precompile.XXXXXX"); trap 'rm -rf "$T"' EXIT
a() { adb -s "$S" "$@"; }
a connect "$S" >/dev/null 2>&1 || true; adb connect "$S" >/dev/null
[ "$(a shell getprop sys.boot_completed | tr -d '\r')" = 1 ] || { echo "VM $S has not booted"; exit 1; }
cat > "$T/c.sh" <<'IN'
. /bcp.sh; isa=$1; b=/sbin/busybox; D=/data/pre; $b rm -rf $D; $b mkdir -p $D
for a in /system/app/*.apk; do
  n=system@app@${a##*/}@classes.dex; $b unzip -l $a | $b grep -q ' classes.dex$' || continue
  f=; case $a in */GmsCore.apk|*/FakeStore.apk) f=--compiler-filter=interpret-only;; esac
  /system/bin/dex2oat --dex-file=$a --dex-location=$a --oat-file=$D/$n --oat-location=/data/dalvik-cache/$isa/$n --instruction-set=$isa $f \
    --runtime-arg -Xms64m --runtime-arg -Xmx512m --runtime-arg -Xnorelocate >/dev/null 2>&1 || { echo "FAILED $a"; $b rm -f $D/$n; }
done
for f in /data/dalvik-cache/$isa/system@framework@*; do [ ! -f $f ] || $b cp $f $D/; done
$b cp /system/framework/$isa/boot.art /system/framework/$isa/boot.oat $D/
cd $D && $b tar -c . | $b gzip -1 > /data/pre.tgz; $b ls $D | $b wc -l
IN
a push "$T/c.sh" /data/c.sh >/dev/null
a shell "/sbin/busybox sh /data/c.sh $isa"
a pull /data/pre.tgz "$T/pre.tgz" >/dev/null
a shell "/sbin/busybox rm -rf /data/pre /data/pre.tgz /data/c.sh"
cp "$IN" "$T/in.gz"
docker run --rm -i --name jbr-apps-precompile --platform linux/arm64 --ulimit core=0 --network none -v "$T:/t" -e isa="$isa" jbr-a64-gfx sh -es <<'IN'
mkdir /tmp/r; cd /tmp/r; chmod 755 .; zcat /t/in.gz | cpio -idm --quiet
mkdir -p /tmp/p system/dalvik-cache/$isa system/framework/$isa; tar -xzf /t/pre.tgz -C /tmp/p
mv /tmp/p/boot.art /tmp/p/boot.oat system/framework/$isa/; mv /tmp/p/* system/dalvik-cache/$isa/
chmod -R u+rwX,go+rX system/dalvik-cache system/framework/$isa; chmod 644 system/dalvik-cache/$isa/* system/framework/$isa/boot.*
du -sm system/dalvik-cache system/framework/$isa
find . | cpio -o -H newc -R 0:0 --quiet | gzip -1 > /t/out.gz
IN
mv "$T/out.gz" "$OUT"; ls -l "$OUT"
