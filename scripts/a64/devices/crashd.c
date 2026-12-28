/* A small arm64 debuggerd (AOSP 4.2.2's has no arm64 backtrace): the linker's crash handler connects to
 * "@android:debuggerd" (4.2.2's linker) or "@android:debuggerd64" (the newer linker of the Mali image), we attach, wait for the signal to come again and write a tombstone with registers,
 * frame-pointer backtrace, symbols and maps to /data/tombstones and (without maps) to the log.
 * Installed as /system/bin/debuggerd by mkimage.sh. Root; answers only about the caller's own threads. */
#define _GNU_SOURCE
#include <elf.h>
#include <fcntl.h>
#include <signal.h>
#include <stdarg.h>
#include <stddef.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <poll.h>
#include <sys/ptrace.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/uio.h>
#include <sys/un.h>
#include <sys/user.h>
#include <sys/wait.h>
#include <unistd.h>

static FILE *out;
static int logfd = -1, to_log = 1;

static void p(const char *fmt, ...) {
    char s[512];
    va_list a;
    va_start(a, fmt);
    vsnprintf(s, sizeof s, fmt, a);
    va_end(a);
    fprintf(out, "%s\n", s);
    if (to_log && logfd >= 0) {
        char prio = 4;   /* ANDROID_LOG_INFO */
        struct iovec v[3] = {{&prio, 1}, {"DEBUG", 6}, {s, strlen(s) + 1}};
        if (writev(logfd, v, 3) < 0) logfd = -1;
    }
}

struct map { unsigned long start, end, off; char perm[5], path[192]; };
static struct map maps[4096];
static int nmaps;

static void read_maps(int pid) {
    char f[64], line[512];
    snprintf(f, sizeof f, "/proc/%d/maps", pid);
    FILE *m = fopen(f, "r");
    for (nmaps = 0; m && nmaps < 4096 && fgets(line, sizeof line, m); nmaps++) {
        struct map *x = &maps[nmaps];
        x->path[0] = 0;
        sscanf(line, "%lx-%lx %4s %lx %*s %*s %191[^\n]", &x->start, &x->end, x->perm, &x->off, x->path);
    }
    if (m) fclose(m);
}

static struct map *find(unsigned long a) {
    for (int i = 0; i < nmaps; i++)
        if (a >= maps[i].start && a < maps[i].end) return &maps[i];
    return 0;
}

/* file offset -> ELF address, and the function there (.symtab or .dynsym) */
static void symbol(const char *path, unsigned long off, unsigned long *vaddr, char *name, size_t n) {
    name[0] = 0;
    *vaddr = off;
    int fd = open(path, O_RDONLY);
    struct stat st;
    if (fd < 0) return;
    if (fstat(fd, &st) || st.st_size < (off_t)sizeof(Elf64_Ehdr)) { close(fd); return; }
    size_t size = st.st_size;
    char *b = mmap(0, size, PROT_READ, MAP_PRIVATE, fd, 0);
    close(fd);
    if (b == MAP_FAILED) return;
    Elf64_Ehdr *e = (void *)b;
    if (!memcmp(e->e_ident, ELFMAG, 4) && e->e_ident[EI_CLASS] == ELFCLASS64 &&
        e->e_phoff + e->e_phnum * sizeof(Elf64_Phdr) <= size) {
        Elf64_Phdr *ph = (void *)(b + e->e_phoff);
        for (int i = 0; i < e->e_phnum; i++)
            if (ph[i].p_type == PT_LOAD && off >= ph[i].p_offset && off < ph[i].p_offset + ph[i].p_filesz)
                *vaddr = off - ph[i].p_offset + ph[i].p_vaddr;
        if (e->e_shoff && e->e_shoff + e->e_shnum * sizeof(Elf64_Shdr) <= size) {
            Elf64_Shdr *sh = (void *)(b + e->e_shoff);
            for (int i = 0; i < e->e_shnum && !name[0]; i++) {
                if (sh[i].sh_type != SHT_SYMTAB && sh[i].sh_type != SHT_DYNSYM) continue;
                if (sh[i].sh_link >= e->e_shnum || sh[i].sh_offset + sh[i].sh_size > size) continue;
                Elf64_Shdr *str = &sh[sh[i].sh_link];
                Elf64_Sym *s = (void *)(b + sh[i].sh_offset);
                for (size_t k = 0; k < sh[i].sh_size / sizeof *s; k++)
                    if (ELF64_ST_TYPE(s[k].st_info) == STT_FUNC && *vaddr >= s[k].st_value &&
                        *vaddr < s[k].st_value + s[k].st_size && str->sh_offset + s[k].st_name < size) {
                        snprintf(name, n, "%s+%lu", b + str->sh_offset + s[k].st_name, *vaddr - s[k].st_value);
                        break;
                    }
            }
        }
    }
    munmap(b, size);
}

