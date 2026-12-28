#!/bin/sh
# FOR THE OWNER, on the Mac: write the PC image to a USB stick. ERASES THE WHOLE STICK. Asks for your password (sudo).
# usage: write-stick.sh diskN "MEDIA NAME" BYTES [IMAGE]     all three as `diskutil info diskN` shows them; anything else is refused
set -e
D=$1; NAME=$2; SIZE=$3; IMG=${4:-$(cd "$(dirname "$0")/../../.." && pwd)/artifacts/devices/pc/unimalade-pc-gpu.img}
die() { echo "STOP, nothing written: $*" >&2; exit 1; }
[ $# -ge 3 ] || die "usage: write-stick.sh diskN \"MEDIA NAME\" BYTES [IMAGE]"
case $D in disk[0-9]|disk[0-9][0-9]) ;; *) die "'$D' is not a whole disk";; esac
[ -s "$IMG" ] || die "no image $IMG"
check() {
  i=$(diskutil info "$D") || die "no disk $D"
  echo "$i" | grep -q 'Protocol: *USB' || die "$D is not a USB disk"
  echo "$i" | grep -q 'Device Location: *External' || die "$D is not external"
  [ "$(echo "$i" | sed -n 's/^ *Device \/ Media Name: *//p')" = "$NAME" ] || die "$D is not called $NAME"
  echo "$i" | grep -q "($SIZE Bytes)" || die "$D has another size"
}
check
n=$(wc -c < "$IMG" | tr -d ' '); [ "$n" -lt "$SIZE" ] || die "the image is bigger than the stick"
echo "Writing $((n / 1048576)) MB to $D ($NAME). Everything on it will be erased."
sudo -v || die "no administrator rights"
diskutil unmountDisk "$D"; check
sudo dd if="$IMG" of="/dev/r$D" bs=4m; sync
echo "checking ..."
[ "$(sudo dd if="/dev/r$D" bs=4m count=$(((n + 4194303) / 4194304)) 2>/dev/null | head -c "$n" | shasum -a 256)" = "$(shasum -a 256 < "$IMG")" ] || { echo "The stick does not read back as written: try again or use another one"; exit 1; }
diskutil eject "$D"; echo "DONE. The stick is ready and can be pulled out."
