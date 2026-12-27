#!/usr/bin/env python3
"""A J7 boot image that already starts on the phone (its own BOOT from the backup, or a community kernel release) with our
stage-1 ramdisk in place of its own: kernel, device-tree table, addresses and command line stay. Nothing is written to a phone.
usage: j7-repack.py BOOT.img stage1.cpio.gz OUT.img      j7-repack.py --info BOOT.img"""
import hashlib, struct, sys

FIELDS = "kernel_size kernel_addr ramdisk_size ramdisk_addr second_size second_addr tags_addr page_size dt_size os_version".split()


def read(path):
    d = open(path, "rb").read()
    assert d[:8] == b"ANDROID!", "not an Android boot image: " + path
    h = dict(zip(FIELDS, struct.unpack_from("<10I", d, 8)))
    page = h["page_size"]
    assert page in (2048, 4096) and h["dt_size"] > 16, "not a header-v0 image with a Samsung device-tree table"
    parts, off = {}, page
    for n in ("kernel", "ramdisk", "second", "dt"):
        size = h[n + "_size"]
        parts[n] = d[off:off + size]
        assert len(parts[n]) == size, "truncated " + n
        off += (size + page - 1) // page * page
    assert parts["dt"][:4] == b"DTBH", "no DTBH table"
    return d, h, parts


def table(dt):
    for i in range(struct.unpack_from("<I", dt, 8)[0]):
        chip, platform, subtype, rev0, rev1 = struct.unpack_from("<5I", dt, 12 + 32 * i)
        yield "chip %d platform %#x subtype %#x hw_rev %d..%d" % (chip, platform, subtype, rev0, rev1)


if sys.argv[1] == "--info":
    d, h, parts = read(sys.argv[2])
    print(" ".join("%s=%#x" % kv for kv in h.items()))
    print("cmdline:", d[64:576].rstrip(b"\0").decode(errors="replace"))
    print("\n".join(table(parts["dt"])))
    sys.exit()
src, ramdisk, out = sys.argv[1:]
d, h, parts = read(src)
parts["ramdisk"] = open(ramdisk, "rb").read()
h["ramdisk_size"] = len(parts["ramdisk"])
page = h["page_size"]
head = bytearray(d[:page])
struct.pack_into("<10I", head, 8, *(h[n] for n in FIELDS))
sha = hashlib.sha1()
for n in ("kernel", "ramdisk", "second", "dt"):
    sha.update(parts[n])
    sha.update(struct.pack("<I", len(parts[n])))
head[576:608] = sha.digest().ljust(32, b"\0")
body = b"".join(parts[n] + b"\0" * (-len(parts[n]) % page) for n in ("kernel", "ramdisk", "second", "dt"))
img = bytes(head) + body + b"SEANDROIDENFORCE"
assert len(img) <= 33554432, "%d bytes do not fit BOOT (33554432)" % len(img)
open(out, "wb").write(img)
assert read(out)[2] == parts     # read back
print(out, len(img), "bytes;", "; ".join(table(parts["dt"])))
