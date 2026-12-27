#!/usr/bin/env python3
"""What a Chromium of 2026 needs from the arm64 bionic 5.1 on top of patch-bionic-a64.py. usage: patch-bionic-wv.py BIONIC
Linker: DT_(ANDROID_)RELR, Android packed RELA ("APS2"), ELF TLS through TLS descriptors, hwcap for ifunc resolvers.
libc: thread_local destructors (__cxa_thread_atexit_impl), a thread's TLS blocks freed when it exits, a few __*_chk.
The 32-bit phone has the same in aosp-art/bionic (AC117); libc symbols beyond these come from external/jbr-dlext (preloaded)."""
import sys


def sub(path, old, new):
    p = sys.argv[1] + "/" + path
    s = open(p).read()
    assert s.count(old) == 1, (path, old, s.count(old))
    open(p, "w").write(s.replace(old, new))


# ---- shared layout -------------------------------------------------------------------------------------------------
sub("libc/bionic/pthread_internal.h", "struct pthread_internal_t {\n", """// wv: ELF TLS. A module id is (generation << 8) | slot, never 0; one entry per slot and thread.
#define JBR_TLS_SLOTS 256
struct jbr_dtv_t {
  struct { size_t id; char* block; } e[JBR_TLS_SLOTS];
  size_t map_len[JBR_TLS_SLOTS];   // of the mapping that starts at the page of e[].block
};
struct jbr_thread_dtor { struct jbr_thread_dtor* next; void (*func)(void*); void* arg; };

struct pthread_internal_t {
""")
sub("libc/bionic/pthread_internal.h", "  char dlerror_buffer[__BIONIC_DLERROR_BUFFER_SIZE];\n",
    "  char dlerror_buffer[__BIONIC_DLERROR_BUFFER_SIZE];\n\n  jbr_dtv_t* jbr_dtv;   // wv: the linker's TLS resolver reads it at a fixed offset\n  jbr_thread_dtor* jbr_dtors;\n")

# ---- libc ----------------------------------------------------------------------------------------------------------
sub("libc/bionic/pthread_exit.cpp", "  // Call the TLS destructors.",
    """  // wv: thread_local destructors, newest first (one may register another)
  while (thread->jbr_dtors != NULL) {
    jbr_thread_dtor* d = thread->jbr_dtors;
    thread->jbr_dtors = d->next;
    d->func(d->arg);
    free(d);
  }

  // Call the TLS destructors.""")
sub("libc/bionic/pthread_exit.cpp", "  // Keep track of what we need to know about the stack",
    """  if (thread->jbr_dtv != NULL) {   // wv: after the key destructors, which may still use thread_local data
    jbr_dtv_t* dtv = thread->jbr_dtv;
    thread->jbr_dtv = NULL;
    for (int i = 0; i < JBR_TLS_SLOTS; ++i) {
      if (dtv->e[i].block != NULL) {
        munmap(reinterpret_cast<void*>(reinterpret_cast<uintptr_t>(dtv->e[i].block) & ~(uintptr_t) (getpagesize() - 1)), dtv->map_len[i]);
      }
    }
    munmap(dtv, sizeof(*dtv));
  }

  // Keep track of what we need to know about the stack""")
sub("libc/bionic/pthread_exit.cpp", "#include <pthread.h>\n", "#include <pthread.h>\n#include <unistd.h>\n")

