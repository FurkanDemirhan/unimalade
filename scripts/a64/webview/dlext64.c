/* arm64 libjbrdlext (preloaded into zygote): the libc symbols Cromite 153 imports that bionic 5.1 lacks. The 32-bit phone
 * has these in external/jbr-dlext/libc_*.c, which clash with 5.1's own declarations; the NDK stubs for libandroid come
 * from external/jbr-dlext/stub_libandroid.c. */
#include <errno.h>
#include <netinet/in.h>
#include <stdint.h>
#include <stdlib.h>
#include <sys/mman.h>
#include <sys/syscall.h>
#include <sys/uio.h>
#include <unistd.h>
#include <sys/system_properties.h>

/* 5.1's header has them as static constants; a library of today wants the symbols */
const struct in6_addr jbr_in6addr_any __asm__("in6addr_any") = IN6ADDR_ANY_INIT;
const struct in6_addr jbr_in6addr_loopback __asm__("in6addr_loopback") = IN6ADDR_LOOPBACK_INIT;

/* what Android's bionic answers: the property (17 here), so that nothing newer than asked for at build time is tried */
int android_get_device_api_level(void) {
    char value[PROP_VALUE_MAX] = "";
    __system_property_get("ro.build.version.sdk", value);
    return atoi(value);
}

void __system_property_read_callback(const prop_info* pi,
        void (*callback)(void* cookie, const char* name, const char* value, uint32_t serial), void* cookie) {
    char name[PROP_NAME_MAX], value[PROP_VALUE_MAX];
    __system_property_read(pi, name, value);
    callback(cookie, name, value, __system_property_serial(pi));
}

int futimes(int fd, const struct timeval tv[2]) {
    struct timespec ts[2];
    if (tv != NULL) {
        int i;
        for (i = 0; i < 2; i++) { ts[i].tv_sec = tv[i].tv_sec; ts[i].tv_nsec = tv[i].tv_usec * 1000; }
    }
    return syscall(__NR_utimensat, fd, NULL, tv != NULL ? ts : NULL, 0);
}

int posix_madvise(void* address, size_t size, int advice) {
    if (advice == 4 /* DONTNEED: must not discard data */) return 0;
    return madvise(address, size, advice) == -1 ? errno : 0;
}

/* shortcut: no child processes through posix_spawn (only Chromium's crash handler would ask); it gets "not implemented" */
int posix_spawn(void) { return ENOSYS; }
int posix_spawnp(void) { return ENOSYS; }

ssize_t process_vm_readv(pid_t pid, const struct iovec* local, unsigned long nlocal, const struct iovec* remote,
        unsigned long nremote, unsigned long flags) {
    return syscall(__NR_process_vm_readv, pid, local, nlocal, remote, nremote, flags);
}
