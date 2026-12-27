# x86_64: the arm64 combo (everything that is about 64 bits) with the CPU's names. 4.2.2 has no x86_64 of its own.
jbr_emulation := elf_x86_64
jbr_uapi_asm := asm-x86
jbr_libm := amd64
include $(BUILD_COMBOS)/TARGET_linux-arm64.mk
