#!/usr/bin/env python3
"""Target-only source fixes on the overlay tree (setup.sh runs it; a fix already there is skipped). usage: hand-native.py TREE [ARCH]"""
import re
import sys

FIXES = [
    # without ro.kernel.qemu software video goes out as YV12, which the software gralloc (llvmpipe, Panfrost) cannot allocate.
    # shortcut: the J7 keeps RGB565 on the Mali too; drop the property there once YV12 is tried on the phone.
    ("frameworks/av/media/libstagefright/colorconversion/SoftwareRenderer.cpp", 'return (property_get("ro.kernel.qemu", prop, NULL) > 0);',
     'return property_get("ro.kernel.qemu", prop, NULL) > 0 || (property_get("ro.jbr.video.rgb565", prop, NULL) > 0 && prop[0] == \'1\');'),
    # status_t errors written as 0x8000000x are POSITIVE on LP64 (the enum becomes 64 bit): a ssize_t "return BAD_TYPE" was taken
    # for an offset (Settings died in ResTable on opening the Wi-Fi dialog), and "err == UNKNOWN_ERROR" was never true
    ("frameworks/native/include/utils/Errors.h", "UNKNOWN_ERROR       = 0x80000000,", "UNKNOWN_ERROR       = (-2147483647-1),"),
    ("frameworks/native/include/utils/Errors.h", "BAD_TYPE            = 0x80000001,", "BAD_TYPE            = (-2147483647-1) + 1,"),
    ("frameworks/native/include/utils/Errors.h", "FAILED_TRANSACTION  = 0x80000002,", "FAILED_TRANSACTION  = (-2147483647-1) + 2,"),
    ("frameworks/native/include/utils/Errors.h", "FDS_NOT_ALLOWED     = 0x80000007,", "FDS_NOT_ALLOWED     = (-2147483647-1) + 7,"),
    # the same for audio's non-blocking I/O, whose codes are returned as frame counts (ssize_t)
    ("frameworks/av/include/media/nbaio/NBAIO.h", "NEGOTIATE    = 0x80000010,", "NEGOTIATE    = (-2147483647-1) + 0x10,"),
    ("frameworks/av/include/media/nbaio/NBAIO.h", "OVERRUN      = 0x80000011,", "OVERRUN      = (-2147483647-1) + 0x11,"),
    ("frameworks/av/include/media/nbaio/NBAIO.h", "UNDERRUN     = 0x80000012,", "UNDERRUN     = (-2147483647-1) + 0x12,"),
    # char-backed command codes into int8_t arrays: an error in C++11 (gcc 4.9), a warning in the 2012 build
    ("system/security/keystore/Android.mk", "-Wall -Wextra -Werror\nLOCAL_SRC_FILES := keystore.cpp", "-Wall -Wextra -Werror -Wno-narrowing\nLOCAL_SRC_FILES := keystore.cpp"),
    ("system/security/keystore/Android.mk", "-Wall -Wextra -Werror\nLOCAL_SRC_FILES := keystore_client.cpp", "-Wall -Wextra -Werror -Wno-narrowing\nLOCAL_SRC_FILES := keystore_client.cpp"),
    # libjpeg's fast copy reads "UINT32" as long: 8 bytes on 64 bit (Bitmap.compress(JPEG) overran the heap and crashed)
    ("external/jpeg/jccolor.c", "typedef unsigned long UINT32;", "typedef unsigned int UINT32;"),
    # FLAC is configured with 32-bit pointers: its aligned allocations lost the upper half
    ("external/flac/libFLAC/memory.c", "(void*)(((unsigned)x + 31) & -32)", "(void*)(((unsigned long)x + 31) & ~31UL)"),
    ("frameworks/base/media/jni/android_media_MediaMetadataRetriever.cpp", "setRetriever(env, thiz, (int)retriever);", "setRetriever(env, thiz, retriever);"),
    # the converter missed this one: the new object's pointer went through an int (Gallery died on a video thumbnail)
    ("frameworks/base/media/jni/android_media_MediaMetadataRetriever.cpp", "jobject thiz, int retriever)", "jobject thiz, MediaMetadataRetriever* retriever)"),
    # fixed-point code that counts on wrapping and punning: gcc 4.9 -O2 made dit_fft() loop for ever on AArch64
    ("external/aac/Android.mk", "LOCAL_CFLAGS := -DANDROID\n", "LOCAL_CFLAGS := -DANDROID\nLOCAL_CFLAGS += -fno-strict-aliasing -fwrapv -O1\n"),
    ("external/aac/libFDK/include/common_fix.h", "!defined(__x86_64__)", "!defined(__x86_64__) && !defined(__aarch64__)"),
    # AAC is fixed point on 32-bit LONG: the library says so for x86_64 only
    ("external/aac/libSYS/include/machine_type.h", "#ifdef __x86_64__", "#if defined(__x86_64__) || defined(__aarch64__)"),
    # 5.1 bionic has no fdprintf (it is dprintf)
    ("system/media/camera/src/Android.mk", "include $(BUILD_SHARED_LIBRARY)", "LOCAL_CFLAGS += -Dfdprintf=dprintf\ninclude $(BUILD_SHARED_LIBRARY)"),
    # this define hides <sys/types.h> of 5.1 (same include guard)
    ("external/aac/libSYS/include/genericStds.h", "#define _SYS_TYPES_H_", "#include <sys/types.h>  /* a64 */"),
    ("external/aac/libSYS/src/cmdl_parser.cpp", "#define _SYS_TYPES_H_", "#include <sys/types.h>  /* a64 */"),
    # the AAC library knows no AArch64 (its x86 choices are the right ones); RTSP's MD5 is in libcrypto
    ("external/aac/libFDK/include/FDK_archdef.h", "#elif defined(__x86__)", "#elif defined(__x86__) || defined(__aarch64__)"),
    ("frameworks/av/media/libmediaplayerservice/Android.mk", "LOCAL_SHARED_LIBRARIES :=       \\\n", "LOCAL_SHARED_LIBRARIES :=       \\\n    libcrypto                   \\\n"),
    # 5.1 bionic has no sys/atomics.h (both return the old value, like cutils)
    ("frameworks/av/media/libstagefright/MediaBuffer.cpp", "#include <sys/atomics.h>\n", "#include <cutils/atomic.h>\n"),
    ("frameworks/av/media/libstagefright/MediaBuffer.cpp", "__atomic_dec(&mRefCount)", "android_atomic_dec((volatile int32_t*) &mRefCount)"),
    ("frameworks/av/media/libstagefright/MediaBuffer.cpp", "__atomic_inc(&mRefCount)", "android_atomic_inc((volatile int32_t*) &mRefCount)"),
    # x86_64 headers do not pull sys/types.h in through byteswap.h (u_int32_t)
    ("system/core/libmincrypt/sha.c", "#include <memory.h>\n", "#include <memory.h>\n#include <sys/types.h>\n"),
    # an Android ioctl that the 5.1 uapi headers no longer declare
    ("system/core/libnetutils/ifc_utils.c", "#include <linux/sockios.h>\n",
     "#include <linux/sockios.h>\n#ifndef SIOCKILLADDR\n#define SIOCKILLADDR 0x8939\n#endif\n"),
    # 5.1 bionic has no *_tz functions and no strftime_locale (4.2.2 extensions).
    # shortcut: zone and locale are ignored (the VM runs in GMT, English); port bionic 4.2.2's tzcode if an app needs it
    ("system/core/include/cutils/tztime.h", "#include <bionic_time.h>\n",
     "struct strftime_locale {\n    const char *mon[12], *month[12], *standalone_month[12], *wday[7], *weekday[7];\n"
     "    const char *X_fmt, *x_fmt, *c_fmt, *am, *pm, *date_fmt;\n};\n"
     "#define mktime_tz(tmp, tz) mktime(tmp)\n#define localtime_tz(timep, tmp, tz) localtime_r(timep, tmp)\n"
     "#define strftime_tz(s, max, format, tm, locale) strftime(s, max, format, tm)\n"),
    # pthread_cond_timedwait_relative_np is declared but not in the LP64 libc
    ("system/media/audio_utils/echo_reference.c", "        pthread_cond_timedwait_relative_np(&er->cond, &er->lock, &ts);\n",
     "        { struct timespec now; clock_gettime(CLOCK_REALTIME, &now);\n"
     "          ts.tv_sec += now.tv_sec; ts.tv_nsec = ts.tv_nsec * 1000000 + now.tv_nsec;\n"
     "          if (ts.tv_nsec >= 1000000000) { ts.tv_sec++; ts.tv_nsec -= 1000000000; }\n"
     "          pthread_cond_timedwait(&er->cond, &er->lock, &ts); }\n"),
    # prop_info is opaque in 5.1
    ("hardware/libhardware_legacy/wifi/wifi.c", "pi->serial", "__system_property_serial(pi)"),
    # an Android evdev ioctl of 4.2.2's linux/input.h
    ("frameworks/base/services/input/EventHub.cpp", "#include <sha1.h>\n",
     "#include <sha1.h>\n#ifndef EVIOCSSUSPENDBLOCK\n#define EVIOCSSUSPENDBLOCK _IOW('E', 0x91, int)\n#endif\n"),
    ("frameworks/base/services/input/Android.mk", "libhardware_legacy \\\n", "libhardware_legacy \\\n    libcrypto \\\n"),
    ("frameworks/base/services/input/Android.mk", "include $(BUILD_SHARED_LIBRARY)",
     "LOCAL_C_INCLUDES += external/openssl/include\ninclude $(BUILD_SHARED_LIBRARY)"),
    ("frameworks/base/core/jni/com_android_internal_content_NativeLibraryHelper.cpp",
     "    struct stat st;\n    if (!isFileDifferent(", "    struct stat64 st;\n    if (!isFileDifferent("),
    ("frameworks/base/core/jni/com_android_internal_os_Zygote.cpp", "#include <linux/capability.h>",
     "#include <sys/capability.h>\n#include <linux/capability.h>"),
    # arm64.patch builds libEGL without GLES tracing, so there is no setGLDebugLevel
    ("frameworks/base/core/jni/android/opengl/util.cpp", "    setGLDebugLevel(1);\n", "    // no GLES tracing in this image\n"),
    # name the registration that fails (stock logs it only in debug builds, and not the pending exception)
    ("frameworks/base/core/jni/AndroidRuntime.cpp", "        if (array[i].mProc(env) < 0) {\n",
     "        if (array[i].mProc(env) < 0) {\n            ALOGE(\"a64: JNI registration %d of %d failed\", (int) i, (int) count);\n"
     "            if (env->ExceptionCheck()) env->ExceptionDescribe();\n"),
]

