# VROOOM (github.com/google/vrooom, Apache 2.0), the software Vulkan driver, for the arm64 (or x86_64) guest, and what 4.2.2 lacks for it:
#   libvulkan_vrooom.so  the driver as cargo builds it for aarch64-linux-android
#   libvulkan.so         vkGetInstanceProcAddr -> the driver's ICD entry (no Android Vulkan loader, no WSI: Zink only, not for apps)
#   libnativewindow.so   AHardwareBuffer stubs that fail (API 26; the driver links them, Zink never calls them)
# -> /work/vk-dest (image.sh puts them into /system/lib). Needs the clone in artifacts/scratch/a64/gfx/vrooom.
. /w/scripts/a64/gfx/env.sh
export RUSTUP_HOME=/work/rust/rustup CARGO_HOME=/work/rust/cargo PATH=/work/rust/cargo/bin:$PATH
[ -x $CARGO_HOME/bin/cargo ] || { cp /o/dl/rustup-init /tmp/; chmod 755 /tmp/rustup-init
  /tmp/rustup-init -y --no-modify-path --profile minimal --default-toolchain stable -t $CPU-linux-android >/work/rustup.log 2>&1 || { tail /work/rustup.log; exit 1; }; }
[ -d "$(rustc --print sysroot)/lib/rustlib/$CPU-linux-android/lib" ] || rustup target add $CPU-linux-android
U=$(echo ${CPU}_LINUX_ANDROID | tr a-z A-Z)
D=/work/vk-dest$S; mkdir -p $D /tmp/stub
{ grep -rohE '\b(AHardwareBuffer|ANativeWindow)_[a-zA-Z_]+\(' /o/vrooom/crates/vrooom-icd/src | tr -d '(' | sort -u | sed 's/.*/long &(void) { return -1; }/'
  # API 30 wrapper the driver imports: the system call
  printf '#include <sys/syscall.h>\n#include <unistd.h>\nint memfd_create(const char* n, unsigned f) { return syscall(__NR_memfd_create, n, f); }\n'; } > /tmp/stub/nw.c
$T/bin/cc -shared -fPIC -Wl,-soname,libnativewindow.so /tmp/stub/nw.c -o $D/libnativewindow.so
export CARGO_TARGET_${U}_LINKER=$T/bin/cc RUSTFLAGS="-L $D"
CARGO_TARGET_DIR=/work/vrooom-build$S cargo build --release -j$J --manifest-path /o/vrooom/Cargo.toml -p vrooom-icd --lib \
  --target $CPU-linux-android --locked > /work/vrooom$S.log 2>&1 || { grep -m20 -E "^error|^  -->|undefined" /work/vrooom$S.log; tail -5 /work/vrooom$S.log; exit 1; }
cp /work/vrooom-build$S/$CPU-linux-android/release/libvulkan_vrooom.so $D/
cat > /tmp/stub/vk.c <<'C'
/* what Zink looks up in libvulkan.so; vkGetDeviceProcAddr is an instance function, so remember the instance */
void* vk_icdGetInstanceProcAddr(void*, const char*);
static void* instance;
void* vkGetInstanceProcAddr(void* i, const char* n) { if (i) instance = i; return vk_icdGetInstanceProcAddr(i, n); }
void* vkGetDeviceProcAddr(void* dev, const char* n) {
    void* (*get)(void*, const char*) = vk_icdGetInstanceProcAddr(instance, "vkGetDeviceProcAddr");
    return get ? get(dev, n) : 0;
}
C
$T/bin/cc -shared -fPIC -Wl,-soname,libvulkan.so /tmp/stub/vk.c -L $D -lvulkan_vrooom -o $D/libvulkan.so
for f in $D/*.so; do llvm-strip-19 $f; echo "$f $(stat -c %s $f)"; done
$CARGO_HOME/bin/rustc -V; llvm-readelf-19 -d $D/libvulkan_vrooom.so | grep NEEDED
