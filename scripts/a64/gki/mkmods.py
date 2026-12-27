#!/usr/bin/env python3
"""The virtio modules of one GKI build as a cpio to append to the initramfs: gki/<build>/<kernel target>/modules.cpio.gz with
/lib/modules/<name>.ko (init.rc loads them by name). Sources, both unmodified and from the same build: system_dlkm (GKI
modules, signed) first, else the virtual device's initramfs.img. usage: mkmods.py BUILD kernel_aarch64[_16k]"""
import glob, gzip, os, shutil, subprocess, sys, tempfile

GKI = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))) + "/artifacts/scratch/a64/gki"
WANT = ["virtio_mmio", "virtio_blk", "virtio_net", "virtio-gpu"]    # what our QEMU machine has; serial console and RTC are built in
bid, target = sys.argv[1], sys.argv[2]
virt = "%s/%s/%s/initramfs.img" % (GKI, bid, target.replace("kernel_", "kernel_virt_"))
out = "%s/%s/%s/modules.cpio.gz" % (GKI, bid, target)

with tempfile.TemporaryDirectory() as t:
    os.mkdir(t + "/virt"), os.mkdir(t + "/sys"), os.makedirs(t + "/root/lib/modules")
    cpio = subprocess.run(["lz4", "-dc", virt], capture_output=True, check=True).stdout
    subprocess.run(["cpio", "-idm", "--quiet"], input=cpio, cwd=t + "/virt", check=True)
    subprocess.run(["tar", "-C", t + "/sys", "-xzf", "%s/%s/%s/system_dlkm_staging_archive.tar.gz" % (GKI, bid, target)], check=True)
    ko = {os.path.basename(p)[:-3]: p for d in ("virt", "sys") for p in glob.glob(t + "/" + d + "/**/*.ko", recursive=True)}
    deps = {}
    for f in glob.glob(t + "/virt/**/modules.dep", recursive=True):
        for line in open(f):
            m, d = line.split(":", 1)
            deps[os.path.basename(m)[:-3]] = [os.path.basename(x)[:-3] for x in d.split()]
    order = []

    def add(m):
        if m in order or m not in ko:
            return      # built into this kernel
        for d in deps.get(m, []):
            add(d)
        order.append(m)

    for m in WANT:
        add(m)
    files = ["lib", "lib/modules"]
    for m in order:
        shutil.copy(ko[m], t + "/root/lib/modules/")
        files.append("lib/modules/%s.ko" % m)
    a = subprocess.run(["cpio", "-o", "-H", "newc", "-R", "0:0", "--quiet"], input="\n".join(files).encode(), cwd=t + "/root",
                       capture_output=True, check=True).stdout
    with gzip.open(out, "wb", compresslevel=6) as f:
        f.write(a)
    print(bid, target, " ".join(order), os.path.getsize(out))
