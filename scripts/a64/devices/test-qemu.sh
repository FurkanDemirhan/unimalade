#!/bin/sh
# Host script: the device images in QEMU (virt, HVF). Starts its own VM and stops it at the end.
#   test-qemu.sh cards             Pi 5 kernel (16 KB pages) + the Pi 5 image; card0 = vgem (a GPU without a display, as
#                                  v3d), card1 = virtio-gpu; adb over a USB gadget on dummy_hcd
#   test-qemu.sh simplefb DEV K    two-stage start (stage1 + push) of DEV's image with kernel Image K, no GPU at all, only
#                                  a simple-framebuffer in RAM (the fallback); e.g. simplefb j7 artifacts/devices/j7/kernel/Image
#   test-qemu.sh fbdev DEV K         the same two-stage start on an old kernel (3.18): vfb as /dev/graphics/fb0, no DRM
#   test-qemu.sh stored|tree DEV K  start without a host from SYSTEM (packed file | mkext4.sh's tree), mark and way back
#   test-qemu.sh usb2stage          Pi 5 kernel: stage1, the push and the hand-over, all over the dummy USB cable
# Results in artifacts/devices/test/. ADB_PORT (6891). KEEP=1 leaves the VM running (pid printed).
set -e
R=$(cd "$(dirname "$0")/../../.." && pwd); D=${D:-$R/artifacts/devices}; T=$D/test; H=$R/scripts/a64/devices/test
P=${ADB_PORT:-6891}; S=127.0.0.1:$P; mode=$1
mkdir -p $T
prep() {   # $1 = device; build the test cpio files in a container
  docker run --rm -i --name jbrdev-testimg --platform linux/arm64 --ulimit core=0 --network none \
    -v "$D:/d" -v "$H:/h:ro" -e DEV=$1 -e MODE=$mode jbr-a64-devtools sh -es <<'IN'
W=$(mktemp -d); chmod 755 $W; cd $W
gcc -static -O1 -Wall -o /d/test/usbadb /h/usbadb.c
zcat /d/$DEV/rootfs.cpio.gz | cpio -idm --quiet
echo 'service.adb.tcp.port=5555' >>default.prop
if [ $MODE = cards ]; then
  sed -i '/^service.adb.tcp.port=/d' default.prop
  echo 'service.adb.tcp.port=5555' >>default.prop   # a second way in, beside USB
  mkdir -p lib/modules; cp /d/pi5/kernel/*.ko lib/modules/; cp /d/test/usbadb sbin/
  # before the image's own insmod of virtio-gpu, so that the card without a display is card0
  sed -i 's|^on early-init$|&\n    insmod /lib/modules/vgem.ko\n    insmod /lib/modules/dummy_hcd.ko|' init.rc
fi
if [ $MODE = usb2stage ]; then
  mkdir -p lib/modules; cp /d/pi5/kernel/*.ko lib/modules/; cp /d/test/usbadb sbin/; sed -i '/^service.adb.tcp.port=/d' default.prop
  sed -i 's|^on early-init$|&\n    insmod /lib/modules/dummy_hcd.ko|' init.rc
  # after the hand-over: ask the new adbd over the cable
  sed -i 's|^    say "HOME reached after $n s".*|    /sbin/usbadb "shell:echo HANDOVER-OK; getprop ro.serialno" >/dev/console 2>\&1\n&|' test.sh
fi
find . | cpio -o -H newc -R 0:0 --quiet | gzip -1 >/d/test/$MODE-rootfs.cpio.gz
if [ $MODE = usb2stage ]; then
  S1=$(mktemp -d); chmod 755 $S1; cd $S1; zcat /d/$DEV/stage1.cpio.gz | cpio -idm --quiet
  mkdir -p lib/modules; cp /d/pi5/kernel/dummy_hcd.ko lib/modules/; cp /d/test/usbadb sbin/; cp /d/test/$MODE-rootfs.cpio.gz payload.gz
  mv init init.real
  printf '#!/sbin/sh\n/sbin/busybox insmod /lib/modules/dummy_hcd.ko\n/sbin/busybox mount -t devtmpfs devtmpfs /dev\n(/sbin/busybox sleep 15; /sbin/usbadb push /payload.gz /tmp/rootfs.gz >/dev/console 2>&1 && /sbin/usbadb "shell:echo >/tmp/go" >/dev/console 2>&1) </dev/console &\nexec /sbin/sh /init.real\n' >init
  chmod 755 init; find . | cpio -o -H newc -R 0:0 --quiet | gzip -1 >/d/test/$MODE-stage1.cpio.gz
fi
IN
}
boot() {   # $1 kernel, $2 initrd, $3 cmdline, rest: qemu options
  K=$1; I=$2; A=$3; shift 3
  [ $mode = fbdev ] || [ $mode = stored ] || set -- -global virtio-mmio.force-legacy=false "$@"   # 3.18 knows only legacy virtio
  rm -f $T/$mode.sock
  qemu-system-aarch64 -M virt,gic-version=3 -accel hvf -cpu host -smp 4 -m 2048 -nographic -no-reboot \
    -netdev user,id=n0,restrict=on,hostfwd=tcp:127.0.0.1:$P-:5555 -device virtio-net-device,netdev=n0 \
    -qmp unix:$T/$mode.sock,server=on,wait=off -kernel "$K" -initrd "$I" -append "$A" "$@" </dev/null >$T/$mode.log 2>&1 &
  Q=$!; echo "qemu pid $Q"
  [ -n "$KEEP" ] || trap 'kill $Q 2>/dev/null' EXIT
}
waitlog() {   # $1 = text, $2 = seconds
  n=0; while ! grep -q "$1" $T/$mode.log; do
    kill -0 $Q 2>/dev/null && [ $n -lt $2 ] || { echo "FAIL: no \"$1\" after ${n}s, see $T/$mode.log"; tail -30 $T/$mode.log; exit 1; }
    sleep 2; n=$((n+2)); done
  grep -a -m1 "$1" $T/$mode.log | tr -d '\r'
}
ash() { adb -s $S shell "$1" | tr -d '\r'; }
connect() { n=0; until adb connect $S | grep -q "connected to" && [ "$(adb -s $S get-state 2>/dev/null)" = device ]; do
  adb disconnect $S >/dev/null 2>&1; [ $n -lt 60 ] || { echo "FAIL: no adb"; exit 1; }; sleep 2; n=$((n+2)); done; }
base="console=ttyAMA0 loglevel=4 panic=-1 androidboot.hardware=unimalade androidboot.console=ttyAMA0 androidboot.jbr.test=1"

case $mode in
cards)
  prep pi5
  boot $D/pi5/kernel/Image $T/cards-rootfs.cpio.gz "$base androidboot.jbr.device=pi5-qemu androidboot.jbr.serial=unimalade-pi5 androidboot.jbr.mode=640x480 androidboot.jbr.gfx=auto" \
    -device virtio-gpu-device,xres=640,yres=480
  waitlog "UNIMALADE Unimalade on" 120
  waitlog "drawing" 60
  waitlog "adb over USB ready" 60
  waitlog "HOME reached" 600
  connect
  { ash 'ls -l /dev/dri; for c in /sys/class/drm/card?; do echo "$c $(busybox readlink $c/device/driver)"; done; uname -r; grep KernelPageSize /proc/self/smaps | busybox head -n1'
    ash 'logcat -d -v brief | grep -E "display card|using DRM|GL_RENDERER|OpenGL ES-CM|DRM display" | busybox head -n 20'
    ash "/sbin/usbadb 'shell:getprop ro.serialno; getprop ro.jbr.drm.mode; id'"
    echo "-- adbd stopped and started again (a pulled cable does the same to the gadget)"
    ash '(busybox setsid /system/bin/sh -c "PATH=/system/bin:/sbin; ps | busybox grep adbd; stop adbd; busybox sleep 4; ps | busybox grep -c sbin/adbd; echo UDC while stopped: [\$(busybox cat /config/usb_gadget/g1/UDC)]; start adbd" </dev/null >/data/local/tmp/restart.txt 2>&1 &) ; busybox sleep 2'
    sleep 15; adb disconnect $S >/dev/null; connect
    ash "cat /data/local/tmp/restart.txt; echo UDC now: [\$(busybox cat /config/usb_gadget/g1/UDC)]"
    ash "/sbin/usbadb 'shell:echo USB-AGAIN'"
  } | tee $T/cards.txt
  adb disconnect $S >/dev/null
  sleep 10; python3 -I $H/qmp.py $T/cards.sock shot $T/cards-home.png && ls -l $T/cards-home.png
  ;;
simplefb)
  dev=$2; kernel=$3
  case $dev in j7) W=720; Hh=1280;; pi5) W=640; Hh=480;; ginkgo) W=1080; Hh=2340;; *) echo "simplefb pi5|j7|ginkgo KERNEL"; exit 2;; esac
  prep $dev
  # QEMU's own device tree + a boot loader framebuffer at 0xb0000000
  qemu-system-aarch64 -M virt,gic-version=3,dumpdtb=$T/virt.dtb -accel hvf -cpu host -smp 4 -m 2048 -nographic -global virtio-mmio.force-legacy=false \
    -netdev user,id=n0 -device virtio-net-device,netdev=n0 >/dev/null 2>&1
  docker run --rm -i --name jbrdev-testdtb --network none -v "$T:/t" -e W=$W -e H=$Hh jbr-a64-devtools sh -es <<'IN'
cd /t; dtc -q -I dtb -O dts virt.dtb >virt.dts
cat >>virt.dts <<DTS
/ {
	reserved-memory { #address-cells = <2>; #size-cells = <2>; ranges; fb@b0000000 { reg = <0 0xb0000000 0 $((W * H * 4))>; no-map; }; };
	chosen { #address-cells = <2>; #size-cells = <2>; ranges; framebuffer@b0000000 {
		compatible = "simple-framebuffer"; reg = <0 0xb0000000 0 $((W * H * 4))>;
		width = <$W>; height = <$H>; stride = <$((W * 4))>; format = "a8r8g8b8"; }; };
};
DTS
dtc -q -I dts -O dtb virt.dts -o virt-fb.dtb
IN
  boot $kernel $D/$dev/stage1.cpio.gz "$base androidboot.jbr.device=$dev-qemu androidboot.jbr.serial=unimalade-$dev androidboot.jbr.gfx=auto" -dtb $T/virt-fb.dtb
  waitlog "waiting for the system over adb" 120
  connect
  t0=$(date +%s); adb -s $S push $T/simplefb-rootfs.cpio.gz /tmp/rootfs.gz | tail -1
  ash 'echo >/tmp/go'; adb disconnect $S >/dev/null
  waitlog "UNIMALADE unpacking" 60
  waitlog "drawing" 120
  waitlog "HOME reached" 600
  echo "stage 1 to home: $(($(date +%s) - t0)) s"
  connect
  { ash 'uname -r; ls /sys/class/drm; for c in /sys/class/drm/card?; do echo "$c $(busybox readlink $c/device/driver)"; done; grep " / " /proc/mounts'
    ash 'logcat -d -v brief | grep -E "display card|using DRM|GL_RENDERER|OpenGL ES-CM|DRM display" | busybox head -n 20'
  } | tee $T/simplefb-$dev.txt
  adb disconnect $S >/dev/null
  sleep 5; python3 -I $H/qmp.py $T/simplefb.sock mem $T/simplefb-$dev-home.png 0xb0000000 $W $Hh && ls -l $T/simplefb-$dev-home.png
  ;;
fbdev)
  dev=$2; kernel=$3
  case $dev in j7) W=720; Hh=1280;; ginkgo) W=1080; Hh=2340;; *) W=640; Hh=480;; esac
  prep $dev
  boot $kernel $D/$dev/stage1.cpio.gz "$base androidboot.jbr.device=$dev-qemu video=vfb:${W}x${Hh}M-32 video=${W}x${Hh}M-32 vfb.videomemorysize=$((W * Hh * 8 + 1048576))"
  waitlog "waiting for the system over adb" 120
  connect
  ash 'echo >/tmp/host'
  adb -s $S push $T/fbdev-rootfs.cpio.gz /tmp/rootfs.gz | tail -1
  ash 'echo >/tmp/go'; adb disconnect $S >/dev/null
  waitlog "drawing" 180
  waitlog "HOME reached" 600
  connect
  { ash 'uname -r; ls /sys/class/graphics; logcat -d -v brief | grep -E "using \(fd|bpp|GL_RENDERER" | busybox head -n 5'; } | tee $T/fbdev-$dev.txt
  ash 'sleep 5; screencap -p /data/local/tmp/s.png'; adb -s $S pull /data/local/tmp/s.png $T/fbdev-$dev-home.png | tail -1
  adb disconnect $S >/dev/null
  ;;
guard)   # no host: stage 1 must restart with the reason "recovery" by itself (QEMU exits: -no-reboot)
  dev=$2; kernel=$3
  boot $kernel $D/$dev/stage1.cpio.gz "$base androidboot.jbr.device=$dev-qemu androidboot.jbr.wait=20 video=vfb:720x1280M-32 video=720x1280M-32 vfb.videomemorysize=8421376"
  waitlog "reboot to recovery: time limit" 90
  n=0; while kill -0 $Q 2>/dev/null; do [ $n -lt 30 ] || { echo "FAIL: did not restart"; exit 1; }; sleep 1; n=$((n+1)); done
  grep -a -E "UNIMALADE|Restarting" $T/guard.log | tr -d '\r' ;;
stored|tree)   # no host: stage 1 takes the system from the SYSTEM partition and /data lives on USERDATA
  # tree: SYSTEM holds mkext4.sh's image (needs artifacts/devices/j7/bootimg), else the packed file
  dev=$2; kernel=$3; w=$mode; mode=stored; prep $dev
  [ $w != tree ] || sh $R/scripts/a64/devices/mkext4.sh $T/stored-rootfs.cpio.gz $D/j7/bootimg $T/sys-tree.img
  docker run --rm -i --name jbrdev-testdisk --platform linux/amd64 --ulimit core=0 --network none -e W=$w -v "$T:/t" -v "$H:/h:ro" jbr-builder sh -es <<'IN'
W2=$(mktemp -d); cd $W2; truncate -s 32M cache.img; truncate -s 1024M userdata.img
for f in cache userdata; do mke2fs -q -F -t ext4 $f.img; done
if [ $W = tree ]; then cp /t/sys-tree.img sys.img; else
  truncate -s 700M sys.img; mke2fs -q -F -t ext4 sys.img
  printf 'mkdir unimalade\ncd unimalade\nwrite /t/stored-rootfs.cpio.gz rootfs.cpio.gz\n' >cmds; debugfs -w -f cmds sys.img >/dev/null 2>&1
fi
python3 -I /h/mkgpt.py /t/stored.img SYSTEM=sys.img CACHE=cache.img USERDATA=userdata.img
IN
  boot $kernel $D/$dev/stage1.cpio.gz "$base androidboot.jbr.device=$dev androidboot.jbr.serial=unimalade-$dev androidboot.jbr.part_SYSTEM=/dev/vda1 androidboot.jbr.part_CACHE=/dev/vda2 androidboot.jbr.part_USERDATA=/dev/vda3 video=vfb:720x1280M-32 video=720x1280M-32 vfb.videomemorysize=8421376" \
    -drive file=$T/stored.img,if=none,id=d0,format=raw -device virtio-blk-device,drive=d0
  waitlog "UNIMALADE no host: the stored system" 90
  waitlog "UNIMALADE /data on USERDATA" 60
  [ $w != tree ] || waitlog "the system runs from SYSTEM" 10
  waitlog "HOME reached" ${HOME_WAIT:-600}
  connect
  [ $w != tree ] || ash 'busybox grep " /system " /proc/mounts; busybox free -m'
  ash 'busybox grep " /data " /proc/mounts' | tee $T/stored.txt; grep -q "ext4" $T/stored.txt
  # stage 1's mark: gone at home; a start that finds it goes to recovery
  sleep 5; ash 'busybox mkdir -p /cache; busybox mount -t ext4 /dev/block/vda2 /cache || exit 1; [ -f /cache/unimalade-starting ] && echo MARK-LEFT || echo MARK-CLEARED; : >/cache/unimalade-starting; busybox umount /cache; sync' | tee -a $T/stored.txt
  grep -q MARK-CLEARED $T/stored.txt
  adb disconnect $S >/dev/null; kill $Q; wait $Q 2>/dev/null || true; cp $T/stored.log $T/stored-first.log
  boot $kernel $D/$dev/stage1.cpio.gz "$base androidboot.jbr.device=$dev androidboot.jbr.part_SYSTEM=/dev/vda1 androidboot.jbr.part_CACHE=/dev/vda2 androidboot.jbr.part_USERDATA=/dev/vda3" \
    -drive file=$T/stored.img,if=none,id=d0,format=raw -device virtio-blk-device,drive=d0
  waitlog "UNIMALADE the last start did not reach home" 60
  waitlog "Restarting system with command 'recovery'" 30 ;;
usb2stage)
  prep pi5
  # no androidboot.jbr.test: stage1 sets the gadget up as on the board
  boot $D/pi5/kernel/Image $T/usb2stage-stage1.cpio.gz "console=ttyAMA0 loglevel=4 panic=-1 androidboot.hardware=unimalade androidboot.console=ttyAMA0 androidboot.jbr.device=pi5-qemu androidboot.jbr.serial=unimalade-pi5" \
    -device virtio-gpu-device,xres=640,yres=480
  waitlog "waiting for the system over adb" 60
  waitlog "pushed .* OKAY" 300
  waitlog "UNIMALADE unpacking" 60
  waitlog "HOME reached" 600
  waitlog "HANDOVER-OK" 30
  grep -E "UNIMALADE|pushed|HANDOVER|usb " $T/$mode.log | tr -d '\r' | tee $T/usb2stage.txt
  ;;
*) sed -n 2,10p "$0"; exit 2;;
esac
