#!/bin/sh
# Host script: the driver in j7-74-cpufreq.patch against fake registers, PMIC, fuses and sensor. At every register
# write and voltage change: no clock above what the voltage allows, voltage within boot..cap, SRAM margin high at
# 950 mV and above, the PLL only changed while the CPUs are on the bus clock. Order, failure paths, then random steps.
# Run after any change to the patch: sh scripts/a64/devices/test/cpufreq-test.sh
exec docker run --rm -i --name jbrdev-cpufreqtest --cpus 2 -v "$(cd "$(dirname "$0")/.." && pwd):/s:ro" debian:trixie-slim sh -es <<'IN'
apt-get update -qq >/dev/null; apt-get install -y -qq --no-install-recommends gcc libc6-dev >/dev/null 2>&1
W=$(mktemp -d); cd $W; mkdir -p linux asm
for h in arm-smccc bitfield clk clk-provider cpu cpufreq delay io iopoll mutex of of_platform platform_device thermal workqueue; do : >linux/$h.h; done
mkdir linux/regulator; : >linux/regulator/consumer.h; : >asm/cputype.h; : >asm/smp_plat.h
awk '/^\+\+\+ b\/drivers\/cpufreq\/exynos7870-cpufreq.c/{f=1;next} /^--- /{f=0} f && /^\+/{print substr($0,2)}' /s/j7-74-cpufreq.patch >drv.c
cat >t.c <<'C'
#include <assert.h>
#include <errno.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
typedef uint8_t u8; typedef uint16_t u16; typedef uint32_t u32; typedef uint64_t phys_addr_t;
#define __iomem
#define __init
#define BIT(n) (1u << (n))
#define GENMASK(h, l) (((~0u) << (l)) & (~0u >> (31 - (h))))
#define FIELD_GET(m, v) (((v) & (m)) >> __builtin_ctz(m))
#define FIELD_PREP(m, v) (((u32)(v) << __builtin_ctz(m)) & (m))
#define ARRAY_SIZE(a) (sizeof(a) / sizeof((a)[0]))
#define max_t(t, a, b) ((t)(a) > (t)(b) ? (t)(a) : (t)(b))
#define sign_extend32(v, b) ((int32_t)((u32)(v) << (31 - (b))) >> (31 - (b)))
static int warned;
#define WARN_ON(x) ((x) ? (warned++, 1) : 0)
static int verbose;
#define pr_info(...) do { if (verbose) printf(__VA_ARGS__); } while (0)
#define pr_err(...) pr_info(__VA_ARGS__)
#define dev_info(d, ...) pr_info(__VA_ARGS__)
#define IS_ERR(p) ((uintptr_t)(p) >= (uintptr_t)-4095)
#define PTR_ERR(p) ((long)(p))
#define ERR_PTR(e) ((void *)(long)(e))
#define PTR_ERR_OR_ZERO(p) (IS_ERR(p) ? PTR_ERR(p) : 0)
#define EPROBE_DEFER 517
#define HZ 100
struct mutex { int held; };
#define __MUTEX_INITIALIZER(n) { 0 }
static void mutex_lock(struct mutex *m) { assert(!m->held); m->held = 1; }
static void mutex_unlock(struct mutex *m) { assert(m->held); m->held = 0; }
struct work_struct { int unused; };
struct delayed_work { struct work_struct work; };
#define INIT_DELAYED_WORK(w, f) do { } while (0)
#define queue_delayed_work(q, w, d) do { } while (0)
struct device { int unused; };
struct platform_device { struct device dev; };
struct platform_driver { struct { const char *name; } driver; int (*probe)(struct platform_device *); };
#define platform_driver_register(d) 0
#define platform_device_register_simple(n, i, r, c) NULL
#define get_cpu_device(c) NULL
#define of_machine_is_compatible(s) 1
#define device_initcall(f) static void *unused_initcall = (void *)f
#define CPUFREQ_TABLE_END ~1u
#define CPUFREQ_IS_COOLING_DEV 1
struct cpufreq_frequency_table { unsigned int driver_data, frequency; };
struct cpufreq_policy { unsigned int cpu, max, transition_delay_us; int cpus[1]; void *driver_data; struct cpufreq_frequency_table *freq_table;
	struct { unsigned int transition_latency; } cpuinfo; };
