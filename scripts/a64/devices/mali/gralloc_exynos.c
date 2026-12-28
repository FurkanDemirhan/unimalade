/* gralloc HAL (4.2.2 API) for the Exynos Mali library: buffers from ION, handles laid out as Samsung's private_handle_t,
 * which the library checks. Layout after android_hardware_samsung_slsi-linaro_exynos include/gralloc_priv.h (Apache-2.0,
 * commit 1c210e8). Loaded as gralloc.exynos7870.so only when devsetup.sh turns the GPU on; else gralloc.default is used.
 * The screen: fb0 has no dma-buf export (Samsung's DECON), so post copies the finished buffer into the back page and pans.
 * shortcut: one CPU copy a frame (3.7 MB); DECON window config (zero copy) when frame times need it. */
#include <fcntl.h>
#include <string.h>
#include <stdlib.h>
#include <stdint.h>
#include <unistd.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <linux/fb.h>
#include <hardware/gralloc.h>
#include <hardware/fb.h>

int __android_log_print(int prio, const char *tag, const char *fmt, ...);
#define LOG(...) __android_log_print(4, "gralloc-mali", __VA_ARGS__)

/* the legacy ION of Samsung's 3.18 */
struct ion_alloc { size_t len, align; unsigned heap_mask, flags; int handle; };
struct ion_fd { int handle, fd; };
#define ION_IOC_ALLOC _IOWR('I', 0, struct ion_alloc)
#define ION_IOC_FREE  _IOWR('I', 1, int)
#define ION_IOC_SHARE _IOWR('I', 4, struct ion_fd)
#define ION_IOC_SYNC  _IOWR('I', 7, struct ion_fd)
#define ION_SYSTEM_HEAP 1u
#define ION_CACHED 3u   /* ION_FLAG_CACHED | ION_FLAG_CACHED_NEEDS_SYNC */

#define MAGIC 0x3141592

typedef struct {
    native_handle_t nh;
    int fd, fd1, fd2;
    int magic, flags, size, size1, size2, offset, format;
    uint64_t internal_format;
    int frameworkFormat, width, height, stride, vstride, is_compressible, compressed_out, prefer_compression;
    int lock_usage, lock_offset, lock_len, yuv_info, priv[4];
    int handle, handle1, handle2;
    uint64_t base __attribute__((aligned(8))), base1 __attribute__((aligned(8))), base2 __attribute__((aligned(8)));
} handle_t;
#define TOTAL_INTS ((int)((sizeof(handle_t) - sizeof(native_handle_t)) / sizeof(int)))

static int ion_fd_ = -1;
static int ion_dev(void) { if (ion_fd_ < 0) ion_fd_ = open("/dev/ion", O_RDONLY | O_CLOEXEC); return ion_fd_; }

static void sync_buf(const handle_t *h)
{
    struct ion_fd s = { 0, h->fd };
    if (h->priv[0]) ioctl(ion_dev(), ION_IOC_SYNC, &s);
}

static const handle_t *check(buffer_handle_t b)
{
    const handle_t *h = (const handle_t *)b;
    if (h && h->nh.version == sizeof(native_handle_t) && h->nh.numFds + h->nh.numInts == TOTAL_INTS && h->magic == MAGIC)
        return h;
    LOG("not our handle: %p", b);
    return 0;
}

static int map_buf(handle_t *h)
{
    void *p = mmap(0, h->size, PROT_READ | PROT_WRITE, MAP_SHARED, h->fd, 0);
    if (p == MAP_FAILED) { LOG("mmap of %d bytes failed", h->size); return -12; }
    h->base = (uintptr_t)p;
    return 0;
}

static int mod_register(gralloc_module_t const *m, buffer_handle_t b) { return check(b) ? map_buf((handle_t *)b) : -22; }

static int mod_unregister(gralloc_module_t const *m, buffer_handle_t b)
{
    handle_t *h = (handle_t *)b;
    if (!check(b)) return -22;
    if (h->base) { munmap((void *)(uintptr_t)h->base, h->size); h->base = 0; }
    return 0;
}

static int mod_lock(gralloc_module_t const *m, buffer_handle_t b, int usage, int l, int t, int w, int ht, void **vaddr)
{
    const handle_t *h = check(b);
    if (!h) return -22;
    sync_buf(h);
    ((handle_t *)b)->lock_usage = usage;
    if (vaddr) *vaddr = (void *)(uintptr_t)h->base;
    return 0;
}

