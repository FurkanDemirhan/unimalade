#!/usr/bin/env python3
"""What a dex file needs from the platform and the platform does not have. usage: dexrefs.py APK_OR_DEX... -- FRAMEWORK_JAR...
Prints missing classes, methods and fields that the first files reference (superclasses and interfaces are followed).
Reflection is not seen. `dexrefs.py --classes FILE REGEX` lists class names."""
import io, re, struct, sys, zipfile


def uleb(d, p):
    v = s = 0
    while True:
        b = d[p]; p += 1
        v |= (b & 0x7f) << s; s += 7
        if b < 0x80:
            return v, p


class Dex:
    def __init__(self, d):
        h = lambda o: struct.unpack_from("<I", d, o)[0]
        strs = []
        for i in range(h(0x38)):
            p = h(h(0x3c) + 4 * i)
            _, p = uleb(d, p)
            strs.append(d[p:d.index(b"\0", p)].decode("utf-8", "replace"))
        types = [strs[h(h(0x44) + 4 * i)] for i in range(h(0x40))]
        protos = []
        for i in range(h(0x48)):
            _, ret, off = struct.unpack_from("<III", d, h(0x4c) + 12 * i)
            a = [types[struct.unpack_from("<H", d, off + 4 + 2 * j)[0]] for j in range(h(off))] if off else []
            protos.append("(%s)%s" % ("".join(a), types[ret]))
        self.fields, self.methods = [], []
        for i in range(h(0x50)):
            c, t, n = struct.unpack_from("<HHI", d, h(0x54) + 8 * i)
            self.fields.append((types[c], strs[n] + ":" + types[t]))
        for i in range(h(0x58)):
            c, p, n = struct.unpack_from("<HHI", d, h(0x5c) + 8 * i)
            self.methods.append((types[c], strs[n] + protos[p]))
        self.types = types
        self.classes = {}
        for i in range(h(0x60)):
            c, _, sup, ifs, _, _, data, _ = struct.unpack_from("<8I", d, h(0x64) + 32 * i)
            supers = [] if sup == 0xffffffff else [types[sup]]
            if ifs:
                supers += [types[struct.unpack_from("<H", d, ifs + 4 + 2 * j)[0]] for j in range(h(ifs))]
            members = set()
            if data:
                p = data
                n = []
                for _ in range(4):
                    v, p = uleb(d, p); n.append(v)
                for table, count, extra in ((self.fields, n[0], 1), (self.fields, n[1], 1), (self.methods, n[2], 2), (self.methods, n[3], 2)):
                    idx = 0
                    for _ in range(count):
                        v, p = uleb(d, p); idx += v
                        for _ in range(extra):
                            _, p = uleb(d, p)
                        members.add(table[idx][1])
            self.classes[types[c]] = (supers, members)


def load(path):
    if path.endswith(".dex"):
        return [Dex(open(path, "rb").read())]
    z = zipfile.ZipFile(path)
    return [Dex(z.read(n)) for n in z.namelist() if re.match(r"classes\d*\.dex$", n)]


def main():
    if sys.argv[1] == "--classes":
        for d in load(sys.argv[2]):
            print("\n".join(sorted(c for c in d.classes if re.search(sys.argv[3], c))))
        return
    cut = sys.argv.index("--")
    app = [d for p in sys.argv[1:cut] for d in load(p)]
    have = {}
    for p in sys.argv[cut + 1:]:
        for d in load(p):
            have.update(d.classes)
    own = set()
    for d in app:
        own.update(d.classes)

    def find(c, m, seen):
        if c in seen or c not in have:
            return False
        seen.add(c)
        supers, members = have[c]
        return m in members or any(find(s, m, seen) for s in supers)

    platform = re.compile(r"^L(android|java|javax|dalvik|org/json|org/w3c|org/xml|org/apache)/")
    miss = set()
    for d in app:
        for t in d.types:
            t = t.lstrip("[")
            if platform.match(t) and t not in own and t not in have:
                miss.add("class " + t)
        for kind, table in (("method", d.methods), ("field", d.fields)):
            for c, m in table:
                if platform.match(c) and c not in own and c in have and not find(c, m, set()):
                    miss.add("%s %s->%s" % (kind, c, m))
    print("\n".join(sorted(miss)))


if __name__ == "__main__":
    main()