static void frame(const char *tag, int i, unsigned long pc) {
    struct map *m = find(pc);
    char name[256] = "";
    unsigned long rel = pc;
    if (m && m->path[0] == '/') symbol(m->path, pc - m->start + m->off, &rel, name, sizeof name);
    else if (m) rel = pc - m->start;
    p("    %s%02d pc %012lx  %s%s%s%s", tag, i, rel, m ? m->path : "?", name[0] ? " (" : "", name, name[0] ? ")" : "");
}

static int peek(int tid, unsigned long a, unsigned long *v) {
    struct iovec l = {v, 8}, r = {(void *)a, 8};
    return process_vm_readv(tid, &l, 1, &r, 1, 0) == 8;
}

static void dump(int pid, int tid, int sig) {
    char f[64], cmd[128] = "", comm[32] = "";
    snprintf(f, sizeof f, "/proc/%d/cmdline", pid);
    int fd = open(f, O_RDONLY);
    if (fd >= 0) { if (read(fd, cmd, sizeof cmd - 1) < 0) cmd[0] = 0; close(fd); }
    snprintf(f, sizeof f, "/proc/%d/comm", tid);
    fd = open(f, O_RDONLY);
    if (fd >= 0) { if (read(fd, comm, sizeof comm - 1) > 0) comm[strcspn(comm, "\n")] = 0; close(fd); }
    siginfo_t si;
    memset(&si, 0, sizeof si);
    ptrace(PTRACE_GETSIGINFO, tid, 0, &si);
    struct user_regs_struct r;
    struct iovec io = {&r, sizeof r};
    memset(&r, 0, sizeof r);
    ptrace(PTRACE_GETREGSET, tid, (void *)NT_PRSTATUS, &io);
    read_maps(pid);

    p("*** *** *** *** *** *** *** *** *** *** *** *** *** *** *** ***");
    p("pid: %d, tid: %d, name: %s  >>> %s <<<", pid, tid, comm, cmd);
    p("signal %d, code %d, fault addr %016lx", sig, si.si_code, (unsigned long)si.si_addr);
    for (int i = 0; i < 31; i += 3)
        if (i < 30) p("    x%-2d %016llx  x%-2d %016llx  x%-2d %016llx", i, r.regs[i], i + 1, r.regs[i + 1], i + 2, r.regs[i + 2]);
    p("    x30 %016llx  sp  %016llx  pc  %016llx", r.regs[30], r.sp, r.pc);
    p("backtrace (pc, lr, then the frame-pointer chain):");
    int n = 0;
    frame("#", n++, r.pc);
    frame("#", n++, r.regs[30]);
    unsigned long fp = r.regs[29], next, lr;
    while (n < 64 && fp && !(fp & 7) && peek(tid, fp, &next) && peek(tid, fp + 8, &lr) && lr) {
        frame("#", n++, lr);
        if (next <= fp) break;
        fp = next;
    }
    p("code addresses on the stack (for frames without a frame pointer):");
    unsigned long v;
    for (unsigned long a = r.sp, k = 0; a < r.sp + 8192 && k < 48; a += 8) {
        if (!peek(tid, a, &v)) break;
        struct map *m = find(v);
        if (m && m->perm[2] == 'x') frame("s", k++, v);
    }
    to_log = 0;   /* the rest only in the file */
    p("memory:");
    int regs[] = {0, 1, 2, 3, 19, 20, 21, 22};
    for (unsigned i = 0; i < sizeof regs / sizeof *regs; i++) {
        unsigned long a = r.regs[regs[i]], w[4];
        if (peek(tid, a, &w[0]) && peek(tid, a + 8, &w[1]) && peek(tid, a + 16, &w[2]) && peek(tid, a + 24, &w[3]))
            p("    x%-2d -> %016lx %016lx %016lx %016lx", regs[i], w[0], w[1], w[2], w[3]);
    }
    p("code around pc (%llx - 64):", r.pc);
    for (unsigned long a = r.pc - 64; a < r.pc + 32; a += 8)
        if (peek(tid, a, &v)) p("    %012lx: %08lx %08lx", a, v & 0xffffffff, v >> 32);
    p("maps:");
    for (int i = 0; i < nmaps; i++)
        p("    %012lx-%012lx %s %08lx %s", maps[i].start, maps[i].end, maps[i].perm, maps[i].off, maps[i].path);
    to_log = 1;
}

