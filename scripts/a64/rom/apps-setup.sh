#!/bin/sh
# Inside the builder, from setup.sh: what the apps' native code and the media stack need on a 64-bit target. tree = /aosp.
# The app JNI makefiles ask for an NDK (none for these targets in 4.2.2): build them against the platform and its STLport.
python3 - <<'PY'
import re
for f in ("packages/inputmethods/LatinIME/native/jni", "packages/apps/Gallery2/jni", "packages/apps/Camera/jni"):
    p = "/aosp/%s/Android.mk" % f
    s = open("/w/aosp-art/%s/Android.mk" % f).read()   # from the tree each time: idempotent
    s = re.sub(r"(?m)^\s*LOCAL_(SDK_VERSION|NDK_STL_VARIANT)\b.*\n", "", s)
    s = re.sub(r"(?m)^include \$\(BUILD_(SHARED|STATIC)_LIBRARY\)",
               "LOCAL_C_INCLUDES += bionic external/stlport/stlport\nLOCAL_SHARED_LIBRARIES += libstlport\n"
               "LOCAL_C_INCLUDES += frameworks/native/include/media/openmax\n\\g<0>", s)
    s = s.replace("-ljnigraphics", "").replace("-lEGL", "").replace("-lGLESv2", "").replace("-llog", "")
    if f.endswith("Gallery2/jni"):
        s = s.replace("include $(BUILD_SHARED_LIBRARY)", "LOCAL_SHARED_LIBRARIES += liblog libEGL libjnigraphics\ninclude $(BUILD_SHARED_LIBRARY)")
    if f.endswith("Camera/jni"):
        s = s.replace("include $(BUILD_SHARED_LIBRARY)", "LOCAL_SHARED_LIBRARIES += liblog libGLESv2\ninclude $(BUILD_SHARED_LIBRARY)")
    open(p, "w").write(s)
PY
