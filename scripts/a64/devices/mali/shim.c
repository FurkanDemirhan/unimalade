/* libnativewindow.so for the Exynos 7870 Mali blob (Android 11 build) on our bionic: the five AHardwareBuffer calls it
 * imports (they fail: no gralloc of its kind yet) and the seven fortify checks that 5.1's libc does not have. */
typedef unsigned long size_t;
typedef long ssize_t;
extern size_t fread(void *, size_t, size_t, void *), fwrite(const void *, size_t, size_t, void *);
extern char *getcwd(char *, size_t);
extern void *memchr(const void *, int, size_t);
extern int poll(void *, unsigned long, int), ppoll(void *, unsigned long, const void *, const void *);
extern ssize_t readlink(const char *, char *, size_t), write(int, const void *, size_t);

int AHardwareBuffer_allocate(const void *d, void **o) { if (o) *o = 0; return -38; }
void AHardwareBuffer_acquire(void *b) {}
void AHardwareBuffer_release(void *b) {}
void AHardwareBuffer_describe(const void *b, void *d) {}
const void *AHardwareBuffer_getNativeHandle(const void *b) { return 0; }

size_t __fread_chk(void *p, size_t s, size_t n, void *f, size_t max) { if (s && n > max / s) __builtin_trap(); return fread(p, s, n, f); }
size_t __fwrite_chk(const void *p, size_t s, size_t n, void *f, size_t max) { if (s && n > max / s) __builtin_trap(); return fwrite(p, s, n, f); }
char *__getcwd_chk(char *b, size_t n, size_t max) { if (n > max) __builtin_trap(); return getcwd(b, n); }
void *__memchr_chk(const void *p, int c, size_t n, size_t max) { if (n > max) __builtin_trap(); return memchr(p, c, n); }
int __poll_chk(void *f, unsigned long n, int t, size_t max) { if (n > max / 8) __builtin_trap(); return poll(f, n, t); }
int __ppoll_chk(void *f, unsigned long n, const void *t, const void *m, size_t max) { if (n > max / 8) __builtin_trap(); return ppoll(f, n, t, m); }
ssize_t __readlink_chk(const char *p, char *b, size_t n, size_t max) { if (n > max) __builtin_trap(); return readlink(p, b, n); }
ssize_t __write_chk(int fd, const void *p, size_t n, size_t max) { if (n > max) __builtin_trap(); return write(fd, p, n); }