struct cpufreq_driver { const char *name; int flags; void *init, *verify, *target_index, *get, *suspend, *resume, *offline, *online; };
#define cpufreq_generic_frequency_table_verify 0
#define cpufreq_register_driver(d) 0
#define cpu_logical_map(c) ((c) < 4 ? (c) : 0x100 + (c) - 4)
#define MPIDR_AFFINITY_LEVEL(m, l) (((m) >> 8) & 0xff)
#define for_each_possible_cpu(c) for ((c) = 0; (c) < 8; (c)++)
#define cpumask_set_cpu(c, m) ((m)[0] |= 1 << (c))

/* the fake chip */
enum { CMU0, CMU1, SYS0, SYS1, MIF, PAGES };
static u32 regs[PAGES][1024];
static void *fake_ioremap(phys_addr_t p)
{
	return regs[p == 0x10900000 ? CMU0 : p == 0x10800000 ? CMU1 : p == 0x10910000 ? SYS0 :
		    p == 0x10810000 ? SYS1 : (assert(p == 0x10460000), MIF)];
}
#define ioremap(p, l) fake_ioremap(p)
#define iounmap(p) do { } while (0)
/* faults to inject, per cluster where it matters */
static int no_lock[2], stuck_mux[2], stuck_busy[2], set_fails, set_ignored, smc_fails, no_sensor, temp_mc = 35000;
static int volt = 737500;
static u32 fuse[5] = { 0x00070007, 0x0005, 0, 0x85, 0x00000000 };
static char trace[4096]; static int trace_n;
static void note(char c) { if (trace_n < (int)sizeof(trace) - 1 && (!trace_n || trace[trace_n - 1] != c)) trace[trace_n++] = c; }
static unsigned long writes, violations;

