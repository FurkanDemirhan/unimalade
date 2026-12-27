/* The smallest adb host: over usbfs, inside a VM whose USB host and gadget are the same kernel (dummy_hcd). Proves the
 * configfs gadget + FunctionFS + adbd path without a cable. usage: usbadb 'shell:command' | usbadb push SRC DST */
#include <dirent.h>
#include <fcntl.h>
#include <linux/usb/ch9.h>
#include <linux/usbdevice_fs.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <unistd.h>
#include <stdint.h>

static int fd, ep_in, ep_out;
struct msg { unsigned cmd, arg0, arg1, len, check, magic; };
#define ID(a, b, c, d) ((unsigned)(a) | (b) << 8 | (c) << 16 | (unsigned)(d) << 24)

static void die(const char *s) { perror(s); exit(1); }

static int bulk(int ep, void *p, int len)
{
    struct usbdevfs_bulktransfer b = { .ep = ep, .len = len, .timeout = 10000, .data = p };
    int n = ioctl(fd, USBDEVFS_BULK, &b);
    if (n < 0) die("bulk transfer");
    return n;
}

static void send(const char *cmd, unsigned a0, unsigned a1, const char *data)
{
    struct msg m = { ID(cmd[0], cmd[1], cmd[2], cmd[3]), a0, a1, data ? strlen(data) + 1 : 0, 0, 0 };
    for (unsigned i = 0; i < m.len; i++) m.check += (unsigned char)data[i];
    m.magic = m.cmd ^ 0xffffffff;
    bulk(ep_out, &m, sizeof(m));
    if (m.len) bulk(ep_out, (void *)data, m.len);
}

static struct msg recv(char *data)
{
    struct msg m;
    if (bulk(ep_in, &m, sizeof(m)) != sizeof(m)) die("short header");
    if (m.len > 4096) die("long payload");
    if (m.len && bulk(ep_in, data, m.len) != (int)m.len) die("short payload");
    data[m.len] = 0;
    return m;
}

/* one adb stream write: WRTE, then the peer's OKAY */
static void put(unsigned remote, const void *p, unsigned len)
{
    char data[4097];
    struct msg m = { ID('W', 'R', 'T', 'E'), 1, remote, len, 0, 0 };
    for (unsigned i = 0; i < len; i++) m.check += ((const unsigned char *)p)[i];
    m.magic = m.cmd ^ 0xffffffff;
    bulk(ep_out, &m, sizeof(m));
    bulk(ep_out, (void *)p, len);
    if (recv(data).cmd != ID('O', 'K', 'A', 'Y')) die("no OKAY");
}

/* the "sync:" service: SEND path,mode / DATA ... / DONE */
static int push(const char *src, const char *dst)
{
    char data[4097], spec[300];
    struct { unsigned id, len; char b[4000]; } c;
    FILE *f = fopen(src, "r");
    if (!f) die(src);
    send("OPEN", 1, 0, "sync:");
    struct msg m = recv(data);
    if (m.cmd != ID('O', 'K', 'A', 'Y')) die("sync refused");
    unsigned remote = m.arg0;
    c.id = ID('S', 'E', 'N', 'D'); c.len = snprintf(spec, sizeof(spec), "%s,33188", dst);
    memcpy(c.b, spec, c.len);
    put(remote, &c, 8 + c.len);
    long total = 0;
    for (size_t n; (n = fread(c.b, 1, 4000, f)) > 0; total += n) {
        c.id = ID('D', 'A', 'T', 'A'); c.len = n;
        put(remote, &c, 8 + n);
    }
    c.id = ID('D', 'O', 'N', 'E'); c.len = 0;
    put(remote, &c, 8);
    m = recv(data);
    send("OKAY", 1, remote, 0);
    printf("pushed %ld bytes: %.4s\n", total, data);
    return memcmp(data, "OKAY", 4) != 0;
}

static int sysnum(const char *dev, const char *name, int base)
{
    char path[300], buf[16] = "";
    snprintf(path, sizeof(path), "/sys/bus/usb/devices/%s/%s", dev, name);
    FILE *f = fopen(path, "r");
    if (!f) return -1;
    if (!fgets(buf, sizeof(buf), f)) buf[0] = 0;
    fclose(f);
    return strtol(buf, 0, base);
}

int main(int argc, char **argv)
{
    DIR *d = opendir("/sys/bus/usb/devices");
    struct dirent *e;
    char node[64] = "";
    while (d && (e = readdir(d)))
        if (sysnum(e->d_name, "idVendor", 16) == 0x18d1)
            snprintf(node, sizeof(node), "/dev/bus/usb/%03d/%03d", sysnum(e->d_name, "busnum", 10), sysnum(e->d_name, "devnum", 10));
    if (!node[0] || argc < 2) { fprintf(stderr, "no 18d1 device on the bus (or no command)\n"); return 1; }
    if ((fd = open(node, O_RDWR)) < 0) die(node);
    unsigned char desc[512];
    int n = read(fd, desc, sizeof(desc));
    for (int i = 0; i + 2 <= n && desc[i]; i += desc[i])
        if (desc[i + 1] == USB_DT_ENDPOINT) {
            if (desc[i + 2] & USB_DIR_IN) ep_in = desc[i + 2]; else ep_out = desc[i + 2];
        }
    int iface = 0;
    if (ioctl(fd, USBDEVFS_CLAIMINTERFACE, &iface)) die("claim");
    char data[4097];
    send("CNXN", 0x01000000, 4096, "host::");
    struct msg m = recv(data);
    printf("usb %s ep_in %02x ep_out %02x: %.4s %s\n", node, ep_in, ep_out, (char *)&m.cmd, data);
    if (!strcmp(argv[1], "push") && argc == 4) return push(argv[2], argv[3]);
    send("OPEN", 1, 0, argv[1]);
    for (;;) {
        m = recv(data);
        if (m.cmd == ID('W', 'R', 'T', 'E')) { fputs(data, stdout); send("OKAY", 1, m.arg0, 0); }
        else if (m.cmd == ID('C', 'L', 'S', 'E')) break;
    }
    return 0;
}