open(sys.argv[1] + "/libc/bionic/jbr_wv.cpp", "w").write("""// wv: see scripts/a64/webview/patch-bionic-wv.py
#include <stdlib.h>
#include <stdio.h>
#include <string.h>
#include <sys/socket.h>
#include <unistd.h>
#include "private/libc_logging.h"
#include "pthread_internal.h"

// shortcut: no reference on the library that owns the destructor (dlclose would crash at thread exit) and exit() does not
// run them; take both from aosp-art/bionic/libc/bionic/jbr_tls.c if a program needs them.
extern "C" int __cxa_thread_atexit_impl(void (*func)(void*), void* arg, void*) {
  jbr_thread_dtor* d = reinterpret_cast<jbr_thread_dtor*>(malloc(sizeof(*d)));
  if (d == NULL) return -1;
  pthread_internal_t* thread = __get_thread();
  d->func = func;
  d->arg = arg;
  d->next = thread->jbr_dtors;
  thread->jbr_dtors = d;
  return 0;
}

static void jbr_check(bool ok, const char* what) {
  if (!ok) __libc_fatal("FORTIFY_SOURCE: %s: prevented read past end of buffer", what);
}
extern "C" void* __memchr_chk(const void* s, int c, size_t n, size_t size) {
  jbr_check(n <= size, "memchr");
  return memchr(const_cast<void*>(s), c, n);
}
extern "C" ssize_t __write_chk(int fd, const void* buf, size_t n, size_t size) {
  jbr_check(n <= size, "write");
  return write(fd, buf, n);
}
extern "C" ssize_t __sendto_chk(int fd, const void* buf, size_t n, size_t size, int flags, const sockaddr* a, socklen_t len) {
  jbr_check(n <= size, "sendto");
  return sendto(fd, buf, n, flags, a, len);
}
extern "C" ssize_t __pread_chk(int fd, void* buf, size_t n, off_t offset, size_t size) {
  jbr_check(n <= size, "pread");
  return pread(fd, buf, n, offset);
}
extern "C" ssize_t __pread64_chk(int fd, void* buf, size_t n, off64_t offset, size_t size) {
  jbr_check(n <= size, "pread64");
  return pread64(fd, buf, n, offset);
}
extern "C" ssize_t __pwrite64_chk(int fd, const void* buf, size_t n, off64_t offset, size_t size) {
  jbr_check(n <= size, "pwrite64");
  return pwrite64(fd, buf, n, offset);
}
extern "C" ssize_t __readlink_chk(const char* path, char* buf, size_t n, size_t size) {
  jbr_check(n <= size, "readlink");
  return readlink(path, buf, n);
}
extern "C" size_t __fwrite_chk(const void* buf, size_t size, size_t count, FILE* stream, size_t buf_size) {
  size_t total;
  jbr_check(!__builtin_mul_overflow_p_jbr(size, count, &total) && total <= buf_size, "fwrite");
  return fwrite(buf, size, count, stream);
}
""".replace("!__builtin_mul_overflow_p_jbr(size, count, &total) && total <= buf_size",
             "(size == 0 || count <= buf_size / size)").replace("  size_t total;\n", ""))
sub("libc/Android.mk", "    bionic/__FD_chk.cpp \\\n", "    bionic/__FD_chk.cpp \\\n    bionic/jbr_wv.cpp \\\n")

# ---- linker --------------------------------------------------------------------------------------------------------
sub("linker/linker.h", "  bool has_DT_SYMBOLIC;\n",
    """  bool has_DT_SYMBOLIC;

  // wv: DT_RELR, Android packed relocations, ELF TLS (soinfo is zeroed at construction)
  ElfW(Addr)* relr;
  size_t relr_count;
  uint8_t* packed_rela;
  size_t packed_rela_size;
  const ElfW(Phdr)* tls_phdr;
  size_t tls_id;
  void* tls_args;          // struct jbr_tls_index[] that the descriptors point to
  size_t tls_args_size;
""")

