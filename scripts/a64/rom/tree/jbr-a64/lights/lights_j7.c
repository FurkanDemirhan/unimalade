// Galaxy J7 2016: the panel's backlight and the two touch keys. No other light is opened, so the framework leaves them alone.
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <hardware/lights.h>

static int put(const char *path, int value) {
    char s[12];
    int fd = open(path, O_WRONLY);
    if (fd < 0) return -errno;
    int n = snprintf(s, sizeof s, "%d", value);
    int err = write(fd, s, n) == n ? 0 : -errno;
    close(fd);
    return err;
}

static int set_buttons(struct light_device_t *dev, struct light_state_t const *state) {
    return put("/sys/class/sec/sec_touchkey/brightness", state->color & 0x00ffffff ? 1 : 0);
}

// Samsung's 3.18 and our 7.4 panel driver both call it "panel" and take 0..255 (the framework's grey)
static int set_backlight(struct light_device_t *dev, struct light_state_t const *state) {
    int c = state->color;
    return put("/sys/class/backlight/panel/brightness", (77 * (c >> 16 & 255) + 150 * (c >> 8 & 255) + 29 * (c & 255)) >> 8);
}

static int close_light(struct hw_device_t *dev) { free(dev); return 0; }

static int open_lights(const struct hw_module_t *module, char const *name, struct hw_device_t **device) {
    int backlight = !strcmp(name, LIGHT_ID_BACKLIGHT);
    if (!backlight && strcmp(name, LIGHT_ID_BUTTONS)) return -EINVAL;
    struct light_device_t *dev = calloc(1, sizeof(*dev));
    if (!dev) return -ENOMEM;
    dev->common.tag = HARDWARE_DEVICE_TAG;
    dev->common.module = (struct hw_module_t *)module;
    dev->common.close = close_light;
    dev->set_light = backlight ? set_backlight : set_buttons;
    *device = &dev->common;
    return 0;
}

static struct hw_module_methods_t methods = { .open = open_lights };

struct hw_module_t HAL_MODULE_INFO_SYM = {
    .tag = HARDWARE_MODULE_TAG,
    .version_major = 1,
    .id = LIGHTS_HARDWARE_MODULE_ID,
    .name = "J7 backlight and touch key lights",
    .methods = &methods,
};
