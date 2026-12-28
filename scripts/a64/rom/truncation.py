#!/usr/bin/env python3
"""Pointer truncation is an error: every "loses precision" / int-pointer warning in the build log must be listed here as
harmless, with its reason (the arm64 combo compiles with -fpermissive, so the compiler itself only warns).
usage: truncation.py build.log TREE     exit 1 = a warning that is not listed
shortcut: only files compiled in this run warn; a clean OUT_DIR is the full check."""
import re, sys

# (file regex, source line regex, reason)
HARMLESS = [
    (r"bluedroid/.*/gki_buffer\.c$", r"& 1", "alignment bit of a pointer"),
    (r"bluedroid/.*/(sdp_api|btm_acl|bta_jv_act)\.c$", r"TRACE_", "printed in a log line"),
    # shortcut: a DIR* in 32 bits, only in the OBEX file server, which no Android 4.2 profile starts
    (r"bluedroid/.*/bta_fs_co\.c$", r"refdata", "file-transfer server, not used"),
    # bluedroid: slot ids, a socket-thread index and a timeout in ms carried in a void* argument
    (r"bluedroid/.*/btif_sock_rfc\.c$", r"user_data|rs->id", "a socket slot id as callback cookie"),
    (r"bluedroid/.*/btif_sock_thread\.c$", r"\(void\*\)h\b|\(int\)arg", "a thread slot index"),
    (r"bluedroid/.*/uipc\.c$", r"\(int\)param", "a timeout in ms"),
    (r"bluedroid/bta/.*bta_jv_act\.c$", r"APPL_TRACE_DEBUG", "printed in a log line"),
    # media stack, each line read: a counter as an id, log output, pointer differences and alignment bits, thread exit
    # codes, MTP's 32-bit properties
    (r"libstagefright/omx/OMX\.cpp$", r"mNodeCounter", "a counter used as the node id"),
    (r"external/jhead/exif\.c$", r"\(int\)", "printed in a log line"),
    (r"codecs/on2/h264dec/", r"ALIGN\(", "ALIGN adds a small difference to the pointer"),
    (r"codecs/m4v_h263/", r"\((uint32|UInt)\) ?[a-zA-Z]", "alignment bits and end-of-buffer compares"),
    (r"libstagefright/(AAC|AMR|MPEG4)Writer\.cpp$", r"\(status_t\)|threadFunc|\(void \*\) err", "a status as a thread's exit value"),
    (r"android_mtp_Mtp(Database|Device)\.cpp$", r"put(U)?Int32\(longValue|&length", "32-bit MTP values"),
    (r"libcameraservice/Camera(Service|Client)\.cpp$", r"\(int\) user|\(void \*\)mCameraId", "a camera number passed as a callback cookie"),
    (r"libnl_2/genl/genl\.c$", r"nl80211_genl_id|gf_id", "a family id kept in a pointer (libnl_2's cache stub)"),
    (r"libnl_2/netlink\.c$", r"\(int\) hdr", "stock bug of nl_sendmsg (pointer as flags, broken on 32-bit too); not called by wpa_supplicant"),
    (r"external/jpeg/jdcolor\.c$", r".", "low bits of a pointer, alignment test"),
    (r"servicemanager/binder\.c$", r"\(uint32_t\) ?ptr", "the pointer-typed value is a 32-bit binder handle"),
    (r"libs/hwui/DisplayListRenderer\.h$", r".", "hwui is not built: no code of this header is called"),
    (r"androidfw/ResourceTypes\.cpp$", r"ALOGW|%p|\)\(.*\)|dtohl|dtohs|^\s*\(void\*\)", "offsets printed with %p in a log call"),
    (r"android_opengl_GLES\w*\.cpp$|gles_jni_GLImpl\.cpp$", r"\(const GLvoid ?\*\)offset", "offset into a bound GL buffer, not an address"),
    (r"android_opengl_GLES20\.cpp$", r"\(char ?\*\)(name|source)", "stock bug of a deprecated overload (broken on 32-bit too)"),
    (r"android_util_AssetManager\.cpp$", r"cookie|getTableCookie", "asset cookies are small indices"),
    (r"android_debug_JNITest\.cpp$", r".", "developer test code"),
    (r"gles_jni_EGLImpl\.cpp$", r"nativeConfigs|gConfig_EGLConfigFieldID", "EGLConfig from libEGL is a small number (Mesa's own, or tagged by gfx-mali.patch)"),
    (r"libs/EGL/eglApi\.cpp$", r"uint32_t\(display\)", "the display parameter is a small id"),
    (r"libs/binder/(IPCThreadState|Parcel)\.cpp$", r"\(void\*\)err", "error code printed as a pointer"),
    (r"libagl/egl\.cpp$", r"\(EGLConfig\)i|\(void\*\)error", "config index, error code"),
    (r"system/core/init/logo\.c$", r"KD_GRAPHICS", "ioctl constant"),
    # Pico: a validity mark made from the low bits of the address (set and checked the same way), and alignment
    (r"external/svox/pico/lib/pico\w+\.c$", r"MAGIC_NUMBER|PICOOS_ALIGN_SIZE", "address bits as a magic number, alignment"),
    (r"system/core/adb/(transport_local|services)\.c$", r"cookie|port|arg\b|pid|atoi", "small integers (fd, port, pid) passed through void*"),
    (r"libpixelflinger/codeflinger/", r"CONTEXT_(ADDR_)?(LOAD|STORE)|GGL_OFFSETOF", "offset of a field in context_t"),
    (r"modules/gralloc/gralloc\.cpp$", r"hnd->offset = ", "offset inside the framebuffer"),
    (r"VibratorService\.cpp$", r"vibrator_on\(timeout_ms\)", "a duration in ms, not a handle"),
    (r"android_opengl_EGL14\.cpp$", r"\(EGLNativeDisplayType\)display_id|\(EGLClientBuffer\)buffer", "public int parameter: a display id; a buffer pointer cannot fit the API"),
]
WARN = re.compile(r"^(\S+?):(\d+):\d+: (?:warning|error): .*(loses precision|to pointer from integer|from pointer to integer|int-to-pointer|pointer-to-int)")
# -Wconversion: a handle (jlong, intptr_t) or a pointer given to an int (an int parameter, local or return value); nothing else
# of the many conversion warnings. An explicit (int) cast of a jlong stays silent.
NARROW = re.compile(r"^(\S+?):(\d+):\d+: warning: (?:conversion to .(?:j?int|unsigned int|u?int32_t)(?: \{aka [^}]*\})?. from .(?:jlong|u?intptr_t)\b"
                    r"|invalid conversion from .[^']*\*[^']*. to .(?:j?int|unsigned int|u?int32_t)\b)")

log, tree = sys.argv[1:]
bad, seen = [], set()
for line in open(log, errors="replace"):
    m = WARN.match(line) or NARROW.match(line)
    if not m or (m.group(1), m.group(2)) in seen:
        continue
    seen.add((m.group(1), m.group(2)))
    path = m.group(1)
    text = open(path if path.startswith("/") else tree + "/" + path, errors="replace").read().split("\n")[int(m.group(2)) - 1]
    if not any(re.search(f, path) and re.search(t, text) for f, t, _ in HARMLESS):
        bad.append("%s:%s: %s" % (path, m.group(2), text.strip()))
for b in bad:
    print("pointer truncation: " + b)
print("truncation check: %d warnings, %d not listed as harmless" % (len(seen), len(bad)))
sys.exit(1 if bad else 0)