static unsigned int pll_khz(u32 con) { return 26000ull * (con >> 16 & 0x3ff) / ((con >> 8 & 0x3f) << (con & 7)); }
static unsigned int cpu_khz(int cl)
{
	u32 *r = regs[cl];
	unsigned int src = (r[0x208 / 4] & BIT(12)) ? pll_khz(regs[MIF][0x140 / 4]) / 2 /
			   ((regs[MIF][(0x458 + 4 * cl) / 4] & 3) + 1) : pll_khz(r[0x100 / 4]);
	return src / ((r[0x400 / 4] & 7) + 1) / ((r[0x404 / 4] & 7) + 1);
}
/* Samsung's voltage for a clock in group 7 (the boot loader's level: what it set) */
static int need_uv(unsigned int khz)
{
	static const int t[][2] = { { 902200, 737500 }, { 1014000, 781250 }, { 1144000, 825000 }, { 1248000, 868750 },
		{ 1352000, 906250 }, { 1482000, 956250 }, { 1586000, 1006250 }, { 1690000, 1068750 } };
	for (unsigned int i = 0; i < ARRAY_SIZE(t); i++)
		if (khz <= (unsigned int)t[i][0])
			return t[i][1];
	return 9999999;
}
static int check_ema = 1, check = 1;
static void invariants(const char *at)
{
	if (!check)
		return;
	for (int cl = 0; cl < 2; cl++) {
		if (cpu_khz(cl) > 1690000 || volt < need_uv(cpu_khz(cl))) {
			printf("VIOLATION %s: cluster %d at %u kHz with %d uV\n", at, cl, cpu_khz(cl), volt); violations++;
		}
		if (check_ema && volt >= 950000 && regs[SYS0 + cl][0x330 / 4] != 0x1b6d2) {
			printf("VIOLATION %s: %d uV with EMA %x on cluster %d\n", at, volt, regs[SYS0 + cl][0x330 / 4], cl); violations++;
		}
	}
	if (volt < 737500 || volt > 1093750) { printf("VIOLATION %s: supply %d uV\n", at, volt); violations++; }
}
static u32 fake_readl(void *a)
{
	long o = (u32 *)a - &regs[0][0]; int page = o / 1024, off = (o % 1024) * 4;
	u32 v = *(u32 *)a;
	if (page <= CMU1) {
		if (off == 0x608) return stuck_mux[page] ? 0 : (regs[page][0x208 / 4] & BIT(12) ? 2 : 1) << 12;
		if (off == 0x100) return no_lock[page] ? v & ~BIT(29) : v | BIT(29);
		if (off >= 0x400 && off < 0x500 && stuck_busy[page]) return v | BIT(25);
	}
	return v;
}
static void fake_writel(u32 v, void *a)
{
	long o = (u32 *)a - &regs[0][0]; int page = o / 1024, off = (o % 1024) * 4;
	writes++;
	if (off >= 0x400)
		v &= ~BIT(25);	/* a divider's busy bit is read only */
	if (page <= CMU1 && off == 0x100) {
		/* only with the cluster on the bus clock, its divider and gate set */
		assert(regs[page][0x208 / 4] & BIT(12));
		assert(regs[page][0x204 / 4] & BIT(12));
		assert(regs[MIF][(0x858 + 4 * page) / 4] & 1);
		assert(!(regs[MIF][(0x458 + 4 * page) / 4] & 3));
		note('P');
	}
	if (page == SYS0 || page == SYS1) note('E');
	*(u32 *)a = v;
	/* a PLL that will not lock is only reached from the bus clock */
	invariants("write");
}
#define readl(a) fake_readl(a)
#define writel(v, a) fake_writel(v, a)
#define readl_poll_timeout(a, v, c, s, t) ({ (v) = fake_readl(a); (c) ? 0 : -ETIMEDOUT; })
struct regulator { int unused; };
static struct regulator fake_reg;
static struct regulator fake_buck2;
#define regulator_get_optional(d, n) (strcmp(n, "mali") ? &fake_reg : &fake_buck2)
static int regulator_set_voltage(struct regulator *r, int min, int max)
{
	assert(min >= 737500 && max == 1093750 && min <= max && !(min % 6250));
	note('V');
	if (set_fails) return -EIO;
	if (!set_ignored) volt = min;
	invariants("supply");
	return 0;
}
static int buck2 = 775000;
static int regulator_get_voltage(struct regulator *r) { return r == &fake_buck2 ? buck2 : volt; }
static void fsleep(unsigned long us) { assert(us >= 100 && us < 1000); note('w'); }
struct arm_smccc_res { unsigned long a0, a2; };
static void arm_smccc_smc(unsigned long f, unsigned long reg, int a, int b, int c, int d, int e, int g, struct arm_smccc_res *res)
{
	unsigned long addr = (reg & 0x3fffffff) << 2;
	assert((u32)f == 0xffffff9b && reg >> 30 == 3 && addr >= 0x100d9000 && addr <= 0x100d9010 && addr != 0x100d9008);
	res->a0 = smc_fails ? -1 : 0; res->a2 = fuse[(addr - 0x100d9000) / 4];
}
struct thermal_zone_device { int unused; };
static struct thermal_zone_device fake_tz;
#define thermal_zone_get_zone_by_name(n) (no_sensor ? ERR_PTR(-ENODEV) : &fake_tz)
static int thermal_zone_get_temp(struct thermal_zone_device *tz, int *t) { *t = temp_mc; return 0; }
static int gpu_stuck;
static struct clk { const char *name; unsigned long rate; struct clk *parent; } clks[] = {
	{ "mout_g3d" }, { "fout_g3d_pll", 343000000 }, { "gout_g3d_mux_pll_con" }, { "gout_g3d_mux_switch_user" },
	{ "mout_g3d_switch_user" }, { "gout_mif_cmu_g3d_switch" }, { "dout_mif_cmu_g3d_switch", 399750000 },
	{ "dout_g3d_apb", 85750000 } };
static struct clk *__clk_lookup(const char *n) { for (int i = 0; i < 8; i++) if (!strcmp(n, clks[i].name)) return &clks[i]; return NULL; }
static unsigned long clk_get_rate(struct clk *c) { return c->rate; }
static int clk_set_parent(struct clk *c, struct clk *p) { c->parent = p; return 0; }
static int clk_prepare_enable(struct clk *c) { return 0; }
static void clk_disable_unprepare(struct clk *c) { }
static int clk_set_rate(struct clk *c, unsigned long r)
{
	if (!strcmp(c->name, "fout_g3d_pll")) {
		assert(clks[0].parent == &clks[3]);	/* the GPU is on the bus clock */
		assert(r == 343000000 || r == 676000000);
		if (gpu_stuck) return -ETIMEDOUT;
		c->rate = r;
	}
	return 0;
}
struct device_node;
#define of_find_compatible_node(a, b, c) ((struct device_node *)1)
static struct platform_device gpu_pdev;
#define of_find_device_by_node(n) (&gpu_pdev)
#define regulator_put(r) do { } while (0)
struct thermal_cooling_device { int unused; };
struct thermal_cooling_device_ops { void *get_max_state, *get_cur_state, *set_cur_state; };
static int cooling_registered;
#define thermal_of_cooling_device_register(np, id, t, d, o) (cooling_registered++, (void *)(o))
#define late_initcall_sync(f) static void *unused_late = (void *)f
#include "drv.c"

