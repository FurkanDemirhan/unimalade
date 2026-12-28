include device/jbr/qemu_arm64/BoardConfig.mk
TARGET_ARCH := x86_64
TARGET_CPU_ABI := x86_64
TARGET_TOOLS_PREFIX := /work/gcc/bin/x86_64-linux-android-
# Wi-Fi: nl80211 (docs/spikes/X64-port.md)
WPA_SUPPLICANT_VERSION := VER_0_8_X
BOARD_WPA_SUPPLICANT_DRIVER := NL80211
BOARD_WPA_SUPPLICANT_PRIVATE_LIB := lib_driver_cmd_jbr
