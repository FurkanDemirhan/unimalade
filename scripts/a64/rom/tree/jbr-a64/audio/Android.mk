# Sound of the x86_64 PC image: audio HAL over tinyalsa and a small audio server (inner-build.sh builds this for x86_64 only).
LOCAL_PATH := $(call my-dir)

include $(CLEAR_VARS)
LOCAL_SRC_FILES := audio_hw.c
LOCAL_C_INCLUDES := external/tinyalsa/include
LOCAL_SHARED_LIBRARIES := libcutils liblog libtinyalsa
LOCAL_MODULE := audio.primary.jbrqemu
LOCAL_MODULE_PATH := $(TARGET_OUT_SHARED_LIBRARIES)/hw
LOCAL_MODULE_TAGS := optional
include $(BUILD_SHARED_LIBRARY)

include $(CLEAR_VARS)
LOCAL_SRC_FILES := audioserver.cpp
LOCAL_C_INCLUDES := frameworks/av/services/audioflinger $(call include-path-for, audio-effects) $(call include-path-for, audio-utils)
LOCAL_SHARED_LIBRARIES := libaudioflinger libbinder libutils libcutils liblog
LOCAL_MODULE := jbr-audioserver
LOCAL_MODULE_TAGS := optional
include $(BUILD_EXECUTABLE)
