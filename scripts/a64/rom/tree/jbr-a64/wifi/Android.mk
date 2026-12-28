LOCAL_PATH := $(call my-dir)
include $(CLEAR_VARS)
LOCAL_SRC_FILES := driver_cmd.c
LOCAL_MODULE := lib_driver_cmd_jbr
LOCAL_MODULE_TAGS := optional
include $(BUILD_STATIC_LIBRARY)
