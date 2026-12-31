// Galaxy J7 2016 sensors on Samsung's 3.18 drivers (k2hh, stk3013): input events, controlled through files of the
// input device. A kernel without them (mainline) gives an empty list. K2HH applies the board's axis map itself.
#include <errno.h>
#include <fcntl.h>
#include <dirent.h>
#include <poll.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
#include <limits.h>
#include <sys/ioctl.h>
#include <linux/input.h>
#ifndef J7_HOST_TEST
#include <hardware/hardware.h>
#include <hardware/sensors.h>
#endif
#ifndef J7_INPUT_DIR
#define J7_INPUT_DIR "/dev/input"
#endif
#ifndef J7_SYS_INPUT_DIR
#define J7_SYS_INPUT_DIR "/sys/class/input"
#endif
#define ACCEL_LSB_PER_G 8192.0f   /* the driver sets +-4 g when it is enabled */
#define PROX_MAX_CM 1.0f       /* STK3013 ABS_DISTANCE is configured 0..1. */
enum { ID_ACCEL, ID_PROX, ID_COUNT };
struct context {
    struct sensors_poll_device_t dev;
    int fd[ID_COUNT];
    char sysfs[ID_COUNT][PATH_MAX];
    struct sensor_t list[ID_COUNT];
    int count;
    int wake[2];
    pthread_mutex_t lock;
    pthread_cond_t cond;
    int pollers;
    int closing;
    unsigned enabled;
    struct { int v[3]; } accel;
    int initial_prox;               /* report the present state once */
};
static const char *const input_name[ID_COUNT] =
        { "accelerometer_sensor", "proximity_sensor" };
