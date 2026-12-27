#!/usr/bin/env python3
"""Picture of the running arm64 VM's framebuffer (640x480 RGB565, two pages) as PNG. usage: shot.py OUT.png [ADB_PORT|QMP_SOCKET|HOST:QMP_PORT VMNAME]
With a QMP socket (GKI kernels: DRM, no fb0) QEMU itself writes the picture of its virtio-gpu."""
import json, os, socket, struct, subprocess, sys, tempfile, zlib

W, H = 640, 480
remote = len(sys.argv) > 2 and ":" in sys.argv[2]   # a VM of scripts/a64/kvm.sh: QEMU writes there, fetch the file
if len(sys.argv) > 2 and ("/" in sys.argv[2] or remote):
    s = socket.socket(socket.AF_INET if remote else socket.AF_UNIX)
    s.settimeout(60)
    s.connect((sys.argv[2].split(":")[0], int(sys.argv[2].split(":")[1])) if remote else sys.argv[2])
    f = s.makefile("rw")
    f.readline()   # greeting
    for cmd in ({"execute": "qmp_capabilities"},
                {"execute": "screendump", "arguments": {"filename": sys.argv[3] + ".png" if remote else os.path.abspath(sys.argv[1]), "format": "png"}}):
        f.write(json.dumps(cmd) + "\n")
        f.flush()
        r = {}
        while "return" not in r:
            r = json.loads(f.readline())
            assert "error" not in r, r
    if remote:
        loq = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../../artifacts/loq.sh")
        out = lambda a: subprocess.run([loq, a], capture_output=True, text=True, check=True).stdout.strip()
        subprocess.run(["rsync", "-q", "-e", out("--rsh"), out("--host") + ":unimalade/%s.png" % sys.argv[3], sys.argv[1]], check=True)
    sys.exit(0)
serial = "127.0.0.1:%s" % (sys.argv[2] if len(sys.argv) > 2 else 6555)     # only ever our own VM
subprocess.run(["adb", "connect", serial], stdout=subprocess.DEVNULL, check=True)


def adb(*args):
    return subprocess.run(["adb", "-s", serial] + list(args), stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, check=True, timeout=60).stdout


# the page on screen: yoffset of fb0 (sysfs "pan" is "x,y"). This adbd has no exec-out: dd to a file, then pull.
y = int(adb("shell", "/sbin/busybox cat /sys/class/graphics/fb0/pan").decode().strip().split(",")[1])
adb("shell", "/sbin/busybox dd if=/dev/graphics/fb0 of=/data/local/tmp/fb.raw bs=%d skip=%d count=%d 2>&1; echo ok" % (W * 2, y, H))
with tempfile.TemporaryDirectory() as d:
    adb("pull", "/data/local/tmp/fb.raw", d + "/fb.raw")
    raw = open(d + "/fb.raw", "rb").read()
assert len(raw) == W * H * 2, len(raw)
rows = bytearray()
for r in range(H):
    rows.append(0)
    for v in struct.unpack_from("<%dH" % W, raw, r * W * 2):
        rows += bytes(((v >> 11) * 255 // 31, (v >> 5 & 63) * 255 // 63, (v & 31) * 255 // 31))
chunk = lambda t, d: struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
with open(sys.argv[1], "wb") as f:
    f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", W, H, 8, 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(bytes(rows))) + chunk(b"IEND", b""))
