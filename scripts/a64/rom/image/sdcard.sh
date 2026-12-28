# init service "sdcard": /mnt/sdcard = /data/media through the FUSE sdcard daemon, so that one app's files can be read by another.
b=/sbin/busybox
$b mkdir -p /data/media; $b chmod 0777 /data/media
$b modprobe -q fuse 2>/dev/null
[ ! -c /dev/fuse ] || ! $b grep -qw fuse /proc/filesystems || exec /system/bin/sdcard /data/media /mnt/sdcard 1023 1023
# shortcut: a kernel without FUSE; files keep their owner's mode (0600), so apps do not see each other's. Build with FUSE_FS=y.
$b mount -o bind /data/media /mnt/sdcard