static struct cpufreq_policy pol[2];
static struct platform_device pdev;
/* the boot loader's state: 902.2 MHz, dividers of that level, supply 737.5 mV */
static void boot(void)
{
	memset(regs, 0, sizeof(regs));
	memset(exynos7870_clusters, 0, sizeof(exynos7870_clusters));
	memset(&exynos7870, 0, sizeof(exynos7870));
	for (int cl = 0; cl < 2; cl++) {
		static const u8 d[] = { 1, 7, 7, 7, 3, 3, 3, 1 };
		regs[cl][0x100 / 4] = 0xa15b0501; regs[cl][0x200 / 4] = 0x00201000; regs[cl][0x204 / 4] = 0x08000000;
		regs[cl][0x208 / 4] = 0x00200000;
		for (int i = 0; i < 8; i++) regs[cl][0x408 / 4 + i] = d[i];
		regs[SYS0 + cl][0x330 / 4] = 0x12492;
	}
	regs[MIF][0x140 / 4] = 0x80000000u | 246 << 16 | 4 << 8; regs[MIF][0x208 / 4] = BIT(12);
	volt = 737500; no_lock[0] = no_lock[1] = stuck_mux[0] = stuck_mux[1] = stuck_busy[0] = stuck_busy[1] = 0;
	set_fails = set_ignored = smc_fails = no_sensor = 0; temp_mc = 35000; trace_n = 0; warned = 0;
}
static void start(void)
{
	exynos7870_cpufreq_probe(&pdev);
	for (int cl = 0; cl < 2; cl++) {
		memset(&pol[cl], 0, sizeof(pol[cl])); pol[cl].cpu = cl * 4 + 1;
		assert(!exynos7870_cpufreq_init(&pol[cl]) && pol[cl].cpus[0] == (cl ? 0xf0 : 0x0f));
		assert(!pol[cl].max && pol[cl].transition_delay_us == 10000);	/* the whole range */
	}
	exynos7870_temp_work(NULL);
}
static int set(int cl, unsigned int khz)
{
	for (int i = 0; pol[cl].freq_table[i].frequency != CPUFREQ_TABLE_END; i++)
		if (pol[cl].freq_table[i].frequency == khz)
			return exynos7870_cpufreq_target(&pol[cl], i);
	assert(!"no such frequency");
	return 0;
}
static const char *steps(void) { trace[trace_n] = 0; return trace; }
static const unsigned int all[] = { 1690000, 1586000, 1482000, 1352000, 1248000, 1144000, 1014000, 902200, 451100 };

static void expect_at(int line, int cl, unsigned int khz, int uv)
{
	if (cpu_khz(cl) != khz || exynos7870_cpufreq_get(cl * 4) != khz || volt != uv) {
		printf("line %d: cluster %d at %u (get %u) kHz, %d uV; expected %u, %d\n", line, cl, cpu_khz(cl),
		       exynos7870_cpufreq_get(cl * 4), volt, khz, uv);
		abort();
	}
}
#define expect(cl, khz, uv) expect_at(__LINE__, cl, khz, uv)