sub("linker/linker.cpp", '#include "linker_allocator.h"\n', r'''#include "linker_allocator.h"
#include "bionic/pthread_internal.h"
#include <stddef.h>
#include <sys/auxv.h>

// ---- wv: ELF TLS through TLS descriptors (what NDK compilers emit for arm64) -------------------------------------
struct jbr_tls_index { size_t module; size_t offset; };
static soinfo* g_tls_modules[JBR_TLS_SLOTS];
static_assert(offsetof(pthread_internal_t, jbr_dtv) == 680, "update the offset in jbr_tlsdesc_dynamic");

extern "C" char* __attribute__((visibility("hidden"))) jbr_tls_desc_slow(size_t module, size_t offset) {
  pthread_internal_t* thread = __get_thread();
  int saved_errno = errno;
  sigset_t all, old;
  sigfillset(&all);
  sigprocmask(SIG_SETMASK, &all, &old);
  if (thread->jbr_dtv == nullptr) {
    void* p = mmap(nullptr, sizeof(jbr_dtv_t), PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    if (p == MAP_FAILED) __libc_fatal("cannot allocate the TLS table");
    thread->jbr_dtv = reinterpret_cast<jbr_dtv_t*>(p);
  }
  jbr_dtv_t* dtv = thread->jbr_dtv;
  size_t slot = module % JBR_TLS_SLOTS;
  if (dtv->e[slot].id != module) {   // a signal handler may have done it before the signals were blocked
    soinfo* si = g_tls_modules[slot];
    if (si == nullptr || si->tls_id != module) __libc_fatal("no TLS module %zx", module);
    if (dtv->e[slot].block != nullptr) {   // left over from an unloaded library
      munmap(reinterpret_cast<void*>(PAGE_START(reinterpret_cast<uintptr_t>(dtv->e[slot].block))), dtv->map_len[slot]);
    }
    const ElfW(Phdr)* ph = si->tls_phdr;
    const char* image = reinterpret_cast<const char*>(si->load_bias + ph->p_vaddr);
    size_t align = ph->p_align > 1 ? ph->p_align : 1;
    size_t skew = reinterpret_cast<uintptr_t>(image) & (align - 1);
    size_t len = PAGE_END(skew + ph->p_memsz);
    void* map = mmap(nullptr, len, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    if (map == MAP_FAILED) __libc_fatal("cannot allocate %zu bytes of TLS", len);
    memcpy(reinterpret_cast<char*>(map) + skew, image, ph->p_filesz);
    dtv->e[slot].block = reinterpret_cast<char*>(map) + skew;
    dtv->map_len[slot] = len;
    dtv->e[slot].id = module;
  }
  sigprocmask(SIG_SETMASK, &old, nullptr);
  errno = saved_errno;
  return dtv->e[slot].block + offset;
}

// A TLS descriptor resolver returns (address - TPIDR_EL0) in x0 and may change nothing else but x30 and the flags.
extern "C" void jbr_tlsdesc_dynamic();
extern "C" void jbr_tlsdesc_undefweak();
__asm__(
    "  .text\n"
    "  .hidden jbr_tlsdesc_undefweak\n"
    "  .global jbr_tlsdesc_undefweak\n"
    "  .type jbr_tlsdesc_undefweak, %function\n"
    "jbr_tlsdesc_undefweak:\n"           // address = addend (NULL for a missing weak variable)
    "  str x1, [sp, #-16]!\n"
    "  ldr x0, [x0, #8]\n"
    "  mrs x1, tpidr_el0\n"
    "  sub x0, x0, x1\n"
    "  ldr x1, [sp], #16\n"
    "  ret\n"
    "  .hidden jbr_tlsdesc_dynamic\n"
    "  .global jbr_tlsdesc_dynamic\n"
    "  .type jbr_tlsdesc_dynamic, %function\n"
    "jbr_tlsdesc_dynamic:\n"
    "  stp x1, x2, [sp, #-32]!\n"
    "  stp x3, x4, [sp, #16]\n"
    "  ldr x0, [x0, #8]\n"              // struct jbr_tls_index*
    "  mrs x4, tpidr_el0\n"
    "  ldr x1, [x4, #8]\n"              // TLS_SLOT_THREAD_ID: pthread_internal_t*
    "  ldr x1, [x1, #680]\n"            // ->jbr_dtv
    "  cbz x1, 1f\n"
    "  ldr x2, [x0]\n"                  // module
    "  and x3, x2, #255\n"
    "  add x1, x1, x3, lsl #4\n"
    "  ldr x3, [x1]\n"
    "  cmp x3, x2\n"
    "  b.ne 1f\n"
    "  ldr x1, [x1, #8]\n"              // block
    "  ldr x0, [x0, #8]\n"              // offset
    "  add x0, x1, x0\n"
    "  b 2f\n"
    "1:\n"                              // first use in this thread: C code, so save all it may change
    "  stp x29, x30, [sp, #-16]!\n"
    "  mov x29, sp\n"
    "  stp x5, x6, [sp, #-112]!\n"
    "  stp x7, x8, [sp, #16]\n"
    "  stp x9, x10, [sp, #32]\n"
    "  stp x11, x12, [sp, #48]\n"
    "  stp x13, x14, [sp, #64]\n"
    "  stp x15, x16, [sp, #80]\n"
    "  stp x17, x18, [sp, #96]\n"
    "  stp q0, q1, [sp, #-512]!\n"
    "  stp q2, q3, [sp, #32]\n"
    "  stp q4, q5, [sp, #64]\n"
    "  stp q6, q7, [sp, #96]\n"
    "  stp q8, q9, [sp, #128]\n"
    "  stp q10, q11, [sp, #160]\n"
    "  stp q12, q13, [sp, #192]\n"
    "  stp q14, q15, [sp, #224]\n"
    "  stp q16, q17, [sp, #256]\n"
    "  stp q18, q19, [sp, #288]\n"
    "  stp q20, q21, [sp, #320]\n"
    "  stp q22, q23, [sp, #352]\n"
    "  stp q24, q25, [sp, #384]\n"
    "  stp q26, q27, [sp, #416]\n"
    "  stp q28, q29, [sp, #448]\n"
    "  stp q30, q31, [sp, #480]\n"
    "  ldr x1, [x0, #8]\n"
    "  ldr x0, [x0]\n"
    "  bl jbr_tls_desc_slow\n"
    "  ldp q2, q3, [sp, #32]\n"
    "  ldp q4, q5, [sp, #64]\n"
    "  ldp q6, q7, [sp, #96]\n"
    "  ldp q8, q9, [sp, #128]\n"
    "  ldp q10, q11, [sp, #160]\n"
    "  ldp q12, q13, [sp, #192]\n"
    "  ldp q14, q15, [sp, #224]\n"
    "  ldp q16, q17, [sp, #256]\n"
    "  ldp q18, q19, [sp, #288]\n"
    "  ldp q20, q21, [sp, #320]\n"
    "  ldp q22, q23, [sp, #352]\n"
    "  ldp q24, q25, [sp, #384]\n"
    "  ldp q26, q27, [sp, #416]\n"
    "  ldp q28, q29, [sp, #448]\n"
    "  ldp q30, q31, [sp, #480]\n"
    "  ldp q0, q1, [sp], #512\n"
    "  ldp x7, x8, [sp, #16]\n"
    "  ldp x9, x10, [sp, #32]\n"
    "  ldp x11, x12, [sp, #48]\n"
    "  ldp x13, x14, [sp, #64]\n"
    "  ldp x15, x16, [sp, #80]\n"
    "  ldp x17, x18, [sp, #96]\n"
    "  ldp x5, x6, [sp], #112\n"
    "  ldp x29, x30, [sp], #16\n"
    "  mrs x4, tpidr_el0\n"
    "2:\n"
    "  sub x0, x0, x4\n"
    "  ldp x3, x4, [sp, #16]\n"
    "  ldp x1, x2, [sp], #32\n"
    "  ret\n");

// Gives a library with a PT_TLS its module id and room for its descriptors' arguments.
static bool jbr_register_tls(soinfo* si) {
  for (size_t i = 0; i < si->phnum; ++i) {
    const ElfW(Phdr)* ph = &si->phdr[i];
    if (ph->p_type != PT_TLS || ph->p_memsz == 0) continue;
    static size_t generation = 0;
    size_t slot = 0;
    while (slot < JBR_TLS_SLOTS && g_tls_modules[slot] != nullptr) ++slot;
    if (slot == JBR_TLS_SLOTS || ph->p_align > PAGE_SIZE || ph->p_filesz > ph->p_memsz) {
      DL_ERR("unsupported TLS segment in \"%s\"", si->name);
      return false;
    }
    si->tls_phdr = ph;
    si->tls_id = (++generation << 8) | slot;
    g_tls_modules[slot] = si;
  }
  return true;
}

// ---- wv: Android packed relocations ("APS2", SLEB128 groups) -----------------------------------------------------
static bool jbr_sleb(const uint8_t** p, const uint8_t* end, int64_t* out) {
  uint64_t v = 0;
  unsigned shift = 0;
  uint8_t b;
  do {
    if (*p >= end || shift >= 64) return false;
    b = *(*p)++;
    v |= static_cast<uint64_t>(b & 0x7f) << shift;
    shift += 7;
  } while (b & 0x80);
  if (shift < 64 && (b & 0x40)) v |= ~static_cast<uint64_t>(0) << shift;
  *out = static_cast<int64_t>(v);
  return true;
}

static int jbr_relocate_packed(soinfo* si) {
  const uint8_t* p = si->packed_rela;
  const uint8_t* end = p + si->packed_rela_size;
  int64_t count, offset, v;
  if (si->packed_rela_size < 4 || memcmp(p, "APS2", 4) != 0) {
    DL_ERR("bad packed relocations in \"%s\"", si->name);
    return -1;
  }
  p += 4;
  if (!jbr_sleb(&p, end, &count) || !jbr_sleb(&p, end, &offset) || count < 0 || count > (1 << 24)) goto bad;
  if (count == 0) return 0;
  {
    size_t len = PAGE_END(count * sizeof(ElfW(Rela)));
    ElfW(Rela)* out = reinterpret_cast<ElfW(Rela)*>(mmap(nullptr, len, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0));
    if (out == MAP_FAILED) goto bad;
    int64_t n = 0, addend = 0;
    bool ok = true;
    while (ok && n < count) {
      int64_t size, flags, delta = 0, info = 0;
      ok = jbr_sleb(&p, end, &size) && jbr_sleb(&p, end, &flags) && size > 0 && size <= count - n;
      if (ok && (flags & 2)) ok = jbr_sleb(&p, end, &delta);                       // grouped by offset delta
      if (ok && (flags & 1)) ok = jbr_sleb(&p, end, &info);                        // grouped by info
      if (ok && (flags & 4) && (flags & 8)) { ok = jbr_sleb(&p, end, &v); addend += v; }   // grouped by addend
      for (int64_t i = 0; ok && i < size; ++i, ++n) {
        if (flags & 2) offset += delta; else { ok = jbr_sleb(&p, end, &v); offset += v; }
        if (ok && !(flags & 1)) ok = jbr_sleb(&p, end, &info);
        if (ok && (flags & 8) && !(flags & 4)) { ok = jbr_sleb(&p, end, &v); addend += v; }
        out[n].r_offset = offset;
        out[n].r_info = info;
        out[n].r_addend = (flags & 8) ? addend : 0;
      }
      if (!(flags & 8)) addend = 0;
    }
    int rc = -1;
    if (ok) rc = si->Relocate(out, n); else DL_ERR("bad packed relocations in \"%s\"", si->name);
    munmap(out, len);
    return rc;
  }
bad:
  DL_ERR("bad packed relocations in \"%s\"", si->name);
  return -1;
}

// ---- wv: DT_RELR. Every target must be a word inside a writable PT_LOAD segment. ---------------------------------
static bool jbr_relr_apply(soinfo* si, ElfW(Addr) offset) {
  for (size_t i = 0; i < si->phnum; ++i) {
    const ElfW(Phdr)* ph = &si->phdr[i];
    if (ph->p_type == PT_LOAD && (ph->p_flags & PF_W) && offset >= ph->p_vaddr && ph->p_memsz >= sizeof(ElfW(Addr)) &&
        offset - ph->p_vaddr <= ph->p_memsz - sizeof(ElfW(Addr))) {
      *reinterpret_cast<ElfW(Addr)*>(si->load_bias + offset) += si->load_bias;
      return true;
    }
  }
  DL_ERR("RELR relocation at %p is outside the writable segments of \"%s\"", reinterpret_cast<void*>(offset), si->name);
  return false;
}

static bool jbr_relocate_relr(soinfo* si) {
  const unsigned bits = 8 * sizeof(ElfW(Addr)) - 1;
  ElfW(Addr) next = 0;
  for (size_t i = 0; i < si->relr_count; ++i) {
    ElfW(Addr) entry = si->relr[i];
    if ((entry & 1) == 0) {
      if (!jbr_relr_apply(si, entry)) return false;
      next = entry + sizeof(ElfW(Addr));
    } else {
      ElfW(Addr) offset = next;
      for (entry >>= 1; entry != 0; entry >>= 1, offset += sizeof(ElfW(Addr))) {
        if ((entry & 1) != 0 && !jbr_relr_apply(si, offset)) return false;
      }
      next += bits * sizeof(ElfW(Addr));
    }
  }
  return true;
}
''')

