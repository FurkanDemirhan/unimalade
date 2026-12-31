# S2MU005 rear flash as a torch on kernel 3.18

Use the camera-class flash device, not the RGB notification-LED driver.
The driver creates a device named `flash` in `camera_class` and creates
`rear_flash` and `rear_torch_flash` attributes
(`s318/leds-s2mu005.c:1152-1177`, attributes at `:942-943`).  The live
snapshot also lists both files and reports `TORCH` (`live/sysfs.txt:164-172`).

```sh
# Off (also the command to use when cleaning up)
printf '0\n' > /sys/class/camera/flash/rear_flash

# On as a torch
printf '1\n' > /sys/class/camera/flash/rear_flash

# Off again
printf '0\n' > /sys/class/camera/flash/rear_flash
```

`/sys/class/camera/flash/rear_torch_flash` is an alias with the same store
function; use only one of the two names for a given operation.  The show
function returns `TORCH`, `FLASH`, or `NONE` (`leds-s2mu005.c:801-819`).
The system user needs write permission on the selected attribute; see
`NOTES.md` for the `devsetup.sh` changes.

## Values and limits taken from the driver

| Command/value | Meaning and evidence |
|---|---|
| `0` | Turn off the torch; sets `brightness = LED_TURN_OFF` and clears `assistive_light` (`leds-s2mu005.c:840-844`). |
| `1` | Turn on the torch using `led_data->torch_brightness` (`leds-s2mu005.c:852-855`).  That brightness is computed from the device-tree property `torch_current` (`:1091-1095`).  The J7 DT value is not included in the supplied files, so no numeric mA value is asserted here. |
| `100`, `200` | Factory modes, not normal torch commands (`leds-s2mu005.c:856-868`).  In particular, `200` writes `0xC0` to register `0x3B` to disable the safety timer; do not use it for a torch. |
| `2001` through `2016` | Current-check interface: `25 * (value - 2000)` mA, i.e. 25 through 400 mA (`leds-s2mu005.c:905-911`).  These are not a verified J7 torch-mode setting and should not be substituted for `1`. |

The driver’s hard torch-current ceiling is `S2MU005_TORCH_OUT_I_400MA`
(400 mA): it is the second entry of `leds_cur_max` (`:39-42`), is used to
clamp DT brightness (`:1132-1142`), and is the torch `max_brightness`
(`:1292-1293`).  When the optional MUIC notifier reports both TA attachment
and SDP charging, `led_set` additionally limits torch brightness to
`S2MU005_TORCH_OUT_I_300MA` (300 mA) (`:318-328`).  Thus 400 mA is the
driver maximum, not a claim that the J7 DT selects 400 mA; the actual selected
current and the SDP condition must be checked on the phone.

The torch timeout entry is `S2MU005_TORCH_TIMEOUT_15728MS`, or 15.728 seconds
(`leds-s2mu005.c:44-47`).  DT timeout values are clamped to that maximum
(`:1137-1142`) and written to `S2MU005_REG_FLED_CH1_CTRL2` with
`S2MU005_TIMEOUT_MAX` (`:457-463`).  The actual DT timeout may be shorter and
is not supplied.  Do not leave the LED on indefinitely: use the configured
timeout as an upper bound and explicitly write `0` when finished.  The
15.728-second value is the driver maximum, not a guarantee that every kernel
configuration automatically switches the LED off.

These instructions are derived from the driver; they have not been tested on
the phone.  Invalid writes can still return the input length from the sysfs
store function (`:912-939`), so a successful shell write alone is not proof
that the LED changed.
