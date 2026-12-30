/* Static helper of the device images (stage 1 and the system): the way back to TWRP, and the old-kernel framebuffer.
 *   jbrtool recovery                    reboot with the reason S-Boot knows (Samsung's sec_reboot: INFORM3 = recovery)
 *   jbrtool guard SECS KEEP ASK [LOG]   reboot to recovery after SECS unless file KEEP exists, or at once when file ASK
 *                                       exists ("-" = no such file); LOG: kernel log copied there every 5 s
 *   jbrtool dog SECS                    start and feed the hardware watchdog: a hang resets the board after SECS
 *   jbrtool fb DEV [on|order|read]      unblank, backlight, and colour bars read back; "on": no bars; "order": only the
 *                                       channel order below */
#include <fcntl.h>
#include <linux/fb.h>
#include <linux/i2c-dev.h>
#include <linux/i2c.h>
#include <linux/watchdog.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/klog.h>
#include <sys/mman.h>
#include <sys/syscall.h>
#include <unistd.h>

static void say(const char *s) {
    FILE *k = fopen("/dev/kmsg", "w");
    if (k) { fprintf(k, "UNIMALADE %s\n", s); fclose(k); }
    fprintf(stderr, "%s\n", s);
}

static void save_log(const char *path) {
    static char buf[1 << 21];
    int n = klogctl(3 /* read all */, buf, sizeof buf);
    int fd = n > 0 ? open(path, O_WRONLY | O_CREAT | O_TRUNC, 0644) : -1;
    if (fd < 0) return;
    if (write(fd, buf, n) == n) fsync(fd);
    close(fd);
}

static int recovery(const char *why, const char *log) {
    char m[128];
    snprintf(m, sizeof m, "reboot to recovery: %s", why);
    say(m);
    if (log) save_log(log);
    sync();
    sleep(1);
    syscall(SYS_reboot, 0xfee1dead, 672274793, 0xa1b2c3d4 /* RESTART2 */, "recovery");
    perror("reboot");
    return 1;
}

static int there(const char *f) { return strcmp(f, "-") && !access(f, F_OK); }

/* Samsung's s3c2410 watchdog: nothing in the J7's kernel starts or feeds it, so a hang would stay for ever. It is fed from
 * here; a kernel hang (or this process stopped) resets the SoC. SIGTERM is ignored: stage 1 and test.sh "killall jbrtool". */
static int dog(int secs) {
    struct watchdog_info i;
    int fd = -1, got = 0;
    signal(SIGTERM, SIG_IGN);
    signal(SIGHUP, SIG_IGN);
    FILE *o = fopen("/proc/self/oom_score_adj", "w");
    if (o) { fputs("-1000\n", o); fclose(o); }
    for (int n = 0; n < 10 && (fd = open("/dev/watchdog0", O_WRONLY)) < 0; n++) sleep(1);   /* probed at about 9 s */
    if (fd < 0) { say("watchdog: no /dev/watchdog0"); return 1; }
    if (ioctl(fd, WDIOC_GETSUPPORT, &i) || !strstr((char *)i.identity, "S3C2410")) {
        say("watchdog: not the hardware one, stopped again");
        if (write(fd, "V", 1) != 1) say("watchdog: cannot stop it");
        return 1;
    }
    ioctl(fd, WDIOC_SETTIMEOUT, &secs);
    ioctl(fd, WDIOC_GETTIMEOUT, &got);
    char m[64];
    snprintf(m, sizeof m, "watchdog: %s, %d s", i.identity, got);
    say(m);
    for (;;) {
        ioctl(fd, WDIOC_KEEPALIVE, 0);
        sleep(5);
    }
}

static void backlight(void) {
    FILE *f = fopen("/sys/class/backlight/panel/brightness", "w");
    if (f) { fputs("162\n", f); fclose(f); }
}

/* Samsung's DECON (3.18) reports red at bit 16, but after any mode set with 32 bpp it gives itself an alpha field and then
 * scans out red first: blue shows as yellow. Asking for 24 bpp gives the same 32 bit mode without alpha, XRGB8888, which is
 * what it reports. shortcut: gralloc sets 32 bpp at its start, so this runs after it (test.sh); a gralloc that leaves the
 * mode alone would make the call unnecessary. */
