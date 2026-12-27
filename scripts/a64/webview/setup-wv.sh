#!/bin/sh
# Inside the builder, from rom/setup.sh with A64_WEBVIEW=1: tree = /aosp. On arm64 bionic 5.1 has most of what external/jbr-dlext
# adds to the phone's 4.2.2 bionic (and those files do not compile there): libjbrdlext is the NDK stubs and dlext64.c.
W=/w/scripts/a64/webview
cp $W/dlext.map /aosp/external/jbr-dlext/a64.map
cp $W/dlext64.c /aosp/external/jbr-dlext/dlext64.c
python3 - <<'PY'
p = "/aosp/external/jbr-dlext/Android.mk"
s = open("/w/aosp-art/external/jbr-dlext/Android.mk").read()   # from the tree each time: idempotent
i = s.index("LOCAL_SRC_FILES := dlext.c"); j = s.index("\n", i)
s = s[:i] + ("LOCAL_SRC_FILES := stub_libandroid.c dlext64.c\n"
             "LOCAL_LDFLAGS := -Wl,--version-script=$(LOCAL_PATH)/a64.map") + s[j:]
open(p, "w").write(s)
PY