arch = sys.argv[2] if len(sys.argv) > 2 else "arm64"
for path, old, new in FIXES:
    p = sys.argv[1] + "/" + path
    s = open(p, encoding="latin-1").read()   # bytes as they are (some sources are not UTF-8)
    if new in s:
        continue
    assert old in s, (path, old)
    open(p, "w", encoding="latin-1").write(s.replace(old, new))

# H.264 decoder: data[-width] with an unsigned width reaches 4 GB ahead on 64 bit (mediaserver crashed on the first frame)
for name in ("deblocking", "reconstruct", "intra_prediction"):
    p = sys.argv[1] + "/frameworks/av/media/libstagefright/codecs/on2/h264dec/source/h264bsd_%s.c" % name
    s = open(p, encoding="latin-1").read()
    t = re.sub(r"\[-(imageWidth|tableWidth|width)\b", r"[-(int)\1", s)
    t = re.sub(r"\[(\d+)-i\]", r"[\1-(int)i]", t)   # the same with above[6-i], i unsigned (plane prediction)
    if t != s:
        open(p, "w", encoding="latin-1").write(t)

# installd hardcodes the phone's instruction set for ART's cache and dex2oat
for path, old, new in (("frameworks/base/cmds/installd/installd.h", "/data/dalvik-cache/arm/", "/data/dalvik-cache/%s/" % arch),
                       ("frameworks/base/cmds/installd/commands.c", "--instruction-set=arm\"", "--instruction-set=%s\"" % arch),
                       ("frameworks/base/cmds/installd/commands.c", "/data/dalvik-cache/arm/.jbr", "/data/dalvik-cache/%s/.jbr" % arch)):
    p = sys.argv[1] + "/" + path
    s = open(p).read()
    assert old in s or new in s, (path, old)
    open(p, "w").write(s.replace(old, new))
