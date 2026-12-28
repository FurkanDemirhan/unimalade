# Sourced by image.sh (in the build container; $T = the root being built, $S = the 32-bit system, $P = the 64-bit build):
# the apps and the media stack of the phone image, on a 64-bit target. docs/spikes/APPS64.md. APKs: rom/apps-apks.sh first.
K=/work/apps/apks
[ -f $K/Gallery2.apk ] || { echo "no $K: run scripts/a64/rom/apps-apks.sh"; exit 1; }
# with pictures for every screen density (the 32-bit qemu build has mdpi only)
cp $K/framework-res.apk $F/
for a in $T/system/app/*.apk; do [ ! -f $K/${a##*/} ] || cp $K/${a##*/} $a; done
for a in Provision Gallery2 Music LatinIME OpenWnn PinyinIME Email Exchange2 DocumentsUI ExternalStorageProvider DownloadProviderUi \
  SoundRecorder LiveWallpapersPicker PhotoTable BasicDreams QuickSearchBox BackupRestoreConfirmation Development SharedStorageBackup SpeechRecorder VpnDialogs MusicFX PicoTts; do cp $K/$a.apk $T/system/app/; done
# F-Droid, Aurora Store and microG as the phone has them (original signatures; their libraries in /system/app-lib).
# Not the phone's Aurora device profile: it says ARMv7.
B=/w/aosp-art/vendor/jbr/apps
for a in $(sed 's/#.*//' $B/apps.lock | awk 'NF{print $1}'); do
  [ -f $B/apk/$a.apk ] || { echo "no $B/apk/$a.apk: run vendor/jbr/apps/fetch-apks.sh"; exit 1; }
  cp $B/apk/$a.apk $T/system/app/
  python3 - $B/apk/$a.apk $T/system/app-lib/$a $ABI <<'PY'
import os, sys, zipfile
apk, out, abi = sys.argv[1:]
z = zipfile.ZipFile(apk)
for n in z.namelist():
    if n.startswith("lib/%s/" % abi) and n.endswith(".so"):
        os.makedirs(out, exist_ok=True)
        open(out + "/" + n.split("/")[-1], "wb").write(z.read(n))
PY
done
mkdir -p $T/system/etc/org.fdroid.fdroid; cp $B/additional_repos.json $T/system/etc/org.fdroid.fdroid/
# media: the real libmedia_jni (the stub was for an image without stagefright), mediaserver, sounds
[ -x $T/system/bin/mediaserver ] || { echo "no mediaserver in the build"; exit 1; }
cp -a $S/media $S/tts $T/system/
I=/w/scripts/a64/rom/image
cp $I/media_codecs.xml $T/system/etc/
ln -s ../system/etc/media_codecs.xml $T/etc/media_codecs.xml   # MediaCodecList reads /etc, which is not /system/etc here
cp $I/features.xml $T/system/etc/permissions/a64-features.xml
cp $I/sdcard.sh $I/first.sh $T/
# /mnt/sdcard is the framework's primary storage (storage_list.xml); ro.jbr.fakesd: "mounted" without vold
rm $T/mnt/sdcard; mv $T/storage/sdcard0 $T/mnt/sdcard; ln -s ../mnt/sdcard $T/storage/sdcard0
sed -i 's|^\( *export EXTERNAL_STORAGE\) .*|\1 /mnt/sdcard|' $T/init.rc
printf '\nservice sdcard /sbin/busybox sh /sdcard.sh\n    class core\n    oneshot\n\nservice media /system/bin/mediaserver\n    class core\n    user media\n    group audio camera inet net_bt net_bt_admin\n    ioprio rt 4\n' >> $T/init.rc
printf '\nservice jbrfirst /sbin/busybox sh /first.sh\n    class late_start\n    oneshot\n\non property:sys.boot_completed=1\n    start jbrfirst\n' >> $T/init.rc
echo ro.jbr.fakesd=1 >> $T/system/build.prop
# arm64 boards (the J7): the sound card needs routing we do not have, so the HAL drops the samples (audio_hw.c)
[ $ARCH != arm64 ] || echo ro.jbr.audio.pcm=none >> $T/system/build.prop
