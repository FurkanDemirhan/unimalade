/* What the Mali library asks of an Android window: a fake ANativeWindow that logs every call, buffers from our gralloc.
 * Device: /data/local/tmp/winprobe (system linker, egl.cfg pointing at mali). */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdarg.h>
#include <unistd.h>
#include <dlfcn.h>
#include <system/window.h>
#include <hardware/gralloc.h>
#include <EGL/egl.h>

typedef struct ANativeWindowBuffer ANativeWindowBuffer;
static alloc_device_t *alloc;
static struct { ANativeWindowBuffer b; } bufs[3];
static int next_buf, usage_set = 0x200 /* HW_RENDER */, fmt = 5, W = 720, H = 1280;

static void ref(struct android_native_base_t *b) {}
static int swap_iv(ANativeWindow *w, int i) { printf("setSwapInterval %d\n", i); return 0; }
static int dequeue(ANativeWindow *w, ANativeWindowBuffer **out, int *fence)
{
    ANativeWindowBuffer *b = &bufs[next_buf++ % 3].b;
    if (!b->handle) {
        b->common.magic = ANDROID_NATIVE_BUFFER_MAGIC;
        b->common.version = sizeof(ANativeWindowBuffer);
        b->common.incRef = b->common.decRef = ref;
        b->width = W; b->height = H; b->format = fmt; b->usage = usage_set;
        int err = alloc->alloc(alloc, W, H, fmt, usage_set, &b->handle, &b->stride);
        printf("alloc %dx%d format %d usage %#x: %d stride %d\n", W, H, fmt, usage_set, err, b->stride);
    }
    *out = b;
    if (fence) *fence = -1;
    printf("dequeueBuffer\n");
    return 0;
}
static int dequeue_old(ANativeWindow *w, ANativeWindowBuffer **out) { return dequeue(w, out, 0); }
static int lock_old(ANativeWindow *w, ANativeWindowBuffer *b) { return 0; }
static int queue_old(ANativeWindow *w, ANativeWindowBuffer *b) { printf("queueBuffer (old)\n"); return 0; }
static int queue(ANativeWindow *w, ANativeWindowBuffer *b, int fence) { printf("queueBuffer fence %d\n", fence); return 0; }
static int cancel(ANativeWindow *w, ANativeWindowBuffer *b, int fence) { printf("cancelBuffer\n"); return 0; }
static int query(const ANativeWindow *w, int what, int *v)
{
    int r = 0;
    switch (what) {
    case NATIVE_WINDOW_WIDTH: case NATIVE_WINDOW_DEFAULT_WIDTH: *v = W; break;
    case NATIVE_WINDOW_HEIGHT: case NATIVE_WINDOW_DEFAULT_HEIGHT: *v = H; break;
    case NATIVE_WINDOW_FORMAT: *v = fmt; break;
    case NATIVE_WINDOW_MIN_UNDEQUEUED_BUFFERS: *v = 1; break;
    case NATIVE_WINDOW_CONCRETE_TYPE: *v = NATIVE_WINDOW_SURFACE_TEXTURE_CLIENT; break;
    case 10: case 11: case 12: case 13: case NATIVE_WINDOW_TRANSFORM_HINT: case NATIVE_WINDOW_QUEUES_TO_WINDOW_COMPOSER: case NATIVE_WINDOW_CONSUMER_RUNNING_BEHIND: *v = 0; break;
    default: *v = 0; r = -22;
    }
    printf("query %d -> %d (%d)\n", what, *v, r);
    return r;
}
static int perform(ANativeWindow *w, int op, ...)
{
    va_list a;
    va_start(a, op);
    if (op == NATIVE_WINDOW_SET_USAGE) usage_set = va_arg(a, int);
    else if (op == 30) usage_set = va_arg(a, unsigned long long);   // Android 11: SET_USAGE64
    else if (op == NATIVE_WINDOW_SET_BUFFERS_FORMAT) { int f = va_arg(a, int); if (f) fmt = f; }
    va_end(a);
    int r = op == 30 || op <= NATIVE_WINDOW_UNLOCK_AND_POST || (op >= NATIVE_WINDOW_API_CONNECT && op <= NATIVE_WINDOW_SET_BUFFERS_USER_DIMENSIONS) ? 0 : -2;
    printf("perform %d (%d)\n", op, r);
    return r;
}

int main(int argc, char **argv)
{
    if (argc > 1) { int u = atoi(argv[1]); if (setgid(u) || setuid(u)) return 2; }   /* as an app */
    setvbuf(stdout, 0, _IONBF, 0);
    const hw_module_t *m;
    if (hw_get_module(GRALLOC_HARDWARE_MODULE_ID, &m) || gralloc_open(m, &alloc)) { puts("no gralloc"); return 1; }
    static ANativeWindow win;
    win.common.magic = ANDROID_NATIVE_WINDOW_MAGIC;
    win.common.version = sizeof(ANativeWindow);
    win.common.incRef = win.common.decRef = ref;
    *(int *)&win.minSwapInterval = 0; *(int *)&win.maxSwapInterval = 1;
    win.setSwapInterval = swap_iv;
    win.dequeueBuffer_DEPRECATED = dequeue_old; win.lockBuffer_DEPRECATED = lock_old; win.queueBuffer_DEPRECATED = queue_old;
    win.dequeueBuffer = dequeue; win.queueBuffer = queue; win.cancelBuffer = cancel;
    win.query = query; win.perform = perform;

    EGLDisplay d = eglGetDisplay(EGL_DEFAULT_DISPLAY);
    eglInitialize(d, 0, 0);
    EGLint want[] = { EGL_SURFACE_TYPE, EGL_WINDOW_BIT, EGL_RED_SIZE, 8, EGL_GREEN_SIZE, 8, EGL_BLUE_SIZE, 8, EGL_ALPHA_SIZE, 8, EGL_NONE };
    EGLConfig c[64];
    EGLint n = 0, id = 0, i;
    eglChooseConfig(d, want, c, 64, &n);
    for (i = 0; i < n; i++) { eglGetConfigAttrib(d, c[i], EGL_NATIVE_VISUAL_ID, &id); if (id == fmt) break; }
    printf("configs %d, one with visual %d: %s\n", n, fmt, i < n ? "yes" : "no");
    EGLSurface s = eglCreateWindowSurface(d, c[i < n ? i : 0], (EGLNativeWindowType)&win, 0);
    printf("surface %p error %#x\n", s, eglGetError());
    if (s == EGL_NO_SURFACE) return 1;
    EGLContext x = eglCreateContext(d, c[i < n ? i : 0], 0, 0);
    printf("current %d error %#x\n", eglMakeCurrent(d, s, s, x), eglGetError());
    printf("swap %d error %#x\n", eglSwapBuffers(d, s), eglGetError());
    /* what the framework's hardware renderer asks: ES 2, maybe preserved swaps */
    EGLint es2[] = { EGL_RENDERABLE_TYPE, 4, EGL_SURFACE_TYPE, EGL_WINDOW_BIT, EGL_RED_SIZE, 8, EGL_GREEN_SIZE, 8, EGL_BLUE_SIZE, 8, EGL_ALPHA_SIZE, 8, EGL_STENCIL_SIZE, 8, EGL_NONE };
    EGLint two[] = { EGL_CONTEXT_CLIENT_VERSION, 2, EGL_NONE };
    n = 0; eglChooseConfig(d, es2, c, 1, &n);
    EGLContext y = eglCreateContext(d, c[0], EGL_NO_CONTEXT, two);
    printf("es2 configs %d context %p error %#x\n", n, y, eglGetError());
    return 0;
}