static int mod_unlock(gralloc_module_t const *m, buffer_handle_t b)
{
    const handle_t *h = check(b);
    if (!h) return -22;
    if (h->lock_usage & GRALLOC_USAGE_SW_WRITE_MASK) sync_buf(h);
    return 0;
}

static int dev_alloc(alloc_device_t *dev, int w, int h, int format, int usage, buffer_handle_t *out, int *out_stride)
{
    if (!out || !out_stride || w <= 0 || h <= 0) return -22;
    int bpp, stride = (w + 15) & ~15;
    size_t size;
    switch (format) {
    case HAL_PIXEL_FORMAT_RGBA_8888: case HAL_PIXEL_FORMAT_RGBX_8888: case HAL_PIXEL_FORMAT_BGRA_8888: bpp = 4; break;
    case HAL_PIXEL_FORMAT_IMPLEMENTATION_DEFINED: format = HAL_PIXEL_FORMAT_RGBA_8888; bpp = 4; break;
    case HAL_PIXEL_FORMAT_RGB_888: bpp = 3; break;
    case HAL_PIXEL_FORMAT_RGB_565: case HAL_PIXEL_FORMAT_RGBA_5551: case HAL_PIXEL_FORMAT_RGBA_4444: bpp = 2; break;
    case HAL_PIXEL_FORMAT_YV12: bpp = 1; break;
    default: LOG("format %#x not supported", format); return -22;
    }
    size = (size_t)stride * h * bpp;
    if (format == HAL_PIXEL_FORMAT_YV12)
        size = (size_t)stride * h + (size_t)((stride / 2 + 15) & ~15) * ((h + 1) / 2) * 2;
    size = (size + 4095 + 256) & ~(size_t)4095;   /* the library may read past the last row (exynos gralloc adds 256) */

    int cached = (usage & GRALLOC_USAGE_HW_FB) || (usage & GRALLOC_USAGE_SW_READ_MASK) == GRALLOC_USAGE_SW_READ_OFTEN;
    struct ion_alloc a = { size, 4096, ION_SYSTEM_HEAP, cached ? ION_CACHED : 0, 0 };
    if (ioctl(ion_dev(), ION_IOC_ALLOC, &a)) { LOG("ION_IOC_ALLOC of %zu bytes failed", size); return -12; }
    struct ion_fd s = { a.handle, -1 };
    int err = ioctl(ion_dev(), ION_IOC_SHARE, &s);
    ioctl(ion_dev(), ION_IOC_FREE, &a.handle);   /* the dma-buf keeps the memory */
    if (err || s.fd < 0) return -12;

    handle_t *hnd = calloc(1, sizeof(*hnd));
    if (!hnd) { close(s.fd); return -12; }
    hnd->nh.version = sizeof(native_handle_t);
    hnd->nh.numFds = 1;
    hnd->nh.numInts = TOTAL_INTS - 1;
    hnd->fd = s.fd;
    hnd->fd1 = hnd->fd2 = -1;
    hnd->magic = MAGIC;
    hnd->flags = usage;      /* Samsung's keeps the usage bits here */
    hnd->priv[0] = cached;   /* ours: sync around CPU access */
    hnd->size = size;
    hnd->format = hnd->frameworkFormat = format;
    hnd->internal_format = format;
    hnd->width = w; hnd->height = h; hnd->stride = stride; hnd->vstride = h;
    if (map_buf(hnd)) { close(s.fd); free(hnd); return -12; }
    *out = &hnd->nh;
    *out_stride = stride;
    return 0;
}

static int dev_free(alloc_device_t *dev, buffer_handle_t b)
{
    handle_t *h = (handle_t *)b;
    if (mod_unregister(0, b)) return -22;
    close(h->fd);
    free(h);
    return 0;
}

/* ---- the screen ---- */
static struct { int fd, page; struct fb_var_screeninfo var; unsigned line; uint8_t *map; } fb = { -1 };

static int fb_post(struct framebuffer_device_t *dev, buffer_handle_t b)
{
    const handle_t *h = check(b);
    if (!h) return -22;
    sync_buf(h);
    fb.page ^= 1;
    uint8_t *dst = fb.map + (size_t)fb.page * fb.var.yres * fb.line;
    const uint8_t *src = (const uint8_t *)(uintptr_t)h->base;
    if (fb.line == (unsigned)h->stride * 4)
        memcpy(dst, src, (size_t)fb.line * fb.var.yres);
    else
        for (unsigned y = 0; y < fb.var.yres; y++) memcpy(dst + y * fb.line, src + (size_t)y * h->stride * 4, fb.var.xres * 4);
    fb.var.yoffset = fb.page * fb.var.yres;
    fb.var.activate = FB_ACTIVATE_VBL;
    ioctl(fb.fd, FBIOPAN_DISPLAY, &fb.var);
    return 0;
}

