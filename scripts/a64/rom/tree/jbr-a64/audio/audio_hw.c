/* audio.primary for a PC: AudioFlinger's output through tinyalsa to the first ALSA card that is not only HDMI. Playback only
 * (input returns silence). docs/spikes/X64-port.md.
 * shortcut: one fixed rate (44100 stereo), no routing between speaker, headphones and HDMI; a UCM-like table when a PC needs it. */
#define LOG_TAG "audio_jbrpc"
#include <errno.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <cutils/log.h>
#include <cutils/properties.h>
#include <hardware/hardware.h>
#include <system/audio.h>
#include <hardware/audio.h>
#include <tinyalsa/asoundlib.h>

static int RATE = 44100;   /* ro.jbr.audio.rate: a board whose codec wants another */
#define PERIOD 1024
#define PERIODS 4

struct out {
    struct audio_stream_out stream;
    pthread_mutex_t lock;
    struct pcm* pcm;
    int card, dev;
    uint32_t frames;
};

/* /proc/asound/cardN/pcmMp/info: "name: ..."; HDMI outputs of a graphics card are taken only when there is nothing else */
static int find_pcm(int* card, int* dev)
{
    char v[PROPERTY_VALUE_MAX], path[64], line[128];
    int c, d, found = 0;
    property_get("ro.jbr.audio.pcm", v, "");
    if (!strcmp(v, "none"))   /* a board whose card needs routing we do not have */
        return 0;
    if (sscanf(v, "%d,%d", card, dev) == 2)
        return 1;
    for (c = 0; c < 8; c++)
        for (d = 0; d < 16; d++) {
            FILE* f;
            int hdmi = 0;
            snprintf(path, sizeof(path), "/proc/asound/card%d/pcm%dp/info", c, d);
            if (!(f = fopen(path, "r")))
                continue;
            while (fgets(line, sizeof(line), f))
                if (!strncmp(line, "name:", 5) && strstr(line, "HDMI"))
                    hdmi = 1;
            fclose(f);
            if (!hdmi || !found) {
                *card = c;
                *dev = d;
                found = 1;
                if (!hdmi)
                    return 1;
            }
        }
    return found;
}

/* A board whose codec needs routing has /system/etc/jbr-audio.route ("control name|value" lines): that and nothing else is
 * set, also no volumes (a phone's amplifier at 80 % is far too loud). A third field, "control name|value|value", is set
 * when playback stops (stop != 0): the amplifier off. */
static int route(struct mixer* m, int stop)
{
    char line[128], *v, *off;
    unsigned int j;
    FILE* f = fopen("/system/etc/jbr-audio.route", "r");
    if (!f)
        return 0;
    while (fgets(line, sizeof(line), f)) {
        line[strcspn(line, "\n")] = 0;
        if (line[0] == '#' || !(v = strchr(line, '|')))
            continue;
        *v++ = 0;
        if ((off = strchr(v, '|')))
            *off++ = 0;
        if (stop && !(v = off))
            continue;
        struct mixer_ctl* c = mixer_get_ctl_by_name(m, line);
        if (!c) {
            ALOGE("route: no control \"%s\"", line);
            continue;
        }
        if (*v < '0' || *v > '9')
            mixer_ctl_set_enum_by_string(c, v);
        else
            for (j = 0; j < mixer_ctl_get_num_values(c); j++)
                mixer_ctl_set_value(c, j, atoi(v));
    }
    fclose(f);
    return 1;
}

/* codecs start muted: every playback switch on, every playback volume to 80 % (the volume keys act on the samples) */
static void unmute(int card)
{
    struct mixer* m = mixer_open(card);
    unsigned int i, j;
    if (!m)
        return;
    for (i = route(m, 0) ? mixer_get_num_ctls(m) : 0; i < mixer_get_num_ctls(m); i++) {
        struct mixer_ctl* c = mixer_get_ctl(m, i);
        const char* n = mixer_ctl_get_name(c);
        int on = strstr(n, "Playback Switch") != NULL, vol = strstr(n, "Playback Volume") != NULL;
        if (!on && !vol)
            continue;
        for (j = 0; j < mixer_ctl_get_num_values(c); j++) {
            if (on)
                mixer_ctl_set_value(c, j, 1);
            else
                mixer_ctl_set_percent(c, j, 80);
        }
    }
    mixer_close(m);
}

static uint32_t out_get_sample_rate(const struct audio_stream* s) { return RATE; }
static size_t out_get_buffer_size(const struct audio_stream* s) { return PERIOD * 4; }
static audio_channel_mask_t out_get_channels(const struct audio_stream* s) { return AUDIO_CHANNEL_OUT_STEREO; }
static audio_format_t out_get_format(const struct audio_stream* s) { return AUDIO_FORMAT_PCM_16_BIT; }
static uint32_t out_get_latency(const struct audio_stream_out* s) { return PERIOD * PERIODS * 1000 / RATE; }

