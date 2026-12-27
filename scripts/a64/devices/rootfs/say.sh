# Sourced: a status line to the serial console, the screen's text console and the kernel log.
say() {
  echo "UNIMALADE $*" >/dev/console 2>/dev/null
  echo "UNIMALADE $*" >/dev/tty0 2>/dev/null
  echo "UNIMALADE $*" >/dev/kmsg 2>/dev/null
}
arg() {   # androidboot.jbr.NAME on the kernel command line, else NAME=... in /jbr.conf (not every boot loader passes ours on)
  v=$(/sbin/busybox sed -n "s/.*androidboot\.jbr\.$1=\([^ ]*\).*/\1/p" /proc/cmdline)
  [ -n "$v" ] || v=$(/sbin/busybox sed -n "s/^$1=//p" /jbr.conf 2>/dev/null)
  echo "$v"
}
