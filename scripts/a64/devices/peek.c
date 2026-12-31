/* peek ADDR...: read 32-bit device registers through /dev/mem (the sound test; busybox has no devmem) */
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/mman.h>
#include <unistd.h>
int main(int argc, char **argv) {
    long page = sysconf(_SC_PAGESIZE);
    int fd = open("/dev/mem", O_RDONLY | O_SYNC);
    if (fd < 0) { perror("/dev/mem"); return 1; }
    for (int i = 1; i < argc; i++) {
        unsigned long a = strtoul(argv[i], 0, 0);
        char *m = mmap(0, page, PROT_READ, MAP_SHARED, fd, a & ~(page - 1));
        if (m == MAP_FAILED) { perror("mmap"); return 1; }
        printf("%08lx: %08x\n", a, *(volatile uint32_t *)(m + (a & (page - 1))));
        fflush(stdout);
        munmap(m, page);
    }
    return 0;
}