int main(void)
{
	unsigned int i, a, b;
	setvbuf(stdout, NULL, _IONBF, 0);

	/* the table, every level from every level, on the other cluster's every level */
	boot(); start();
	for (i = 0; pol[0].freq_table[i].frequency != CPUFREQ_TABLE_END; i++)
		assert(i < ARRAY_SIZE(all) && pol[0].freq_table[i].frequency == all[i]);
	assert(i == ARRAY_SIZE(all));
	for (b = 0; b < ARRAY_SIZE(all); b++) {
		assert(!set(1, all[b]));
		for (a = 0; a < ARRAY_SIZE(all) * ARRAY_SIZE(all); a++) {
			unsigned int f = all[a % 2 ? a / 18 : a % ARRAY_SIZE(all)];
			assert(!set(0, f));
			expect(0, f, max_t(int, need_uv(f), need_uv(all[b])));
			assert(cpu_khz(1) == all[b]);
		}
		assert(!set(0, 902200));
	}
	/* order: up = margin, voltage, wait, PLL; down = PLL, voltage, wait, margin */
	boot(); start(); trace_n = 0;
	assert(!set(0, 1586000) && !strcmp(steps(), "EVwP"));
	trace_n = 0; assert(!set(0, 1014000) && !strcmp(steps(), "PVwE"));
	trace_n = 0; assert(!set(0, 1248000) && !strcmp(steps(), "EVwP"));
	/* the level's dividers and Samsung's PLL bits */
	assert(!set(0, 1690000) && regs[CMU0][0x420 / 4] == 4 && regs[CMU0][0x408 / 4] == 1 && regs[CMU0][0x424 / 4] == 1);
	assert((regs[CMU0][0x100 / 4] & 0x03ff3f27) == (195 << 16 | 3 << 8 | 0x20) && regs[CMU0][0] == 450);
	assert(!(regs[MIF][0x858 / 4] & 1) && !(regs[CMU0][0x204 / 4] & BIT(12)) && (regs[CMU0][0x204 / 4] & BIT(27)));
	assert(regs[SYS0][0x330 / 4] == 0x1b6d2 && regs[SYS1][0x330 / 4] == 0x1b6d2);
	assert(!set(0, 902200) && regs[SYS0][0x330 / 4] == 0x12492 && regs[CMU0][0x420 / 4] == 3);

	/* cold: +25 mV above the boot clock, never at it; without a temperature nothing above it */
	boot(); start();
	assert(!set(0, 1690000)); temp_mc = 14000; exynos7870_temp_work(NULL); expect(0, 1690000, 1093750);
	temp_mc = 16000; exynos7870_temp_work(NULL); expect(0, 1690000, 1068750);
	temp_mc = 5000; exynos7870_temp_work(NULL); assert(!set(0, 902200)); expect(0, 902200, 737500);
	assert(!set(1, 1248000)); expect(1, 1248000, 893750);
	no_sensor = 1; exynos7870_temp_work(NULL); expect(1, 902200, 737500);
	assert(set(0, 1014000) == -EBUSY && !set(0, 451100));

	/* reboot and suspend: boot clock and boot voltage, held there until resume */
	boot(); start(); assert(!set(0, 1690000) && !set(1, 1586000));
	exynos7870_cpufreq_suspend(&pol[0]); exynos7870_cpufreq_suspend(&pol[1]);
	expect(0, 902200, 737500); expect(1, 902200, 737500); assert(set(0, 1014000) == -EBUSY);
	exynos7870_cpufreq_resume(&pol[0]); assert(!set(0, 1014000));
	assert(set(1, 1014000) == -EBUSY); exynos7870_cpufreq_resume(&pol[1]);
	/* a cluster going offline and back */
	exynos7870_cpufreq_offline(&pol[0]); expect(0, 902200, 737500);
	check_ema = 0; regs[SYS0][0x330 / 4] = 0; assert(!set(1, 1690000));
	assert(regs[SYS0][0x330 / 4] == 0);	/* a cluster that is off is not written */
	exynos7870_cpufreq_online(&pol[0]); check_ema = 1; invariants("online"); assert(regs[SYS0][0x330 / 4] == 0x1b6d2);

	/* failures, from the boot clock and from a high one, going up and down: at or back at 902, no more raising */
	for (int fault = 0; fault < 5; fault++)
		for (int from = 0; from < 3; from++) {
			static const unsigned int start_at[] = { 902200, 1248000, 1690000 };
			unsigned int to = from == 2 ? 1248000 : 1586000;
			boot(); start(); assert(!set(0, start_at[from]));
			if (fault == 0) set_fails = 1;
			if (fault == 1) set_ignored = 1;
			if (fault == 2) no_lock[0] = 1;
			if (fault == 3) stuck_mux[0] = 1;
			if (fault == 4) stuck_busy[0] = 1;
			int ret = set(0, to);
			/* a supply that stays high on the way down is not a risk */
			assert(ret || (fault == 1 && from == 2));
			assert(cpu_khz(0) <= 1690000 && volt >= need_uv(cpu_khz(0)));
			if (fault < 2) assert(cpu_khz(0) == (ret ? 902200 : to));
			if (fault >= 2) assert(cpu_khz(0) <= 902200 || cpu_khz(0) == start_at[from]);
			set_fails = set_ignored = no_lock[0] = stuck_mux[0] = stuck_busy[0] = 0;
			if (ret)
				assert(set(0, 1014000) == -EBUSY && set(1, 1014000) == -EBUSY);
			exynos7870_cpufreq_suspend(&pol[0]);
			expect(0, 902200, 737500);
		}

	/* a chip that is not the table's, or a boot loader at another level: divide only, nothing else written */
	for (int k = 0; k < 9; k++) {
		u32 f0 = fuse[0], f3 = fuse[3];
		boot();
		if (k == 0) fuse[0] = 0x00070006;		/* cluster 0 group 6 */
		if (k == 1) fuse[0] = 0x00080007;		/* cluster 1 group 8 */
		if (k == 2) fuse[0] = 0x00170007;		/* modified group */
		if (k == 3) fuse[0] = 0x01070007;		/* SSA on cluster 1 */
		if (k == 4) fuse[3] = 0x84;			/* table 4 */
		if (k == 5) fuse[3] = 0x05;			/* not fused */
		if (k == 6) smc_fails = 1;
		if (k == 7) regs[MIF][0x208 / 4] = 0;		/* bus PLL not selected */
		check = k != 8;	/* the voltage rule knows nothing about a foreign boot clock */
		if (k == 8) regs[CMU0][0x100 / 4] = regs[CMU1][0x100 / 4] = 0x80000000u | 200 << 16 | 4 << 8;
		exynos7870_cpufreq_probe(&pdev);
		for (int cl = 0; cl < 2; cl++) {
			memset(&pol[cl], 0, sizeof(pol[cl])); pol[cl].cpu = cl * 4;
			writes = 0; trace_n = 0;
			assert(!exynos7870_cpufreq_init(&pol[cl]) && writes == 1);
			for (i = 0; pol[cl].freq_table[i].frequency != CPUFREQ_TABLE_END; i++) {
				assert(pol[cl].freq_table[i].frequency <= exynos7870_clusters[cl].parent_khz);
				assert(!exynos7870_cpufreq_target(&pol[cl], i));
			}
			assert(i >= 2 && writes == 1 + i && !trace_n);
		}
		fuse[0] = f0; fuse[3] = f3;
	}

	check = 1;
	/* GPU: raised with group 5 and enough on BUCK2, parked while the PLL changes; refused otherwise */
	for (int k = 0; k < 5; k++) {
		boot(); clks[1].rate = 343000000; clks[0].parent = &clks[2]; exynos7870_gpu.state = 1;
		cooling_registered = 0; buck2 = 775000; gpu_stuck = 0; fuse[1] = 5;
		if (k == 1) buck2 = 762500;
		if (k == 2) fuse[1] = 4;
		if (k == 3) fuse[0] = 0x00070006;	/* a CPU group that is not the table's */
		if (k == 4) gpu_stuck = 1;
		writes = 0; start();
		unsigned long w = writes;
		exynos7870_gpu_init();
		assert(writes == w);	/* no register of its own */
		if (k == 0) {
			assert(clks[1].rate == 676000000 && cooling_registered == 1 && clks[0].parent == &clks[2]);
			assert(!exynos7870_gpu_set(NULL, 1) && clks[1].rate == 343000000 && clks[0].parent == &clks[2]);
			assert(!exynos7870_gpu_set(NULL, 0) && clks[1].rate == 676000000);
		} else {
			assert(clks[1].rate == 343000000 && !cooling_registered);
			assert(clks[0].parent == &clks[k == 4 ? 3 : 2]);	/* a stuck PLL: stays on the bus clock */
		}
		fuse[0] = 0x00070007; fuse[1] = 5;
	}
	/* random: levels, temperatures, suspends and now and then a fault; the invariants hold at every write */
	srand(1); boot(); start();
	for (long n = 0; n < 300000; n++) {
		int cl = rand() & 1, r = rand() % 1000;
		if (r < 800) set(cl, all[rand() % ARRAY_SIZE(all)]);
		else if (r < 880) { temp_mc = 5000 + rand() % 40000; exynos7870_temp_work(NULL); }
		else if (r < 920) exynos7870_cpufreq_suspend(&pol[cl]);
		else if (r < 960) exynos7870_cpufreq_resume(&pol[cl]);
		else if (r < 970) set_fails = 1;
		else if (r < 972) set_ignored = 1;
		else if (r < 974) no_lock[cl] = 1;
		else if (r < 976) stuck_mux[cl] = 1;
		else if (r < 978) stuck_busy[cl] = 1;
		else { boot(); start(); }
	}
	assert(!warned && !violations);
	printf("OK: orders, cold, suspend, 15 failure cases, 9 foreign setups, random steps; no rule broken\n");
	return 0;
}
C
gcc -O1 -Wall -Wno-unused -I. -o t t.c && ./t | tail -15
IN