static void channel_order(int fd, struct fb_var_screeninfo *v) {
    ioctl(fd, FBIOGET_VSCREENINFO, v);
    if (v->bits_per_pixel != 32 || v->red.offset != 16 || !v->transp.length) return;
    v->bits_per_pixel = 24;
    v->activate = FB_ACTIVATE_NOW | FB_ACTIVATE_FORCE;
    int r = ioctl(fd, FBIOPUT_VSCREENINFO, v);
    ioctl(fd, FBIOGET_VSCREENINFO, v);
    char m[96];
    snprintf(m, sizeof m, "fb order: put %d, now %u bpp, red at %u, alpha bits %u", r, v->bits_per_pixel, v->red.offset,
             v->transp.length);
    say(m);
}

static int fb(const char *dev, const char *mode) {
    struct fb_var_screeninfo v;
    struct fb_fix_screeninfo x;
    char m[256];
    int fd = open(dev, O_RDWR);
    if (fd < 0 || ioctl(fd, FBIOGET_VSCREENINFO, &v) || ioctl(fd, FBIOGET_FSCREENINFO, &x)) { say("fb: cannot open"); return 1; }
    if (!strcmp(mode, "order")) { channel_order(fd, &v); return 0; }
    if (!strcmp(mode, "read")) {   /* the page on the screen to stdout: the driver has no read() */
        size_t page = (size_t)x.line_length * v.yres;
        unsigned char *p = mmap(0, (size_t)x.line_length * v.yres_virtual, PROT_READ, MAP_SHARED, fd, 0);
        if (p == MAP_FAILED) return 1;
        return fwrite(p + (size_t)v.yoffset * x.line_length, 1, page, stdout) != page;
    }
    /* Samsung's DECON starts in an "init" state that answers the first unblank with EBUSY and leaves the panel as the boot
     * loader left it: power down and up, as TWRP does */
    ioctl(fd, FBIOBLANK, FB_BLANK_UNBLANK);
    ioctl(fd, FBIOBLANK, FB_BLANK_POWERDOWN);
    int blank = ioctl(fd, FBIOBLANK, FB_BLANK_UNBLANK);
    backlight();
    snprintf(m, sizeof m, "fb %s: %ux%u virtual %ux%u %u bpp, line %u, memory %u, red at %u, unblank %d", x.id, v.xres,
             v.yres, v.xres_virtual, v.yres_virtual, v.bits_per_pixel, x.line_length, x.smem_len, v.red.offset, blank);
    say(m);
    channel_order(fd, &v);
    if (!strcmp(mode, "on")) return 0;
    if (v.bits_per_pixel != 32 || x.smem_len < x.line_length * v.yres) { say("fb: not 32 bpp, nothing drawn"); return 1; }
    unsigned char *p = mmap(0, x.smem_len, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
    if (p == MAP_FAILED) { say("fb: mmap failed"); return 1; }
    /* eight bars (white yellow cyan green magenta red blue black), white frame; in every page that fits */
    unsigned last = 0;
    for (unsigned y = 0; y < x.smem_len / x.line_length; y++) {
        unsigned *line = (unsigned *)(p + (size_t)y * x.line_length), sy = y % v.yres;
        for (unsigned i = 0; i < v.xres; i++) {
            unsigned c = 7 - i * 8 / v.xres;
            if (i < 8 || i >= v.xres - 8 || sy < 8 || sy >= v.yres - 8) c = 7;
            last = (c & 2 ? 0xffu << v.red.offset : 0) | (c & 4 ? 0xffu << v.green.offset : 0) |
                   (c & 1 ? 0xffu << v.blue.offset : 0) | 0xffu << (48 - v.red.offset - v.green.offset - v.blue.offset); /* alpha */
            line[i] = last;
        }
    }
    v.yoffset = 0;
    int pan = ioctl(fd, FBIOPAN_DISPLAY, &v);
    unsigned first = *(unsigned *)(p + (size_t)20 * x.line_length + 20 * 4);
    ioctl(fd, FBIOGET_VSCREENINFO, &v);
    snprintf(m, sizeof m, "fb drawn: pan %d, yoffset %u, pixel(20,20) reads %08x, last written %08x", pan,
             v.yoffset, first, last);
    say(m);
    return 0;
}

/* i2c DEV ADDR: the 256 byte registers of one chip to stdout, read only (to compare the J7's USB switch between kernels) */
static int i2c(const char *dev, int addr) {
    int fd = open(dev, O_RDWR), r;
    if (fd < 0 || ioctl(fd, I2C_SLAVE_FORCE, addr) < 0) return 1;
    for (r = 0; r < 256; r++) {
        union i2c_smbus_data d;
        struct i2c_smbus_ioctl_data a = { I2C_SMBUS_READ, r, I2C_SMBUS_BYTE_DATA, &d };
        if (r % 16 == 0) printf("%02x:", r);
        if (ioctl(fd, I2C_SMBUS, &a) < 0) printf(" --"); else printf(" %02x", d.byte);
        if (r % 16 == 15) printf("\n");
    }
    return 0;
}

static int smbus(int fd, int rw, int reg, int val) {
    union i2c_smbus_data d;
    struct i2c_smbus_ioctl_data a = { rw, reg, I2C_SMBUS_BYTE_DATA, &d };
    d.byte = val;
    return ioctl(fd, I2C_SMBUS, &a) < 0 ? -1 : rw == I2C_SMBUS_READ ? d.byte : 0;
}

/* The J7's micro-USB switch (S2MU005, 0x3d) on a kernel without its driver: D+/D- stay open and no host sees the gadget.
 * Does what 3.18's s2mu005_muic_reg_init does: DEVICE_TYPE1 (0x4a) says USB or CDP -> SW_CTRL (0xb5) = MANSW_USB,
 * keeping bits 1:0. Writes nothing else. I2C_SLAVE, not _FORCE: with a bound driver (3.18) it stays out. */
static int usbsw(const char *dev) {
    int fd = open(dev, O_RDWR), type, sw;
    if (fd < 0 || ioctl(fd, I2C_SLAVE, 0x3d) < 0) return 1;
    if ((type = smbus(fd, I2C_SMBUS_READ, 0x4a, 0)) < 0 || (sw = smbus(fd, I2C_SMBUS_READ, 0xb5, 0)) < 0) return 1;
    if (!(type & 0x24)) { printf("usbsw %s: type %02x is no USB host, switch %02x left\n", dev, type, sw); return 2; }
    if (smbus(fd, I2C_SMBUS_WRITE, 0xb5, (sw & 3) | 0x24) < 0) return 1;
    printf("usbsw %s: type %02x, switch %02x -> %02x\n", dev, type, sw, smbus(fd, I2C_SMBUS_READ, 0xb5, 0));
    return 0;
}

int main(int argc, char **argv) {
    if (argc == 3 && !strcmp(argv[1], "usbsw")) return usbsw(argv[2]);
    if (argc == 4 && !strcmp(argv[1], "i2c")) return i2c(argv[2], strtol(argv[3], 0, 0));
    if (argc == 2 && !strcmp(argv[1], "recovery")) return recovery("asked", 0);
    if (argc >= 5 && !strcmp(argv[1], "guard")) {
        int secs = atoi(argv[2]);
        const char *keep = argv[3], *ask = argv[4], *log = argc > 5 ? argv[5] : 0;
        for (int t = 0;; t++) {
            if (there(ask)) return recovery("asked", log);
            if (t >= secs && !there(keep)) return recovery("time limit", log);
            if (log && t % 5 == 4) save_log(log);
            sleep(1);
        }
    }
    if (argc == 3 && !strcmp(argv[1], "dog")) return dog(atoi(argv[2]));
    if (argc >= 3 && !strcmp(argv[1], "fb")) return fb(argv[2], argc > 3 ? argv[3] : "");
    fputs("usage: jbrtool recovery | guard SECS KEEP ASK [LOG] | dog SECS | fb DEV [on|order|read]\n", stderr);
    return 2;
}
