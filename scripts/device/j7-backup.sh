#!/bin/sh
# Owner: copy every partition of the Galaxy J7 2016 except SYSTEM, USERDATA and CACHE (plus the partition table and the two
# eMMC boot areas) to the Mac, and compare the sha256 on both sides. READS ONLY: nothing on the phone is written.
# Best from TWRP (nothing mounted writes EFS there). usage: scripts/device/j7-backup.sh
# The folder is private (it holds the IMEI data) and git-ignored: keep a second copy, never publish it.
set -e
. "$(dirname "$0")/j7-common.sh"
[ -n "$J7_BACKUP" ] || git -C "$R" check-ignore -q "$BACKUP/efs.img" || die "$BACKUP is not git-ignored"
find_j7
umask 077; mkdir -p "$BACKUP"
names=$(root "ls -1 $BYNAME")
for need in EFS BOOT RECOVERY PARAM; do
  echo "$names" | grep -qx $need || die "no partition $need: this is not the layout these scripts know"
done
: > "$BACKUP/SHA256SUMS.new"
one() {   # file name, block device, dd options
  want=$(root "dd if=$2 $3 2>/dev/null | sha256sum" | cut -d' ' -f1)
  [ ${#want} = 64 ] || die "no sha256sum on the phone for $1"
  if [ -s "$BACKUP/$1.img" ] && [ "$(hsum "$BACKUP/$1.img")" = "$want" ]; then
    echo "  $1.img already copied"
  else
    [ ! -e "$BACKUP/$1.img" ] || mv "$BACKUP/$1.img" "$BACKUP/$1.img.$(date +%Y%m%d-%H%M%S)"   # never overwrite a copy
    rootbytes "dd if=$2 $3 2>/dev/null" >"$BACKUP/$1.img.part"
    [ -s "$BACKUP/$1.img.part" ] && [ "$(hsum "$BACKUP/$1.img.part")" = "$want" ] || die "copy of $1 does not match the phone"
    mv "$BACKUP/$1.img.part" "$BACKUP/$1.img"
    echo "  $1.img $(wc -c <"$BACKUP/$1.img" | tr -d ' ') bytes, checksum matches"
  fi
  [ "$(root "dd if=$2 $3 2>/dev/null | sha256sum" | cut -d' ' -f1)" = "$want" ] || die "$1 changed while it was copied: boot TWRP and run again"
  echo "$want  $1.img" >>"$BACKUP/SHA256SUMS.new"
}
for p in $names; do
  case $p in SYSTEM|USERDATA|DATA|CACHE) echo "  $p left out"; continue;; *[!A-Za-z0-9_-]*) die "odd partition name $p";; esac
  one "$(echo $p | tr A-Z a-z)" $BYNAME/$p ""
done
one gpt-head /dev/block/mmcblk0 "bs=1048576 count=4"
for b in mmcblk0boot0 mmcblk0boot1; do
  [ -z "$(root "ls /dev/block/$b")" ] || one $b /dev/block/$b ""
done
{ root "ls -l $BYNAME"; root "cat /proc/partitions"; } >"$BACKUP/partitions.txt"
mv "$BACKUP/SHA256SUMS.new" "$BACKUP/SHA256SUMS"
for f in boot recovery; do [ "$(head -c 8 "$BACKUP/$f.img")" = "ANDROID!" ] || echo "NOTE: $f.img is not an Android boot image"; done
[ "$(dd if="$BACKUP/gpt-head.img" bs=1 skip=512 count=8 2>/dev/null)" = "EFI PART" ] || echo "NOTE: no GPT header in gpt-head.img"
[ "$(dd if="$BACKUP/efs.img" bs=1 skip=1080 count=2 2>/dev/null | od -An -tx1 | tr -d ' \n')" = 53ef ] || echo "NOTE: efs.img is not an ext4 file system"
verified_backup
echo "BACKUP COMPLETE: $(grep -c . "$BACKUP/SHA256SUMS") files in $BACKUP. Copy the folder to a second place; it is private."
