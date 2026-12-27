# x86_64 test target (QEMU/KVM and PCs). Same product as jbr_qemu_arm, other architecture.
$(call inherit-product, device/jbr/qemu_arm/jbr_qemu_arm.mk)
PRODUCT_NAME := jbr_qemu_x86_64
PRODUCT_DEVICE := qemu_x86_64
