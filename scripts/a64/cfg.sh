# Inside the build container: the AndroidConfig.h of an x86_64 device target (5.1 ships none; the arm64 one with another CPU).
[ "$ARCH" = x86_64 ] || exit 0
mkdir -p /work/cfg
sed 's/#define ARCH_AARCH64/#define ARCH_X86_64/' /w/ref/android-5.1/build/core/combo/include/arch/linux-arm64/AndroidConfig.h > /tmp/AndroidConfig.h
cmp -s /tmp/AndroidConfig.h /work/cfg/AndroidConfig.h || cp /tmp/AndroidConfig.h /work/cfg/AndroidConfig.h