sub("linker/linker.h", "  void CallFunction(const char* function_name, linker_function_t function);\n",
    "  void CallFunction(const char* function_name, linker_function_t function);\n public:   // wv: the packed decoder calls Relocate\n")

# ifunc resolvers of today take the hwcaps (bionic since Android M passes them on arm64)
sub("linker/linker.cpp", """  typedef ElfW(Addr) (*ifunc_resolver_t)(void);
  ifunc_resolver_t ifunc_resolver = reinterpret_cast<ifunc_resolver_t>(resolver_addr);
  ElfW(Addr) ifunc_addr = ifunc_resolver();""", """  typedef ElfW(Addr) (*ifunc_resolver_t)(uint64_t);
  ifunc_resolver_t ifunc_resolver = reinterpret_cast<ifunc_resolver_t>(resolver_addr);
  ElfW(Addr) ifunc_addr = ifunc_resolver(getauxval(AT_HWCAP));""")

sub("linker/linker.cpp", """          case R_AARCH64_IRELATIVE:
            /*""", """          case R_AARCH64_IRELATIVE:
          case 1031 /* R_AARCH64_TLSDESC */:
            /*""")

# 5.1's elf.h gives TLS_TPREL64 and TLS_DTPREL32 numbers that are TLSDESC's (1031); neither case did anything
p = sys.argv[1] + "/linker/linker.cpp"
s = open(p).read()
i = s.index("      case R_AARCH64_TLS_TPREL64:")
j = s.index("#elif defined(__x86_64__)", i)
s = s[:i] + "      //@TLSDESC\n" + s[j:]
open(p, "w").write(s)
sub("linker/linker.cpp", """      //@TLSDESC\n""", """      case 1031: {   // wv: R_AARCH64_TLSDESC, two words: resolver and its argument
        MARK(rela->r_offset);
        ElfW(Addr)* desc = reinterpret_cast<ElfW(Addr)*>(reloc);
        soinfo* def = sym == 0 ? this : lsi;
        if (def == nullptr) {   // missing weak variable
          desc[1] = rela->r_addend;
          desc[0] = reinterpret_cast<ElfW(Addr)>(&jbr_tlsdesc_undefweak);
          break;
        }
        if (def->tls_id == 0 || (sym != 0 && ELF_ST_TYPE(s->st_info) != 6 /* STT_TLS */)) {
          DL_ERR("TLS relocation in \\"%s\\" against \\"%s\\", which is no TLS variable", name, def->name);
          return -1;
        }
        if (tls_args == nullptr || tls_args_size < sizeof(jbr_tls_index)) {
          void* p = mmap(nullptr, PAGE_SIZE * 4, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
          if (p == MAP_FAILED) { DL_ERR("no memory for TLS descriptors of \\"%s\\"", name); return -1; }
          tls_args = p;   // shortcut: earlier blocks and these are not unmapped at dlclose; Chromium is never closed
          tls_args_size = PAGE_SIZE * 4;
        }
        jbr_tls_index* ti = reinterpret_cast<jbr_tls_index*>(tls_args);
        tls_args = ti + 1;
        tls_args_size -= sizeof(*ti);
        ti->module = def->tls_id;
        ti->offset = (sym == 0 ? 0 : s->st_value) + rela->r_addend;
        desc[1] = reinterpret_cast<ElfW(Addr)>(ti);
        desc[0] = reinterpret_cast<ElfW(Addr)>(&jbr_tlsdesc_dynamic);
        break;
      }
""")