static const struct sensor_t sensor_template[ID_COUNT] = {
    { "K2HH Accelerometer", "STM", 1, SENSORS_HANDLE_BASE + ID_ACCEL,
      SENSOR_TYPE_ACCELEROMETER, 4.0f * GRAVITY_EARTH,
      GRAVITY_EARTH / ACCEL_LSB_PER_G, 0.0f, 5000, {0} },
    { "STK3013 Proximity", "SENSORTEK", 1, SENSORS_HANDLE_BASE + ID_PROX,
      SENSOR_TYPE_PROXIMITY, PROX_MAX_CM, PROX_MAX_CM, 0.0f, 0, {0} },
};
static struct sensor_t sensor_list[ID_COUNT];
static int read_text(const char *path, char *buf, size_t size) {
    int fd = open(path, O_RDONLY);
    ssize_t n;
    if (fd < 0) return -1;
    n = read(fd, buf, size - 1);
    close(fd);
    if (n <= 0) return -1;
    buf[n] = '\0';
    while (n > 0 && (buf[n - 1] == '\n' || buf[n - 1] == '\r' ||
                     buf[n - 1] == ' ' || buf[n - 1] == '\t')) buf[--n] = '\0';
    return 0;
}
static void close_inputs(struct context *ctx) {
    int i;
    for (i = 0; i < ID_COUNT; i++)
        if (ctx->fd[i] >= 0) close(ctx->fd[i]);
}
static void assign_input(struct context *ctx, int id, int fd,
        const char *class_path) {
    char enable[PATH_MAX];
    if (ctx->fd[id] >= 0) return;
    snprintf(ctx->sysfs[id], sizeof(ctx->sysfs[id]), "%s", class_path);
    snprintf(enable, sizeof(enable), "%s/enable", ctx->sysfs[id]);
    if (access(enable, F_OK) < 0) { close(fd); return; }
    ctx->fd[id] = fd;
    ctx->list[id] = sensor_template[id];
    ctx->count++;
}
static int find_input(const char *wanted) {
    DIR *dir = opendir(J7_INPUT_DIR);
    struct dirent *de;
    if (!dir) return -1;
    while ((de = readdir(dir))) {
        char path[PATH_MAX], name[128] = {0};
        int fd;
        if (de->d_name[0] == '.') continue;
        snprintf(path, sizeof(path), "%s/%s", J7_INPUT_DIR, de->d_name);
        fd = open(path, O_RDONLY | O_NONBLOCK);
        if (fd < 0) continue;
        if (ioctl(fd, EVIOCGNAME(sizeof(name) - 1), name) >= 0 &&
                !strcmp(name, wanted)) {
            closedir(dir);
            return fd;
        }
        close(fd);
    }
    closedir(dir);
    return -1;
}
static void open_inputs(struct context *ctx) {
    DIR *dir;
    struct dirent *de;
    int i;
    ctx->count = 0;
    for (i = 0; i < ID_COUNT; i++) ctx->fd[i] = -1;
    dir = opendir(J7_SYS_INPUT_DIR);
    if (!dir) return;                 /* mainline 7.4: an empty sensor list */
    while ((de = readdir(dir))) {
        char class_path[PATH_MAX], path[PATH_MAX], name[128];
        if (de->d_name[0] == '.') continue;
        snprintf(class_path, sizeof(class_path), "%s/%s",
                J7_SYS_INPUT_DIR, de->d_name);
        snprintf(path, sizeof(path), "%s/name", class_path);
        if (read_text(path, name, sizeof(name))) continue;
        for (i = 0; i < ID_COUNT; i++) {
            int fd;
            if (strcmp(name, input_name[i]) || ctx->fd[i] >= 0) continue;
#ifdef J7_HOST_TEST
            snprintf(path, sizeof(path), "%s/%s", J7_INPUT_DIR, de->d_name);
            fd = open(path, O_RDONLY | O_NONBLOCK);
#else
            fd = find_input(name);
#endif
            if (fd >= 0) assign_input(ctx, i, fd, class_path);
            break;
        }
    }
    closedir(dir);
}
static int get_list(struct sensors_module_t *module, const struct sensor_t **list) {
    struct context *ctx = calloc(1, sizeof(*ctx));
    int i, n = 0;
    (void)module;
    memset(sensor_list, 0, sizeof(sensor_list));
    if (ctx) {
        open_inputs(ctx);
        for (i = 0; i < ID_COUNT; i++)
            if (ctx->fd[i] >= 0) sensor_list[n++] = ctx->list[i];
        close_inputs(ctx);
        free(ctx);
    }
    *list = sensor_list;
    return n;                         /* zero is a valid, non-failing result */
}
static int write_control(struct context *ctx, int id,
        const char *file, long long value) {
    char path[PATH_MAX], buf[32];
    int fd, n, saved;
    ssize_t written;
    if (ctx->fd[id] < 0) return -ENODEV;
    snprintf(path, sizeof(path), "%s/%s", ctx->sysfs[id], file);
    fd = open(path, O_WRONLY);
    if (fd < 0) return -errno;
    n = snprintf(buf, sizeof(buf), "%lld", value);
    written = write(fd, buf, n);
    saved = errno;
    close(fd);
    if (written == n) return 0;
    return written < 0 ? -saved : -EIO;
}
static void wake_poll(struct context *ctx) {
    char c = 'W';
    if (ctx->wake[1] >= 0) (void)write(ctx->wake[1], &c, 1);
}
static int activate(struct sensors_poll_device_t *dev, int handle, int enabled) {
    struct context *ctx = (struct context *)dev;
    int err = 0;
    if (handle < 0 || handle >= ID_COUNT || (enabled != 0 && enabled != 1))
        return -EINVAL;
    pthread_mutex_lock(&ctx->lock);
    if (ctx->closing) err = -EINTR;
    else if (ctx->fd[handle] < 0) err = -ENODEV;
    else {
        err = write_control(ctx, handle, "enable", enabled);
        if (!err) {
            if (enabled) ctx->enabled |= 1u << handle;
            else ctx->enabled &= ~(1u << handle);
            if (handle == ID_ACCEL) memset(&ctx->accel, 0, sizeof(ctx->accel));
            else ctx->initial_prox = enabled;
        }
    }
    pthread_mutex_unlock(&ctx->lock);
    if (!err) wake_poll(ctx);
    return err;
}
static int set_delay(struct sensors_poll_device_t *dev, int handle, int64_t ns) {
    struct context *ctx = (struct context *)dev;
    int err = 0;
    if (handle < 0 || handle >= ID_COUNT || ns < 0) return -EINVAL;
    pthread_mutex_lock(&ctx->lock);
    if (ctx->closing) err = -EINTR;
    else if (ctx->fd[handle] < 0) err = -ENODEV;
    else if (handle == ID_ACCEL)
        err = write_control(ctx, handle, "poll_delay", ns);
    /* STK3013 has no poll_delay attribute: proximity is event driven. */
    pthread_mutex_unlock(&ctx->lock);
    if (!err) wake_poll(ctx);
    return err;
}
/* the input events carry the wall clock; Android wants time since boot */
static int64_t boot_time(void) {
    struct timespec t = {0, 0};
    clock_gettime(7 /* CLOCK_BOOTTIME */, &t);
    return (int64_t)t.tv_sec * 1000000000LL + t.tv_nsec;
}
static void fill_event(sensors_event_t *e, int id, int64_t timestamp, const int v[3]) {
    int i;
    memset(e, 0, sizeof(*e));
    e->version = sizeof(*e);
    e->sensor = SENSORS_HANDLE_BASE + id;
    e->type = id == ID_ACCEL ? SENSOR_TYPE_ACCELEROMETER : SENSOR_TYPE_PROXIMITY;
    e->timestamp = timestamp;
    if (id == ID_ACCEL) {
        for (i = 0; i < 3; i++)
            e->data[i] = v[i] * GRAVITY_EARTH / ACCEL_LSB_PER_G;
        e->acceleration.status = SENSOR_STATUS_ACCURACY_HIGH;
    } else {
        e->data[0] = v[0] ? PROX_MAX_CM : 0.0f;
    }
}
static void process_event(struct context *ctx, int id,
        const struct input_event *ev, sensors_event_t *out, int *n) {
    int v[3] = {0, 0, 0};
    if (id == ID_ACCEL) {
        if (ev->type == EV_REL && ev->code >= REL_X && ev->code <= REL_Z) {
            if (ctx->enabled & (1u << id)) ctx->accel.v[ev->code] = ev->value;
            return;
        }
        if (ev->type != EV_SYN || ev->code != SYN_REPORT) return;
        if (ctx->enabled & (1u << id)) {
            v[0] = ctx->accel.v[0]; v[1] = ctx->accel.v[1]; v[2] = ctx->accel.v[2];
            fill_event(&out[*n], id, boot_time(), v);
            (*n)++;
        }
        memset(&ctx->accel, 0, sizeof(ctx->accel));
    } else if (ev->type == EV_ABS && ev->code == ABS_DISTANCE &&
            (ctx->enabled & (1u << id))) {
        v[0] = ev->value;
        fill_event(&out[*n], id, boot_time(), v);
        (*n)++;
    }
}
static int read_ready(struct context *ctx, int id,
        sensors_event_t *out, int *n) {
    struct input_event ev;
    ssize_t r = read(ctx->fd[id], &ev, sizeof(ev));
    if (r < 0) {
        if (errno == EINTR || errno == EAGAIN || errno == EWOULDBLOCK) return 0;
        return -errno;
    }
    if (r == 0) return -EIO;
    if (r != (ssize_t)sizeof(ev)) return -EIO;
    process_event(ctx, id, &ev, out, n);
    return 0;
}
static int poll_events(struct sensors_poll_device_t *dev,
        sensors_event_t *data, int count) {
    struct context *ctx = (struct context *)dev;
    struct pollfd fds[ID_COUNT + 1];
    char buf[16];
    int i, n = 0, result = 0, rc;
    if (count < 1) return -EINVAL;
    pthread_mutex_lock(&ctx->lock);
    if (ctx->closing) { pthread_mutex_unlock(&ctx->lock); return -EINTR; }
    if (!ctx->count) { pthread_mutex_unlock(&ctx->lock); return -ENODEV; }
    ctx->pollers++;
    pthread_mutex_unlock(&ctx->lock);
    for (i = 0; i < ID_COUNT; i++) {
        fds[i].fd = ctx->fd[i]; fds[i].events = POLLIN; fds[i].revents = 0;
    }
    fds[ID_COUNT].fd = ctx->wake[0];
    fds[ID_COUNT].events = POLLIN; fds[ID_COUNT].revents = 0;
    while (n < count) {
        /* the input core drops a value equal to the last one, so the state at enable may send no event */
        pthread_mutex_lock(&ctx->lock);
        if (ctx->initial_prox) {
            struct input_absinfo abs;
            ctx->initial_prox = 0;
            if (ioctl(ctx->fd[ID_PROX], EVIOCGABS(ABS_DISTANCE), &abs) == 0) {
                fill_event(&data[n], ID_PROX, boot_time(), &abs.value);
                pthread_mutex_unlock(&ctx->lock);
                result = 1; goto out;
            }
        }
        pthread_mutex_unlock(&ctx->lock);
        if (fds[ID_COUNT].revents & POLLIN)
            while (read(ctx->wake[0], buf, sizeof(buf)) > 0) {}
        rc = poll(fds, ID_COUNT + 1, -1);
        if (rc < 0) {
            if (errno == EINTR) continue;
            result = -errno; goto out;
        }
        if (fds[ID_COUNT].revents & POLLIN)
            while (read(ctx->wake[0], buf, sizeof(buf)) > 0) {}
        pthread_mutex_lock(&ctx->lock);
        if (ctx->closing) { pthread_mutex_unlock(&ctx->lock); result = -EINTR; goto out; }
        for (i = 0; i < ID_COUNT && n < count; i++) {
            if (ctx->fd[i] >= 0 && (fds[i].revents & POLLIN)) {
                rc = read_ready(ctx, i, data, &n);
                if (rc < 0) { pthread_mutex_unlock(&ctx->lock); result = rc; goto out; }
            }
        }
        pthread_mutex_unlock(&ctx->lock);
        if (n) { result = n; goto out; }
    }
out:
    pthread_mutex_lock(&ctx->lock);
    ctx->pollers--;
    if (ctx->closing) result = -EINTR;
    pthread_cond_broadcast(&ctx->cond);
    pthread_mutex_unlock(&ctx->lock);
    return result;
}
static int close_sensors(struct hw_device_t *dev) {
    struct context *ctx = (struct context *)dev;
    int i;
    pthread_mutex_lock(&ctx->lock);
    ctx->closing = 1;
    pthread_mutex_unlock(&ctx->lock);
    wake_poll(ctx);                 /* wake a thread blocked in poll(2) */
    pthread_mutex_lock(&ctx->lock);
    while (ctx->pollers) pthread_cond_wait(&ctx->cond, &ctx->lock);
    pthread_mutex_unlock(&ctx->lock);
    close_inputs(ctx);
    for (i = 0; i < 2; i++) if (ctx->wake[i] >= 0) close(ctx->wake[i]);
    pthread_cond_destroy(&ctx->cond);
    pthread_mutex_destroy(&ctx->lock);
    free(ctx);
    return 0;
}
static int open_sensors(const struct hw_module_t *module, const char *name, struct hw_device_t **device) {
    struct context *ctx;
    int err;
    if (strcmp(name, SENSORS_HARDWARE_POLL)) return -EINVAL;
    ctx = calloc(1, sizeof(*ctx));
    if (!ctx) return -ENOMEM;
    for (err = 0; err < ID_COUNT; err++) ctx->fd[err] = -1;
    ctx->wake[0] = ctx->wake[1] = -1;
    open_inputs(ctx);
    if (pipe(ctx->wake) < 0) {
        err = -errno; close_inputs(ctx); free(ctx); return err;
    }
    fcntl(ctx->wake[0], F_SETFL, O_NONBLOCK);
    fcntl(ctx->wake[1], F_SETFL, O_NONBLOCK);
    pthread_mutex_init(&ctx->lock, NULL);
    pthread_cond_init(&ctx->cond, NULL);
    ctx->dev.common.tag = HARDWARE_DEVICE_TAG;
    ctx->dev.common.version = 0;   // no batch(): 1_0 would promise it
    ctx->dev.common.module = (struct hw_module_t *)module;
    ctx->dev.common.close = close_sensors;
    ctx->dev.activate = activate;
    ctx->dev.setDelay = set_delay;
    ctx->dev.poll = poll_events;
    *device = &ctx->dev.common;
    return 0;
}
static struct hw_module_methods_t methods = { .open = open_sensors };
struct sensors_module_t HAL_MODULE_INFO_SYM = {
    .common = {
        .tag = HARDWARE_MODULE_TAG, .version_major = 1, .version_minor = 0,
        .id = SENSORS_HARDWARE_MODULE_ID, .name = "Samsung Galaxy J7 sensors",
        .author = "JB-Reborn", .methods = &methods,
    },
    .get_sensors_list = get_list,
};