/* playback ends (or failed): what the route file switches off, then the card */
static void close_pcm(struct out* o)
{
    struct mixer* m = mixer_open(o->card);
    if (m) {
        route(m, 1);
        mixer_close(m);
    }
    pcm_close(o->pcm);
    o->pcm = NULL;
}

static int out_standby(struct audio_stream* s)
{
    struct out* o = (struct out*) s;
    pthread_mutex_lock(&o->lock);
    if (o->pcm)
        close_pcm(o);
    pthread_mutex_unlock(&o->lock);
    return 0;
}

static ssize_t out_write(struct audio_stream_out* s, const void* buffer, size_t bytes)
{
    struct out* o = (struct out*) s;
    int err = -ENODEV;
    pthread_mutex_lock(&o->lock);
    if (!o->pcm && find_pcm(&o->card, &o->dev)) {
        struct pcm_config cfg;
        memset(&cfg, 0, sizeof(cfg));
        cfg.channels = 2;
        cfg.rate = RATE;
        cfg.period_size = PERIOD;
        cfg.period_count = PERIODS;
        cfg.format = PCM_FORMAT_S16_LE;
        o->pcm = pcm_open(o->card, o->dev, PCM_OUT, &cfg);
        if (!pcm_is_ready(o->pcm)) {
            ALOGE("card %d pcm %d: %s", o->card, o->dev, pcm_get_error(o->pcm));
            pcm_close(o->pcm);
            o->pcm = NULL;
        } else {
            ALOGI("playing on card %d pcm %d", o->card, o->dev);
            unmute(o->card);
        }
    }
    if (o->pcm)
        err = pcm_write(o->pcm, buffer, bytes);
    if (err && o->pcm)
        close_pcm(o);
    o->frames += bytes / 4;
    pthread_mutex_unlock(&o->lock);
    if (err)
        usleep(bytes / 4 * 1000000ULL / RATE);   /* no card (or it failed): keep the mixer's pace */
    return bytes;
}

static int out_get_render_position(const struct audio_stream_out* s, uint32_t* frames)
{
    *frames = ((const struct out*) s)->frames;
    return 0;
}

static int set_zero(struct audio_stream* s, uint32_t v) { return 0; }
static int set_format(struct audio_stream* s, audio_format_t f) { return 0; }
static int dump(const struct audio_stream* s, int fd) { return 0; }
static int set_params(struct audio_stream* s, const char* kv) { return 0; }
static char* get_params(const struct audio_stream* s, const char* keys) { return strdup(""); }
static int effect(const struct audio_stream* s, effect_handle_t e) { return 0; }
static int out_set_volume(struct audio_stream_out* s, float l, float r) { return -ENOSYS; }
static int next_ts(const struct audio_stream_out* s, int64_t* t) { return -EINVAL; }

static int adev_open_output_stream(struct audio_hw_device* dev, audio_io_handle_t handle, audio_devices_t devices,
        audio_output_flags_t flags, struct audio_config* config, struct audio_stream_out** stream_out)
{
    struct out* o = (struct out*) calloc(1, sizeof(*o));
    if (!o)
        return -ENOMEM;
    pthread_mutex_init(&o->lock, NULL);
    o->stream.common.get_sample_rate = out_get_sample_rate;
    o->stream.common.set_sample_rate = set_zero;
    o->stream.common.get_buffer_size = out_get_buffer_size;
    o->stream.common.get_channels = out_get_channels;
    o->stream.common.get_format = out_get_format;
    o->stream.common.set_format = set_format;
    o->stream.common.standby = out_standby;
    o->stream.common.dump = dump;
    o->stream.common.set_parameters = set_params;
    o->stream.common.get_parameters = get_params;
    o->stream.common.add_audio_effect = effect;
    o->stream.common.remove_audio_effect = effect;
    o->stream.get_latency = out_get_latency;
    o->stream.set_volume = out_set_volume;
    o->stream.write = out_write;
    o->stream.get_render_position = out_get_render_position;
    o->stream.get_next_write_timestamp = next_ts;
    config->sample_rate = RATE;
    config->channel_mask = AUDIO_CHANNEL_OUT_STEREO;
    config->format = AUDIO_FORMAT_PCM_16_BIT;
    *stream_out = &o->stream;
    return 0;
}

static void adev_close_output_stream(struct audio_hw_device* dev, struct audio_stream_out* s)
{
    out_standby(&s->common);
    free(s);
}

static uint32_t in_get_sample_rate(const struct audio_stream* s) { return 8000; }
static size_t in_get_buffer_size(const struct audio_stream* s) { return 320; }
static audio_channel_mask_t in_get_channels(const struct audio_stream* s) { return AUDIO_CHANNEL_IN_MONO; }
static int in_standby(struct audio_stream* s) { return 0; }
static int in_set_gain(struct audio_stream_in* s, float g) { return 0; }
static uint32_t in_frames_lost(struct audio_stream_in* s) { return 0; }
static ssize_t in_read(struct audio_stream_in* s, void* buffer, size_t bytes)
{
    usleep(bytes / 2 * 1000000ULL / 8000);
    memset(buffer, 0, bytes);
    return bytes;
}

