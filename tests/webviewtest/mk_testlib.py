#!/usr/bin/env python3
"""Writes the two binary files embedded (base64) in Ac239Tests: a resources.arsc with package id 0x00,
as Android 5+ aapt --shared-lib makes, and a compiled XML that refers to it. The 4.2.2 aapt cannot.
usage: mk_testlib.py  (prints ARSC=... and XML=...)"""
import base64, struct

def chunk(t, header, body):
    return struct.pack('<HHI', t, 8 + len(header), 8 + len(header) + len(body)) + header + body

def pool(strings):
    offs, data = [], b''
    for s in strings:
        offs.append(len(data))
        data += struct.pack('<H', len(s)) + s.encode('utf-16le') + b'\0\0'
    data += b'\0' * (-len(data) % 4)
    start = 28 + 4 * len(strings)
    return chunk(1, struct.pack('<IIIII', len(strings), 0, 0, start, 0), struct.pack('<%dI' % len(offs), *offs) + data)

def value(dtype, data):
    return struct.pack('<HBBI', 8, 0, dtype, data)

def simple(key, dtype, data):
    return struct.pack('<HHI', 8, 0, key) + value(dtype, data)

def bag(key, parent, items):
    return struct.pack('<HHIII', 16, 1, key, parent, len(items)) + b''.join(struct.pack('<I', n) + value(t, d) for n, t, d in items)

def rtype(tid, entries):
    spec = chunk(0x202, struct.pack('<BBHI', tid, 0, 0, len(entries)), struct.pack('<%dI' % len(entries), *[0] * len(entries)))
    offs, data = [], b''
    for e in entries:
        offs.append(len(data)); data += e
    config = struct.pack('<I', 36) + b'\0' * 32
    header = struct.pack('<BBHII', tid, 0, 0, len(entries), 8 + 12 + len(config) + 4 * len(entries)) + config
    return spec + chunk(0x201, header, struct.pack('<%dI' % len(offs), *offs) + data)

REF, STR, INT, COLOR, DYNREF = 1, 3, 0x10, 0x1c, 7
TEXT_COLOR = 0x01010098

keys = ['libA', 'libB', 'hello', 'alias', 'Lib', 'Child', 't']
types = pool(['attr', 'string', 'style', 'xml'])
keypool = pool(keys)
body = (rtype(1, [bag(0, 0, [(0x01000000, INT, 0xffff)]), bag(1, 0, [(0x01000000, INT, 0xffff)])])
        + rtype(2, [simple(2, STR, 0), simple(3, DYNREF, 0x00020000)])
        # Lib: parent is the framework's TextAppearance; Child: parent is Lib (inside the library)
        + rtype(3, [bag(4, 0x01030042, [(0x00010000, DYNREF, 0x00020000), (TEXT_COLOR, COLOR, 0xff112233)]),
                    bag(5, 0x00030000, [(0x00010001, INT, 7)])])
        + rtype(4, [simple(6, STR, 1)]))
name = 'com.jbr.testlib'.encode('utf-16le').ljust(256, b'\0')
head = struct.pack('<I', 0) + name + struct.pack('<IIIII', 288, 4, 288 + len(types), len(keys), 0)
package = chunk(0x200, head, types + keypool + body)
arsc = chunk(2, struct.pack('<I', 1), pool(['from lib', 'res/xml/t.xml']) + package)

# <a libA="@hello (dynamic)" android:text="plain"/>
strings = pool(['libA', 'text', 'a', 'plain'])
resmap = chunk(0x180, b'', struct.pack('<II', 0x00010000, 0x0101014f))
NONE = 0xffffffff
def attr(name, raw, dtype, data):
    return struct.pack('<III', NONE, name, raw) + value(dtype, data)
start = chunk(0x102, struct.pack('<II', 1, NONE),
              struct.pack('<IIHHHHHH', NONE, 2, 20, 20, 2, 0, 0, 0)
              + attr(0, NONE, DYNREF, 0x00020000) + attr(1, 3, STR, 3))
end = chunk(0x103, struct.pack('<II', 1, NONE), struct.pack('<II', NONE, 2))
xml = chunk(3, b'', strings + resmap + start + end)

print('ARSC=' + base64.b64encode(arsc).decode())
print('XML=' + base64.b64encode(xml).decode())
