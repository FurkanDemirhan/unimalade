/* SPDX-License-Identifier: GPL-2.0 */
/* Galaxy J7 (2016): as board-on7xelte.c, with the panel size of exynos7870-j7xelte.dts (framebuffer at 0x67000000). */

#include <board.h>
#include <util.h>
#include <drivers/framework.h>
#include <lib/simplefb.h>

static struct video_info j7xelte_fb = {
	.format = FB_FORMAT_ARGB8888,
	.width = 720,
	.height = 1280,
	.stride = 4,
	.address = (void *)0x67000000
};

static const struct device j7xelte_devices[] = {
	{ "simplefb", &j7xelte_fb, "fb" },
};

struct board_data board_ops = {
	.name = "samsung-j7xelte",
	.devices = j7xelte_devices,
	.num_devices = ARRAY_SIZE(j7xelte_devices),
	.quirks = 0
};
