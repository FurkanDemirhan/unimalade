#!/bin/sh
# Test of j7-backup.sh and j7-write-boot.sh against a fake adb over files. No phone, no real adb.
S=$(cd "$(dirname "$0")" && pwd); T=$(mktemp -d "${TMPDIR:-/tmp}/j7test.XXXXXX"); F=$T/dev1; B=$F/dev/block/platform/13540000.dwmmc0/by-name
mkdir -p $B $F/tmp $F/proc $T/bin
export FAKE=$F ADB=$T/bin/adb J7_BACKUP=$T/backup J7LOG=$T/calls
for p in BOOT RECOVERY PARAM OTA RADIO CPEFS SYSTEM USERDATA CACHE; do head -c 65536 /dev/urandom >$B/$p; done
printf 'ANDROID!' | dd of=$B/BOOT conv=notrunc 2>/dev/null; printf 'ANDROID!' | dd of=$B/RECOVERY conv=notrunc 2>/dev/null
head -c 65536 /dev/urandom >$B/EFS; printf '\123\357' | dd of=$B/EFS bs=1 seek=1080 conv=notrunc 2>/dev/null
head -c 65536 /dev/urandom >$F/dev/block/mmcblk0; printf 'EFI PART' | dd of=$F/dev/block/mmcblk0 bs=1 seek=512 conv=notrunc 2>/dev/null
head -c 4096 /dev/urandom >$F/dev/block/mmcblk0boot0; : >$F/proc/partitions
cat >$T/bin/adb <<'A'
#!/bin/sh
# fake adb: SECRET-J7 is the phone (files under $FAKE), SECRET-PIXEL is somebody's daily phone
if [ "$1" = devices ]; then printf 'List of devices attached\nSECRET-PIXEL\tdevice\n'; [ -n "$NO_J7" ] || printf 'SECRET-J7\t%s\n' "${FAKE_STATE:-recovery}"; exit; fi
serial=$2; verb=$3; shift 3; echo "$serial $verb $*" >>$J7LOG
if [ $serial = SECRET-PIXEL ]; then [ "$*" = "getprop ro.product.device" ] && echo lynx; exit; fi
case $verb in
push) cp "$1" "$FAKE$2" ;;
shell|exec-out)
  c=$(echo "$*" | sed "s|/dev/block|$FAKE/dev/block|g; s|/tmp/|$FAKE/tmp/|g; s|/proc/partitions|$FAKE/proc/partitions|g")
  if [ $verb = exec-out ] && [ -n "$CORRUPT" ] && echo "$*" | grep -q "/$CORRUPT "; then PATH=$FAKE/../bin:$PATH sh -c "$c" | head -c 100; exit; fi
  PATH=$FAKE/../bin:$PATH sh -c "$c" ;;
esac
A
printf '#!/bin/sh\ncase $1 in ro.product.device) echo j7xelte;; ro.boot.bootloader) echo J710FQXXU_TEST;; esac\n' >$T/bin/getprop
printf '#!/bin/sh\necho 0\n' >$T/bin/id
printf '#!/bin/sh\nshasum -a 256 "$@"\n' >$T/bin/sha256sum
printf '#!/bin/sh\nwc -c <"$2" | tr -d " "\n' >$T/bin/blockdev
# a partition keeps its size when written; a file would be cut
printf '#!/bin/sh\ncase "$*" in *of=*) exec /bin/dd "$@" conv=notrunc;; esac\nexec /bin/dd "$@"\n' >$T/bin/dd
chmod 755 $T/bin/*
others() { (cd $F/dev && find . -type f ! -name BOOT | sort | xargs shasum -a 256); }
ok() { echo "ok   $1"; }; bad() { echo "FAIL $1"; cat $T/out; exit 1; }
quiet() { ! grep -q SECRET $T/out; }
before=$(others); boot0=$(shasum -a 256 <$B/BOOT)
printf 'ANDROID!' >$T/new.img; head -c 20000 /dev/urandom >>$T/new.img

NO_J7=1 sh $S/j7-backup.sh >$T/out 2>&1 && bad "backup ran without a J7"; [ ! -e $T/backup/SHA256SUMS ] && quiet && ok "no J7: backup refuses" || bad "no J7"
sh $S/j7-write-boot.sh $T/new.img >$T/out 2>&1 && bad "wrote without a backup"; [ "$(shasum -a 256 <$B/BOOT)" = "$boot0" ] && ok "no backup: write refuses" || bad "boot changed"
CORRUPT=EFS sh $S/j7-backup.sh >$T/out 2>&1 && bad "bad copy accepted"; [ ! -e $T/backup/SHA256SUMS ] && quiet && ok "damaged transfer: backup fails" || bad "damaged"
sh $S/j7-backup.sh >$T/out 2>&1 || bad "backup"; quiet || bad "serial printed"
[ -s $T/backup/efs.img ] && [ -s $T/backup/radio.img ] && [ ! -e $T/backup/system.img ] && [ ! -e $T/backup/userdata.img ] && [ ! -e $T/backup/cache.img ] &&
  cmp -s $T/backup/boot.img $B/BOOT && ok "backup: all small partitions, none of SYSTEM/USERDATA/CACHE" || bad "backup content"
[ "$(others)" = "$before" ] && [ "$(shasum -a 256 <$B/BOOT)" = "$boot0" ] && ok "backup wrote nothing" || bad "backup wrote"
! grep "^SECRET-PIXEL" $J7LOG | grep -v "getprop ro.product.device" >/dev/null && ok "the other phone was only asked its product name" || bad "pixel touched"
FAKE_STATE=device sh $S/j7-write-boot.sh $T/new.img >$T/out 2>&1 && bad "wrote from the running system"; ok "not in TWRP: write refuses"
cp $T/backup/efs.img $T/efs.keep; echo x >>$T/backup/efs.img
sh $S/j7-write-boot.sh $T/new.img >$T/out 2>&1 && bad "wrote with a damaged backup"; [ "$(shasum -a 256 <$B/BOOT)" = "$boot0" ] && ok "damaged backup: write refuses" || bad "boot changed"
cp $T/efs.keep $T/backup/efs.img
sh $S/j7-write-boot.sh $T/new.img >$T/out 2>&1 || bad "write"; quiet || bad "serial printed"
[ "$(head -c 20008 $B/BOOT | shasum -a 256)" = "$(shasum -a 256 <$T/new.img)" ] && [ "$(others)" = "$before" ] && ok "write: BOOT only" || bad "write content"
sh $S/j7-write-boot.sh restore >$T/out 2>&1 || bad "restore"; [ "$(head -c 65536 $B/BOOT | shasum -a 256)" = "$boot0" ] && ok "restore: the old BOOT is back" || bad "restore content"
echo "all passed ($T)"
