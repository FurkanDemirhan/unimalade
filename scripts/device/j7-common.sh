# Sourced by j7-backup.sh and j7-write-boot.sh. Finds the one Galaxy J7 2016 among the attached adb devices by its product
# name and talks only to that one. Never prints a serial number (adb's own error text is dropped for that reason).
# ADB = the adb to use (a fake one in test-j7.sh); J7_BACKUP = backup folder.
ADB=${ADB:-adb}
R=$(cd "$(dirname "$0")/../.." && pwd)
BACKUP=${J7_BACKUP:-$R/artifacts/device/backup-j7}
die() { echo "STOP: $*" >&2; exit 1; }
a() { "$ADB" -s "$SERIAL" "$@" 2>/dev/null; }
# a command as root on the phone: TWRP's adb is root; a rooted ROM goes through su
root() { if [ -n "$SU" ]; then a shell "su -c '$1'" </dev/null; else a shell "$1" </dev/null; fi | tr -d '\r'; }
rootbytes() { if [ -n "$SU" ]; then a exec-out "su -c '$1'" </dev/null; else a exec-out "$1" </dev/null; fi; }
hsum() { shasum -a 256 "$1" | cut -d' ' -f1; }

find_j7() {
  n=0; SERIAL=; STATE=
  list=$("$ADB" devices 2>/dev/null | awk 'NR>1 && ($2=="device" || $2=="recovery") {print $1 ":" $2}')
  for e in $list; do
    s=${e%:*}
    p=$("$ADB" -s "$s" shell getprop ro.product.device </dev/null 2>/dev/null | tr -d '\r\n')
    case $p in j7xelte|j7xeltexx|j7xeltekk|j7xeltedx|j7xelteub) n=$((n+1)); SERIAL=$s; STATE=${e##*:};; esac
  done
  [ $n = 1 ] || die "need exactly one Galaxy J7 2016 (product j7xelte) on adb, found $n"
  SU=
  [ "$(root 'id -u')" = 0 ] || { SU=1; [ "$(root 'id -u')" = 0 ] || die "no root on the phone: boot TWRP"; }
  bl=$(root 'getprop ro.boot.bootloader')
  case $bl in ''|J710*) ;; *) die "bootloader version does not start with J710";; esac
  BYNAME=/dev/block/platform/13540000.dwmmc0/by-name
  [ -n "$(root "ls $BYNAME")" ] || die "no partition names under $BYNAME"
  echo "phone found: Galaxy J7 2016, ${bl:-bootloader version not reported}, adb state $STATE"
}

# the backup is complete and still what it was when it was made
verified_backup() {
  [ -s "$BACKUP/SHA256SUMS" ] || die "no verified backup in $BACKUP: run j7-backup.sh first"
  (cd "$BACKUP" && shasum -a 256 -c SHA256SUMS >/dev/null 2>&1) || die "the backup in $BACKUP does not match its checksums"
  for f in efs boot recovery param gpt-head; do
    grep -q " $f.img\$" "$BACKUP/SHA256SUMS" || die "the backup lacks $f.img"
  done
}
