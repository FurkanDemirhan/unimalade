/* Forced into every Mesa compile: what Mesa uses and bionic 5.1 (API 22) lacks. open_memstream (API 23) over funopen;
 * Mesa only builds debug and disassembly strings with it (append, ftell, fflush, fclose). */
#pragma once
#ifndef __ASSEMBLER__
#ifndef _GNU_SOURCE
#define _GNU_SOURCE
#endif
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <linux/kcmp.h>   /* os_file.c uses SYS_kcmp without it on Android */
/* SysV shared memory (API 26, and no kernel support on Android): X11 only */
#undef HAVE_SYS_SHM_H
#if __ANDROID_API__ < 30   /* the system call without the libc wrapper (llvmpipe: shared buffers on demand) */
#include <linux/memfd.h>
#include <sys/syscall.h>
#include <unistd.h>
#define memfd_create(name, flags) ((int)syscall(__NR_memfd_create, name, flags))
#endif
#if __ANDROID_API__ < 23
#include <sys/stat.h>   /* mkfifoat (API 23): Intel's measure tool, never switched on */
#define mkfifoat(dir, path, mode) mknodat(dir, path, (mode) | S_IFIFO, 0)
struct jbr_memstream { char **buf; size_t *size, pos; };
static inline int jbr_ms_write(void *c, const char *data, int len) {
   struct jbr_memstream *m = (struct jbr_memstream *)c;
   size_t end = m->pos + (size_t)len, size = end > *m->size ? end : *m->size;
   char *b = (char *)realloc(*m->buf, size + 1);
   if (!b) return -1;
   memcpy(b + m->pos, data, (size_t)len);
   b[size] = 0;
   *m->buf = b; *m->size = size; m->pos = end;
   return len;
}
static inline fpos_t jbr_ms_seek(void *c, fpos_t off, int whence) {
   struct jbr_memstream *m = (struct jbr_memstream *)c;
   fpos_t p = off + (whence == SEEK_CUR ? (fpos_t)m->pos : whence == SEEK_END ? (fpos_t)*m->size : 0);
   if (p < 0 || (size_t)p > *m->size) return -1;
   m->pos = (size_t)p;
   return p;
}
static inline int jbr_ms_close(void *c) { free(c); return 0; }
#define open_memstream jbr_open_memstream
static inline FILE *jbr_open_memstream(char **buf, size_t *size) {
   struct jbr_memstream *m = (struct jbr_memstream *)calloc(1, sizeof(*m));
   if (!m) return NULL;
   m->buf = buf; m->size = size;
   *buf = (char *)calloc(1, 1); *size = 0;
   FILE *f = *buf ? funopen(m, NULL, jbr_ms_write, jbr_ms_seek, jbr_ms_close) : NULL;
   if (!f) { free(*buf); *buf = NULL; free(m); }
   return f;
}
#endif
#endif /* __ASSEMBLER__ */
