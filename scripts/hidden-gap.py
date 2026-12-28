#!/usr/bin/env python3
"""hidden-gap: members that Android 10 offers (api/current.txt) and that our classes HAVE, but with narrower access (an app gets
IllegalAccessError). The name-level gap scans count those as present. Reads the javac jars of the last ART build
(scripts/refresh-fwclasses.sh). usage: scripts/hidden-gap.py     -> one line per class or member; exit 1 when there are any
shortcut: overloads are told apart by parameter COUNT, compare types when a wrong hit shows up."""
import os, re, struct, sys, zipfile
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RANK = lambda f: 2 if f & 1 else 1 if f & 4 else 0          # public, protected, less


def nparams(desc):
    return len(re.findall(r"\[*(?:L[^;]+;|[BCDFIJSZ])", desc[1:desc.index(")")]))


def parse(b):
    n, o, cp, i = struct.unpack(">H", b[8:10])[0], 10, {}, 1
    while i < n:
        t = b[o]
        if t == 1:
            l = struct.unpack(">H", b[o + 1:o + 3])[0]; cp[i] = b[o + 3:o + 3 + l].decode("utf-8", "replace"); o += 3 + l
        elif t in (5, 6): o += 9; i += 1
        elif t in (7, 8, 16): cp[i] = struct.unpack(">H", b[o + 1:o + 3])[0]; o += 3
        elif t == 15: o += 4
        else: o += 5
        i += 1
    u2 = lambda p: struct.unpack(">H", b[p:p + 2])[0]
    acc, name, sup = u2(o), cp[cp[u2(o + 2)]], cp.get(cp.get(u2(o + 4)))
    o += 8 + 2 * u2(o + 6)
    out = []
    for kind in "fm":
        c = u2(o); o += 2
        for _ in range(c):
            f, nm, d, a = u2(o), cp[u2(o + 2)], cp[u2(o + 4)], u2(o + 6); o += 8
            for _ in range(a): o += 6 + struct.unpack(">I", b[o + 2:o + 6])[0]
            if not f & 0x1000: out.append((kind, nm, nparams(d) if kind == "m" else 0, RANK(f)))
    c = u2(o); o += 2                                         # an inner class's real access is in InnerClasses
    for _ in range(c):
        an, l = cp[u2(o)], struct.unpack(">I", b[o + 2:o + 6])[0]
        if an == "InnerClasses":
            for k in range(u2(o + 6)):
                q = o + 8 + 8 * k
                if cp[cp[u2(q)]] == name: acc = u2(q + 6)
        o += 6 + l
    return name, sup, RANK(acc), out


ours = {}
for j in ("core.jar", "framework.jar"):
    z = zipfile.ZipFile(os.path.join(R, "artifacts/fwclasses-art", j))
    for e in z.namelist():
        if e.endswith(".class"):
            n, sup, acc, mem = parse(z.read(e)); ours[n] = (sup, acc, mem)


def best(cls, key):
    """widest access of the member in the class or its parents (None = not there)"""
    r = None
    while cls in ours:
        for k, n, p, a in ours[cls][2]:
            if (k, n, p) == key and (n != "<init>" or r is None or a > r): r = a if r is None else max(r, a)
        if key[1] == "<init>": break
        cls = ours[cls][0]
    return r


assert best("android/view/View", ("m", "setVisibility", 1)) == 2 and best("android/view/View", ("m", "onDraw", 1)) == 1
pkg = cls = None; bad = 0


def strip(s):
    while re.search(r"<[^<>]*>", s): s = re.sub(r"<[^<>]*>", "", s)
    return re.sub(r"@[\w.]+(\([^()]*\))?\s*", "", s)


for l in open(os.path.join(R, "ref/android-10/frameworks/base/api/current.txt")):
    m = re.match(r"package ([\w.]+) ", l)
    if m: pkg = m.group(1).replace(".", "/"); continue
    s = strip(l)
    m = re.match(r"  (public|protected) .*?\b(?:class|interface|enum) ([\w.]+)", s) or re.match(r"  (public) @?interface ([\w.]+)", l)
    if m:
        cls = pkg + "/" + m.group(2).replace(".", "$")
        if cls in ours and ours[cls][1] < (2 if m.group(1) == "public" else 1): bad += 1; print("class ", cls)
        continue
    m = re.match(r"    (ctor|method|field|enum_constant) (public|protected) (.*);", s)
    if not m or cls not in ours: continue
    kind, vis, rest = m.groups()
    if kind in ("ctor", "method"):
        nm, par = re.match(r"(?:.*? )?([\w.$]+)\((.*)\)", rest).groups()
        n = 0 if not par.strip() else par.count(",") + 1
        if kind == "ctor":                                    # an inner class takes its outer object as well
            key = [("m", "<init>", n), ("m", "<init>", n + 1)]
        else: key = [("m", nm, n)]
    else:
        key = [("f", rest.split(" = ")[0].split()[-1], 0)]
    a = [x for x in (best(cls, k) for k in key) if x is not None]
    if a and max(a) < (2 if vis == "public" else 1): bad += 1; print("member", cls, s.strip()[:150])
print(bad, "hidden"); sys.exit(bool(bad))
