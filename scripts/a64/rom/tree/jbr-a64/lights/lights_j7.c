// Galaxy J7 2016: only the lights of the two touch keys. No other light is opened, so the framework leaves them alone.
#include <errno.h>
#include <fcntl.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <hardware/lights.h>

static int set_buttons(struct light_device_t *dev, struct light_state_t const *state) {
    int fd = open("/sys/class/sec/sec_touchkey/brightness", O_WRONLY);
    if (fd < 0) return -errno;
    int err = write(fd, state->color & 0x00ffffff ? "1" : "0", 1) == 1 ? 0 : -errno;
    close(fd);
    return err;
}

static int close_buttons(struct hw_device_t *dev) { free(dev); return 0; }

static int open_lights(const struct hw_module_t *module, char const *name, struct hw_device_t **device) {
    if (strcmp(name, LIGHT_ID_BUTTONS)) return -EINVAL;
    struct light_device_t *dev = calloc(1, sizeof(*dev));
    if (!dev) return -ENOMEM;
    dev->common.tag = HARDWARE_DEVICE_TAG;
    dev->common.module = (struct hw_module_t *)module;
    dev->common.close = close_buttons;
    dev->set_light = set_buttons;
    *device = &dev->common;
    return 0;
}

static struct hw_module_methods_t methods = { .open = open_lights };

struct hw_module_t HAL_MODULE_INFO_SYM = {
    .tag = HARDWARE_MODULE_TAG,
    .version_major = 1,
    .id = LIGHTS_HARDWARE_MODULE_ID,
    .name = "J7 touch key lights",
    .methods = &methods,
};