static void handle(int c) {
    struct ucred cr;
    socklen_t len = sizeof cr;
    int msg[16] = {0};
    if (getsockopt(c, SOL_SOCKET, SO_PEERCRED, &cr, &len) || read(c, msg, sizeof msg) < 8) return;
    int tid = msg[1], status;
    char f[64];
    snprintf(f, sizeof f, "/proc/%d/task/%d", cr.pid, tid);
    if (access(f, F_OK) || ptrace(PTRACE_ATTACH, tid, 0, 0)) return;
    while (waitpid(tid, &status, __WALL) == tid && WIFSTOPPED(status)) {
        int sig = WSTOPSIG(status);
        if (sig == SIGSTOP) {   /* attached: let the handler return, the fault comes again */
            if (write(c, "", 1) != 1 || ptrace(PTRACE_CONT, tid, 0, 0)) break;
        } else if (sig == SIGSEGV || sig == SIGABRT || sig == SIGBUS || sig == SIGILL || sig == SIGFPE || sig == SIGSTKFLT) {
            char path[64];
            struct stat st;
            time_t oldest = 0;
            int slot = 0;
            mkdir("/data/tombstones", 0755);
            for (int i = 0; i < 10; i++) {
                snprintf(path, sizeof path, "/data/tombstones/tombstone_%02d", i);
                if (stat(path, &st)) { slot = i; break; }
                if (!oldest || st.st_mtime < oldest) { oldest = st.st_mtime; slot = i; }
            }
            snprintf(path, sizeof path, "/data/tombstones/tombstone_%02d", slot);
            if ((out = fopen(path, "w"))) {
                logfd = open("/dev/log/main", O_WRONLY);
                dump(cr.pid, tid, sig);
                fclose(out);
            }
            ptrace(PTRACE_DETACH, tid, 0, (void *)(long)sig);
            return;
        } else if (ptrace(PTRACE_CONT, tid, 0, (void *)(long)sig)) break;
    }
    ptrace(PTRACE_DETACH, tid, 0, 0);
}

static int listen_on(const char *name) {
    struct sockaddr_un a = {.sun_family = AF_UNIX};
    memcpy(a.sun_path + 1, name, strlen(name));
    int s = socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0);
    if (bind(s, (void *)&a, offsetof(struct sockaddr_un, sun_path) + 1 + strlen(name)) || listen(s, 4)) {
        perror(name);
        exit(1);
    }
    return s;
}

int main(void) {
    struct pollfd fds[2] = {{listen_on("android:debuggerd"), POLLIN, 0}, {listen_on("android:debuggerd64"), POLLIN, 0}};
    signal(SIGPIPE, SIG_IGN);
    for (;;) {
        if (poll(fds, 2, -1) <= 0) continue;
        for (int i = 0; i < 2; i++) {
            if (!(fds[i].revents & POLLIN)) continue;
            int c = accept(fds[i].fd, 0, 0);
            if (c < 0) continue;
            pid_t child = fork();
            if (!child) { alarm(20); handle(c); _exit(0); }   /* a stuck tracee must not stop the next report */
            close(c);
            if (child > 0) waitpid(child, 0, 0);
        }
    }
}