static int fb_swap_interval(struct framebuffer_device_t *dev, int interval) { return 0; }

static int fb_setup(void)
{
    struct fb_fix_screeninfo fix;
    if (fb.fd >= 0) return 0;
    int fd = open("/dev/graphics/fb0", O_RDWR | O_CLOEXEC);
    if (fd < 0 || ioctl(fd, FBIOGET_VSCREENINFO, &fb.var)) return -19;
    fb.var.yres_virtual = fb.var.yres * 2;
    fb.var.yoffset = 0;
    fb.var.activate = FB_ACTIVATE_NOW;
    /* DECON scans out red first after a 32 bpp mode set while it reports red at bit 16; asking for 24 bpp gives XRGB8888,
     * which is what it then really shows (jbrtool.c, channel_order) */
    fb.var.bits_per_pixel = 24;
    if (ioctl(fd, FBIOPUT_VSCREENINFO, &fb.var)) LOG("FBIOPUT_VSCREENINFO failed");
    if (ioctl(fd, FBIOGET_VSCREENINFO, &fb.var) || ioctl(fd, FBIOGET_FSCREENINFO, &fix)) return -19;
    fb.line = fix.line_length;
    if (fb.var.bits_per_pixel != 32 || fb.var.yres_virtual < fb.var.yres * 2) {
        LOG("fb0 is %u bpp, %u rows: not usable", fb.var.bits_per_pixel, fb.var.yres_virtual);
        return -22;
    }
    fb.map = mmap(0, (size_t)fb.line * fb.var.yres * 2, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
    if (fb.map == MAP_FAILED) return -12;
    fb.fd = fd;
    LOG("fb0 %ux%u, line %u, red at %u", fb.var.xres, fb.var.yres, fb.line, fb.var.red.offset);
    return 0;
}

static int close_dev(struct hw_device_t *d) { free(d); return 0; }

static int dev_open(const hw_module_t *module, const char *name, hw_device_t **device)
{
    if (!strcmp(name, GRALLOC_HARDWARE_GPU0)) {
        alloc_device_t *d = calloc(1, sizeof(*d));
        d->common.tag = HARDWARE_DEVICE_TAG;
        d->common.module = (hw_module_t *)module;
        d->common.close = close_dev;
        d->alloc = dev_alloc;
        d->free = dev_free;
        *device = &d->common;
        return 0;
    }
    if (strcmp(name, GRALLOC_HARDWARE_FB0)) return -22;
    int err = fb_setup();
    if (err) return err;
    framebuffer_device_t *d = calloc(1, sizeof(*d));
    d->common.tag = HARDWARE_DEVICE_TAG;
    d->common.module = (hw_module_t *)module;
    d->common.close = close_dev;
    d->post = fb_post;
    d->setSwapInterval = fb_swap_interval;
    *(uint32_t *)&d->width = fb.var.xres;
    *(uint32_t *)&d->height = fb.var.yres;
    *(int *)&d->stride = fb.line / 4;
    *(int *)&d->format = fb.var.red.offset == 16 ? HAL_PIXEL_FORMAT_BGRA_8888 : HAL_PIXEL_FORMAT_RGBA_8888;
    *(float *)&d->xdpi = *(float *)&d->ydpi = 320;
    *(float *)&d->fps = 60;
    *(int *)&d->minSwapInterval = *(int *)&d->maxSwapInterval = 1;
    *(int *)&d->numFramebuffers = 2;
    *device = &d->common;
    return 0;
}

static struct hw_module_methods_t methods = { .open = dev_open };

struct gralloc_module_t HAL_MODULE_INFO_SYM = {
    .common = { .tag = HARDWARE_MODULE_TAG, .version_major = 1, .id = GRALLOC_HARDWARE_MODULE_ID,
                .name = "Exynos Mali gralloc", .author = "Unimalade", .methods = &methods },
    .registerBuffer = mod_register,
    .unregisterBuffer = mod_unregister,
    .lock = mod_lock,
    .unlock = mod_unlock,
};
