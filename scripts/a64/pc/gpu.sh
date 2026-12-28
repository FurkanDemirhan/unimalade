# Sourced by stage1.sh, which has b, say() and disk/esp set; test-gpu.sh runs it with these paths pointed elsewhere.
# Graphics and speed (X64-port.md "Graphics and slow PCs"). The GPU draws only if a small program (jbr-gltest) gets a correct
# picture out of it within 30 s; else Mesa's llvmpipe draws with the CPU. Switches: jbr.gl=soft | hw (no test) | test (for any driver), jbr.slow=N,
# jbr.res=WxH (a mode the screen lists), jbr.flip=1 (VM test of the page flip), on the kernel command line or in jbr.txt on the stick's EFI partition (the command line
# is inside the EFI file: the text file is what a user can change). The file wins.
user=
if [ -n "$disk" ] && $b mount -t vfat -o ro,nosuid,nodev,noexec /dev/${esp}1 /mnt/esp 2>/dev/null; then
  user=$($b grep -v '^#' /mnt/esp/jbr.txt 2>/dev/null | $b tr '\r\n' '  '); $b umount /mnt/esp
fi
cmd=" $user $($b cat ${CMDLINE:-/proc/cmdline}) "
opt() { case "$cmd" in *" $1="*) x=${cmd#* $1=}; echo ${x%% *};; esac; }
: ${SYS:=/sys} ${DATA:=/data} ${P:=/system/build.prop} ${GLTEST:=/system/bin/jbr-gltest} ${LIMIT:=30}
$b mkdir -p $DATA/jbr; G=$DATA/jbr/gpu.txt
# the card that shows the picture: the first with a connected screen, as gralloc chooses
card=card0
for s in $SYS/class/drm/card*-*/status; do [ "$($b cat $s 2>/dev/null)" = connected ] && { card=${s%/status}; card=${card##*/}; card=${card%%-*}; break; }; done
drv=$($b basename "$($b readlink -f $SYS/class/drm/$card/device/driver)"); [ "$drv" != virtio-pci ] || drv=virtio_gpu   # the DRM name, not the bus driver
{ echo "jbr.txt: $user"; echo "screen: $card, driver $drv, PCI $($b cat $SYS/class/drm/$card/device/vendor 2>/dev/null):$($b cat $SYS/class/drm/$card/device/device 2>/dev/null)"
  $b cat $SYS/class/drm/$card-*/modes 2>/dev/null | $b head -n 3; } > $G

gl=$(opt jbr.gl); why="jbr.gl=$gl"
# two starts in a row that never reached the home screen with the GPU (start.sh removes the file): software from then on
tries=$($b cat $DATA/jbr/gpu-tries 2>/dev/null); tries=${tries:-0}
if [ -z "$gl" ] || [ "$gl" = test ]; then
  force=$gl; gl=soft
  if [ -z "$force" ] && ! $b grep -q "^ro\.jbr\.mesa\.gpu=.*\b$drv\b" $P; then why="no GPU driver for $drv"
  elif [ $tries -ge 2 ]; then why="the last $tries starts with the GPU did not reach the home screen (delete data/jbr/gpu-tries or boot with jbr.gl=hw)"
  else
    echo "jbr-gltest:" >> $G
    JBR_DRM_VENDOR=$drv MESA_LOG=file $GLTEST 10 >> $G 2>&1 & t=$!
    n=0; while [ -d /proc/$t ] && ! $b grep -q '^State:.*Z' /proc/$t/status && [ $n -lt $LIMIT ]; do $b sleep 1; n=$((n+1)); done
    if [ $n -ge $LIMIT ]; then kill -9 $t; why="the GPU test did not end within $LIMIT s"   # not waited for: it may be stuck in the kernel
    elif ! wait $t; then why="the GPU test failed"
    elif $b grep -qiE '^GL_RENDERER.*(llvmpipe|softpipe|zink|swiftshader|software)' $G; then why="Mesa offers only software for $drv"
    else gl=hw; why="the GPU test passed"; fi
  fi
fi
[ "$gl" = hw ] && echo $((tries + 1)) > $DATA/jbr/gpu-tries

# how slow this PC is: the factor of Android's time limits (ro.jbr.slow; 1 = as on a phone)
cores=$($b grep -c '^processor' /proc/cpuinfo)
up() { x=$($b cut -d' ' -f1 /proc/uptime); echo ${x%.*}${x#*.}; }   # in 1/100 s
t0=$(up); $b dd if=/dev/zero bs=1048576 count=128 2>/dev/null | $b md5sum >/dev/null; md5=$(( $(up) - t0 ))
slow=$(opt jbr.slow)
if [ -z "$slow" ]; then
  slow=1; [ $cores -gt 4 ] || slow=2; [ $cores -gt 2 ] || slow=3
  [ $md5 -le 35 ] || slow=$((slow + 1))   # a fast desktop core needs about 0.2 s for the 128 MiB
  [ $gl = hw ] || slow=$((slow * 2))
  [ $slow -le 8 ] || slow=8
fi

printf 'ro.jbr.slow=%s\ndebug.hwui.profile=true\n' $slow >> $P   # frame times for the log (dumpsys gfxinfo)
res=$(opt jbr.res); [ -z "$res" ] || echo "ro.jbr.drm.mode=$res" >> $P
$b sed -i '/^mesa\.gallium\.driver=/d; /^mesa\.libgl\.always\.software=/d; /^mesa\.android\.no\.kms\.swrast=/d; /^ro\.jbr\.gralloc\.dmabuf=/d' $P
if [ $gl = hw ]; then
  # Mesa in every process takes the display's GPU (a second graphics card is left alone); screen buffers flip without a copy
  printf 'ro.jbr.gralloc.dmabuf=1\nro.jbr.fb.flip=1\ndrm.gpu.vendor_name=%s\n' $drv >> $P
elif [ "$(opt jbr.flip)" = 1 ]; then   # VM test of the page flip: llvmpipe draws into the display's own buffers
  printf 'mesa.android.no.kms.swrast=true\nro.jbr.gralloc.dmabuf=1\nro.jbr.fb.flip=1\n' >> $P
else
  # llvmpipe into ordinary shared memory: on 2 cores without AVX 2.7 times the frame rate of Zink on VROOOM, a third the memory
  printf 'mesa.android.no.kms.swrast=true\n' >> $P
fi
echo "GL: $gl ($why); CPU: $cores cores, 128 MiB md5 in $md5/100 s; time limits x$slow" >> $G
say "GL: $gl ($why), time limits x$slow"