static int adev_open_input_stream(struct audio_hw_device* dev, audio_io_handle_t handle, audio_devices_t devices,
        struct audio_config* config, struct audio_stream_in** stream_in)
{
    struct audio_stream_in* in = (struct audio_stream_in*) calloc(1, sizeof(*in));
    if (!in)
        return -ENOMEM;
    in->common.get_sample_rate = in_get_sample_rate;
    in->common.set_sample_rate = set_zero;
    in->common.get_buffer_size = in_get_buffer_size;
    in->common.get_channels = in_get_channels;
    in->common.get_format = out_get_format;
    in->common.set_format = set_format;
    in->common.standby = in_standby;
    in->common.dump = dump;
    in->common.set_parameters = set_params;
    in->common.get_parameters = get_params;
    in->common.add_audio_effect = effect;
    in->common.remove_audio_effect = effect;
    in->set_gain = in_set_gain;
    in->read = in_read;
    in->get_input_frames_lost = in_frames_lost;
    *stream_in = in;
    return 0;
}

static void adev_close_input_stream(struct audio_hw_device* dev, struct audio_stream_in* in) { free(in); }
static int adev_nosys_params(struct audio_hw_device* dev, const char* kv) { return -ENOSYS; }
static char* adev_get_parameters(const struct audio_hw_device* dev, const char* keys) { return strdup(""); }
static int adev_init_check(const struct audio_hw_device* dev) { return 0; }
static int adev_volume(struct audio_hw_device* dev, float v) { return -ENOSYS; }
static int adev_get_volume(struct audio_hw_device* dev, float* v) { return -ENOSYS; }
static int adev_mute(struct audio_hw_device* dev, bool m) { return -ENOSYS; }
static int adev_get_mute(struct audio_hw_device* dev, bool* m) { return -ENOSYS; }
static int adev_set_mode(struct audio_hw_device* dev, audio_mode_t mode) { return 0; }
static int adev_get_mic_mute(const struct audio_hw_device* dev, bool* m) { return -ENOSYS; }
static size_t adev_input_size(const struct audio_hw_device* dev, const struct audio_config* c) { return 320; }
static uint32_t adev_supported(const struct audio_hw_device* dev) { return AUDIO_DEVICE_OUT_SPEAKER | AUDIO_DEVICE_IN_BUILTIN_MIC; }
static int adev_dump(const audio_hw_device_t* dev, int fd) { return 0; }
static int adev_close(hw_device_t* dev) { free(dev); return 0; }

static int adev_open(const hw_module_t* module, const char* name, hw_device_t** device)
{
    char r[PROPERTY_VALUE_MAX];
    if (property_get("ro.jbr.audio.rate", r, "") > 0 && atoi(r) > 0)
        RATE = atoi(r);
    struct audio_hw_device* a;
    if (strcmp(name, AUDIO_HARDWARE_INTERFACE))
        return -EINVAL;
    if (!(a = (struct audio_hw_device*) calloc(1, sizeof(*a))))
        return -ENOMEM;
    a->common.tag = HARDWARE_DEVICE_TAG;
    a->common.version = AUDIO_DEVICE_API_VERSION_2_0;   /* AudioFlinger takes nothing else */
    a->common.module = (struct hw_module_t*) module;
    a->common.close = adev_close;
    a->get_supported_devices = adev_supported;
    a->init_check = adev_init_check;
    a->set_voice_volume = adev_volume;
    a->set_master_volume = adev_volume;
    a->get_master_volume = adev_get_volume;
    a->set_master_mute = adev_mute;
    a->get_master_mute = adev_get_mute;
    a->set_mode = adev_set_mode;
    a->set_mic_mute = adev_mute;
    a->get_mic_mute = adev_get_mic_mute;
    a->set_parameters = adev_nosys_params;
    a->get_parameters = adev_get_parameters;
    a->get_input_buffer_size = adev_input_size;
    a->open_output_stream = adev_open_output_stream;
    a->close_output_stream = adev_close_output_stream;
    a->open_input_stream = adev_open_input_stream;
    a->close_input_stream = adev_close_input_stream;
    a->dump = adev_dump;
    *device = &a->common;
    return 0;
}

static struct hw_module_methods_t methods = { .open = adev_open };

struct audio_module HAL_MODULE_INFO_SYM = {
    .common = {
        .tag = HARDWARE_MODULE_TAG,
        .module_api_version = AUDIO_MODULE_API_VERSION_0_1,
        .hal_api_version = HARDWARE_HAL_API_VERSION,
        .id = AUDIO_HARDWARE_MODULE_ID,
        .name = "jbr PC audio HAL (tinyalsa)",
        .author = "Unimalade",
        .methods = &methods,
    },
};
