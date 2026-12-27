/* clone() under a signal storm: the new thread must get its fn and arg (patches/bionic-clone.patch). Static, against the bionic
 * under test: tests/clonestorm.sh. Prints "OK n" or dies with SIGSEGV. usage: clonestorm [N] */
#include <sched.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

static void handler(int s) { (void)s; }
static int child(void* p) { *(volatile long*)p += 1; return 0; }
static char stack[65536] __attribute__((aligned(16)));

int main(int argc, char** argv) {
  long n = argc > 1 ? atol(argv[1]) : 200000, ran = 0, i;
  volatile int ptid, ctid;
  struct sigaction sa;
  memset(&sa, 0, sizeof(sa));
  sa.sa_handler = handler;
  sa.sa_flags = SA_RESTART;
  sigaction(SIGUSR1, &sa, NULL);
  pid_t me = getpid(), sender = fork();
  if (sender == 0) { while (kill(me, SIGUSR1) == 0) usleep(20); _exit(0); }   /* a tighter flood stops clone() from ever finishing */
  for (i = 0; i < n; i++) {
    ctid = 1;
    if (clone(child, stack + sizeof(stack), CLONE_VM | CLONE_FS | CLONE_FILES | CLONE_SIGHAND | CLONE_THREAD |
              CLONE_PARENT_SETTID | CLONE_CHILD_CLEARTID, &ran, &ptid, NULL, &ctid) < 0) { perror("clone"); break; }
    while (ctid != 0) sched_yield();
  }
  kill(sender, SIGKILL);
  waitpid(sender, NULL, 0);
  printf("%s %ld of %ld, fn ran %ld times\n", i == n && ran == n ? "OK" : "FAIL", i, n, ran);
  return i == n && ran == n ? 0 : 1;
}
