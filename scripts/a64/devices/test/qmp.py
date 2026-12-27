#!/usr/bin/env python3
"""usage: qmp.py SOCKET shot OUT.png            QEMU's picture of its virtio-gpu
       qmp.py SOCKET mem OUT.png ADDR W H     a simple-framebuffer in guest RAM (XRGB8888) as PNG"""
import json, os, socket, struct, sys, zlib

sock, cmd, out = sys.argv[1], sys.argv[2], os.path.abspath(sys.argv[3])
s = socket.socket(socket.AF_UNIX)
s.connect(sock)
f = s.makefile("rw")
f.readline()


def run(execute, **arguments):
    f.write(json.dumps({"execute": execute, "arguments": arguments}) + "\n")
    f.flush()
    while True:
        r = json.loads(f.readline())
        assert "error" not in r, r
        if "return" in r:
            return


run("qmp_capabilities")
if cmd == "shot":
    run("screendump", filename=out, format="png")
    sys.exit(0)
addr, w, h = int(sys.argv[4], 0), int(sys.argv[5]), int(sys.argv[6])
run("pmemsave", val=addr, size=w * h * 4, filename=out + ".raw")
raw = open(out + ".raw", "rb").read()
os.remove(out + ".raw")
rows = bytearray()
for y in range(h):
    line = raw[y * w * 4:(y + 1) * w * 4]
    rgb = bytearray(w * 3)
    rgb[0::3], rgb[1::3], rgb[2::3] = line[2::4], line[1::4], line[0::4]
    rows += b"\0" + rgb
chunk = lambda t, d: struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
open(out, "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) +
                      chunk(b"IDAT", zlib.compress(bytes(rows))) + chunk(b"IEND", b""))
