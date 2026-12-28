#!/usr/bin/env python3
"""A disk image with named GPT partitions, for the QEMU test of the stored system. usage: mkgpt.py OUT NAME=FILE ..."""
import struct, sys, uuid, zlib
SEC, ALIGN = 512, 2048
out, parts = sys.argv[1], [a.split("=", 1) for a in sys.argv[2:]]
entries, start, data = b"", ALIGN, []
for name, path in parts:
    d = open(path, "rb").read()
    n = (len(d) + SEC - 1) // SEC
    entries += struct.pack("<16s16sQQQ72s", uuid.UUID("0fc63daf-8483-4772-8e79-3d69d8477de4").bytes_le, uuid.uuid4().bytes_le,
                           start, start + n - 1, 0, name.encode("utf-16-le"))
    data.append((start, d))
    start += (n + ALIGN - 1) // ALIGN * ALIGN
entries = entries.ljust(128 * 128, b"\0")
total = start + ALIGN
disk_id = uuid.uuid4().bytes_le


def header(me, other, table):
    h = bytearray(struct.pack("<8sIIIIQQQQ16sQIII", b"EFI PART", 0x10000, 92, 0, 0, me, other, 34, total - 34, disk_id, table,
                              128, 128, zlib.crc32(entries)))
    struct.pack_into("<I", h, 16, zlib.crc32(h))
    return bytes(h)


with open(out, "wb") as f:
    f.truncate(total * SEC)
    f.seek(446)
    f.write(struct.pack("<B3sB3sII", 0, b"\0\2\0", 0xee, b"\xff\xff\xff", 1, total - 1))
    f.seek(510)
    f.write(b"\x55\xaa")
    f.seek(SEC)
    f.write(header(1, total - 1, 2))
    f.seek(2 * SEC)
    f.write(entries)
    for lba, d in data:
        f.seek(lba * SEC)
        f.write(d)
    f.seek((total - 33) * SEC)
    f.write(entries)
    f.write(header(total - 1, 1, total - 33))
