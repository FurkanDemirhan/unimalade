// M2 check: a coloured window through SurfaceFlinger, read back from the framebuffer (fbdev, or the DRM scanout where there is
// no fbdev). Run as root: a child draws as user graphics (SurfaceFlinger permission), the parent reads the screen.
#include <fcntl.h>
#include <linux/fb.h>
#define virtual virtual_   // a field name in the kernel header
#include <drm/drm.h>
#undef virtual
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <unistd.h>
#include <binder/ProcessState.h>
#include <gui/Surface.h>
#include <gui/SurfaceComposerClient.h>
#include <ui/PixelFormat.h>
using namespace android;

const int X = 50, Y = 60, W = 300, H = 200;
const uint8_t R = 0x20, G = 0xC0, B = 0x60;

// draws, tells the parent through fd, and keeps the window until it is killed
static int draw(int done) {
    ProcessState::self()->startThreadPool();
    sp<SurfaceComposerClient> client = new SurfaceComposerClient;
    if (client->initCheck() != NO_ERROR) { printf("WINTEST FAIL no composer\n"); return 1; }
    sp<SurfaceControl> control = client->createSurface(String8("wintest"), W, H, PIXEL_FORMAT_RGBA_8888, 0);
    if (control == NULL || !control->isValid()) { printf("WINTEST FAIL createSurface\n"); return 1; }
    SurfaceComposerClient::openGlobalTransaction();
    control->setLayer(0x40000000);
    control->setPosition(X, Y);
    control->show();
    SurfaceComposerClient::closeGlobalTransaction(true);
    sp<Surface> surface = control->getSurface();
    // twice, so that both buffers of the chain have the colour
    for (int pass = 0; pass < 2; pass++) {
        Surface::SurfaceInfo info;
        if (surface->lock(&info) != NO_ERROR) { printf("WINTEST FAIL lock\n"); return 1; }
        for (uint32_t y = 0; y < info.h; y++) {
            uint8_t* p = static_cast<uint8_t*>(info.bits) + y * info.s * 4;
            for (uint32_t x = 0; x < info.w; x++, p += 4) { p[0] = R; p[1] = G; p[2] = B; p[3] = 0xFF; }
        }
        surface->unlockAndPost();
        sleep(1);
    }
    sleep(1);
    write(done, "k", 1);
    pause();
    return 0;
}

static int report(uint32_t w, uint32_t h, uint32_t bits, int r, int g, int b, uint32_t in, uint32_t out) {
    bool ok = abs(r - R) <= 8 && abs(g - G) <= 8 && abs(b - B) <= 8 && in != out;
    printf("WINTEST %s fb %ux%u %u bpp: inside %d,%d,%d (drawn %d,%d,%d) outside raw 0x%x\n",
           ok ? "PASS" : "FAIL", w, h, bits, r, g, b, R, G, B, out);
    return !ok;
}

// what the first CRTC scans out (XRGB8888, gralloc's dumb buffer)
static int checkDrm() {
    uint32_t crtcs[8];
    drm_mode_card_res res; memset(&res, 0, sizeof(res));
    res.crtc_id_ptr = uintptr_t(crtcs); res.count_crtcs = 8;
    drm_mode_crtc c; memset(&c, 0, sizeof(c));
    drm_mode_fb_cmd f; memset(&f, 0, sizeof(f));
    drm_mode_map_dumb m; memset(&m, 0, sizeof(m));
    int fd = open("/dev/dri/card0", O_RDWR);
    if (fd < 0 || ioctl(fd, DRM_IOCTL_MODE_GETRESOURCES, &res) || (c.crtc_id = crtcs[0], ioctl(fd, DRM_IOCTL_MODE_GETCRTC, &c)) ||
        (f.fb_id = c.fb_id, ioctl(fd, DRM_IOCTL_MODE_GETFB, &f)) || (m.handle = f.handle, ioctl(fd, DRM_IOCTL_MODE_MAP_DUMB, &m))) {
        printf("WINTEST FAIL no fbdev, DRM: %s\n", strerror(errno)); return 1;
    }
    uint8_t* fb = static_cast<uint8_t*>(mmap(NULL, f.pitch * f.height, PROT_READ, MAP_SHARED, fd, m.offset));
    if (fb == MAP_FAILED) { printf("WINTEST FAIL mmap\n"); return 1; }
    const uint32_t* line = reinterpret_cast<const uint32_t*>(fb + (Y + H / 2) * f.pitch);
    uint32_t in = line[X + W / 2], out = line[X + W + 50];
    return report(f.width, f.height, f.bpp, (in >> 16) & 255, (in >> 8) & 255, in & 255, in, out);
}

static int check() {
    int fd = open("/dev/graphics/fb0", O_RDONLY);
    if (fd < 0) return checkDrm();
    fb_var_screeninfo v; fb_fix_screeninfo f;
    if (ioctl(fd, FBIOGET_VSCREENINFO, &v) || ioctl(fd, FBIOGET_FSCREENINFO, &f)) { printf("WINTEST FAIL fb0\n"); return 1; }
    size_t len = f.line_length * v.yres_virtual;
    uint8_t* fb = static_cast<uint8_t*>(mmap(NULL, len, PROT_READ, MAP_SHARED, fd, 0));
    if (fb == MAP_FAILED) { printf("WINTEST FAIL mmap\n"); return 1; }
    const uint8_t* line = fb + (v.yoffset + Y + H / 2) * f.line_length;
    int bpp = v.bits_per_pixel / 8;
    uint32_t in = 0, out = 0;
    memcpy(&in, line + (X + W / 2) * bpp, bpp);
    memcpy(&out, line + (X + W + 50) * bpp, bpp);
    int r, g, b;
    if (bpp == 2) { r = ((in >> 11) & 31) << 3; g = ((in >> 5) & 63) << 2; b = (in & 31) << 3; }
    else { r = (in >> v.red.offset) & 255; g = (in >> v.green.offset) & 255; b = (in >> v.blue.offset) & 255; }
    return report(v.xres, v.yres, v.bits_per_pixel, r, g, b, in, out);
}

int main() {
    int p[2];
    char k = 0;
    if (pipe(p)) return 1;
    pid_t child = fork();
    if (child == 0) {
        close(p[0]);
        setgid(1003);
        setuid(1003);
        _exit(draw(p[1]));
    }
    close(p[1]);
    int rc = read(p[0], &k, 1) == 1 ? check() : 1;   // end of file: the child failed and has said why
    kill(child, SIGKILL);
    return rc;
}
