#ifdef __x86_64__
#define ARCH_NAME "x86_64"
#else
#define ARCH_NAME "arm64"
#endif
#include <stdio.h>
#include <unistd.h>
#include <pthread.h>
#include <android/log.h>
static void* t(void* p) { *static_cast<int*>(p) = gettid(); return 0; }
int main() {
  int tid = 0; pthread_t th; pthread_create(&th, 0, t, &tid); pthread_join(th, 0);
#ifdef STATIC_HELLO
  printf("hello static " ARCH_NAME ": sizeof(void*)=%zu pid=%d thread=%d\n", sizeof(void*), getpid(), tid);
#else
  __android_log_print(ANDROID_LOG_INFO, "a64", "hello from liblog");
  printf("hello dynamic " ARCH_NAME ": sizeof(void*)=%zu pid=%d thread=%d\n", sizeof(void*), getpid(), tid);
#endif
  return 0;
}
