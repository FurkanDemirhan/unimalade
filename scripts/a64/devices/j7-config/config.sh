# Sourced by mkimage.sh (in its container, cwd = the image tree) when the image is for the J7. The base tree is the VM's
# (device/jbr/qemu_arm): identity, apps and overlays of the emulator product are replaced here.
# /c = this folder, $APKS = the overlaid APKs (rom/apps-apks.sh with OVERLAY=), /fonts = vendor/jbr/fonts.
[ -n "$JBR_RELEASE" ] || { echo "JBR_RELEASE is not set (ro.jbr.version, e.g. r181; as scripts/art/build-device-image.sh)"; exit 1; }
P=system/build.prop
# first line wins for ro.*: take the emulator's lines out, not only add ours. Also the lock screen off (the S3 Mini has it).
sed -i -E '/^(ro\.product\.(model|brand|name|device|board|manufacturer)|ro\.board\.platform|ro\.build\.(product|display\.id|description|fingerprint|date|date\.utc|version\.incremental)|ro\.sf\.lcd_density|ro\.kernel\.qemu[.a-z]*|qemu\.[^=]*|ro\.lockscreen\.disable\.default)=/d' $P
grep -v '^#' /c/build.prop >>$P
now=$(date -u +%s); inc=eng..$(date -u -d @$now +%Y%m%d.%H%M%S); desc="jbr_j7xelte-eng 4.2.2 JDQ39E $inc test-keys"
cat >>$P <<PROPS
ro.build.version.incremental=$inc
ro.build.date=$(LC_ALL=C date -u -d @$now)
ro.build.date.utc=$now
ro.build.display.id=$desc
ro.build.description=$desc
ro.build.fingerprint=samsung/jbr_j7xelte/j7xelte:4.2.2/JDQ39E/$inc:eng/test-keys
ro.jbr.version=$JBR_RELEASE
ro.jbr.build.date=$(date -u -d @$now +%Y-%m-%d)
PROPS
# framework-res and the launcher with this folder's overlay/ (no dialer and no SMS, no mobile network, own hotseat)
[ -f $APKS/framework-res.apk ] || { echo "no $APKS: run OVERLAY=scripts/a64/devices/j7-config/overlay rom/apps-apks.sh"; exit 1; }
cp $APKS/framework-res.apk system/framework/; cp $APKS/Launcher2.apk system/app/
chmod 644 system/framework/framework-res.apk system/app/Launcher2.apk
cp /fonts/emoji18.bin system/fonts/; chmod 644 system/fonts/emoji18.bin
rm -f system/etc/init.goldfish.sh system/lib/hw/audio.primary.jbrqemu.so   # emulator leftovers (the HAL is copied above)
# the start screen, as on the S3 Mini (SurfaceFlinger starts it; persist.jbr.bootlog=0 gives the logo instead of the log)
[ -x system/bin/bootanimation ] || { echo "no bootanimation in the base image (build.sh with A64_BT=j7)"; exit 1; }
sed -i '/^debug\.sf\.nobootanimation=/d' default.prop
printf '\nservice bootanim /system/bin/bootanimation\n    class core\n    user graphics\n    group graphics log\n    disabled\n    oneshot\n' >>init.rc
! grep -E '^(ro\.kernel\.qemu|qemu\.)' $P default.prop