sub("linker/linker.cpp", "      case DT_HASH:\n", """      case 36:           // wv: DT_RELR
      case 0x6fffe000:   // DT_ANDROID_RELR
        relr = reinterpret_cast<ElfW(Addr)*>(load_bias + d->d_un.d_ptr);
        break;
      case 35:           // DT_RELRSZ
      case 0x6fffe001:   // DT_ANDROID_RELRSZ
        relr_count = d->d_un.d_val / sizeof(ElfW(Addr));
        break;
      case 37:           // DT_RELRENT
      case 0x6fffe003:   // DT_ANDROID_RELRENT
        break;
      case 0x60000011:   // DT_ANDROID_RELA
        packed_rela = reinterpret_cast<uint8_t*>(load_bias + d->d_un.d_ptr);
        break;
      case 0x60000012:   // DT_ANDROID_RELASZ
        packed_rela_size = d->d_un.d_val;
        break;

      case DT_HASH:
""")

sub("linker/linker.cpp", """#if defined(USE_RELA)
  if (rela != nullptr) {
    DEBUG("[ relocating %s ]", name);
    if (Relocate(rela, rela_count)) {""", """#if defined(USE_RELA)
  // wv: the module id must exist before the TLS relocations, the library's own included
  if ((flags & (FLAG_EXE | FLAG_LINKER)) == 0 && !jbr_register_tls(this)) return false;
  if (relr != nullptr && !jbr_relocate_relr(this)) return false;
  if (packed_rela != nullptr && jbr_relocate_packed(this)) return false;
  if (rela != nullptr) {
    DEBUG("[ relocating %s ]", name);
    if (Relocate(rela, rela_count)) {""")

sub("linker/linker.cpp", """  if (si->base != 0 && si->size != 0) {
    munmap""", """  if (si->tls_id != 0 && g_tls_modules[si->tls_id % JBR_TLS_SLOTS] == si) g_tls_modules[si->tls_id % JBR_TLS_SLOTS] = nullptr;

  if (si->base != 0 && si->size != 0) {
    munmap""")
