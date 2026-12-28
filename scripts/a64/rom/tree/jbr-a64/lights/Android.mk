# The J7's touch key lights (lights.jbrj7; devices/mkimage.sh copies it to lights.default.so)
LOCAL_PATH := $(call my-dir)
include $(CLEAR_VARS)
LOCAL_MODULE := lights.jbrj7
LOCAL_MODULE_PATH := $(TARGET_OUT_SHARED_LIBRARIES)/hw
LOCAL_MODULE_TAGS := optional
LOCAL_SRC_FILES := lights_j7.c
include $(BUILD_SHARED_LIBRARY)
