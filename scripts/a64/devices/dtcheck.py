#!/usr/bin/env python3
"""Which enabled device-tree nodes have no built-in driver? (the initramfs carries no modules)
usage: dtcheck.py KERNEL_SRC .config board.dtb    (needs dtc; run inside a container)
A hint, not a proof: drivers are found by their compatible string, the CONFIG symbol by the Makefile."""
import os, re, subprocess, sys

src, config, dtb = sys.argv[1:]
cfg = dict(re.findall(r"^(CONFIG_\w+)=(.*)$", open(config).read(), re.M))
match = re.compile(r'(?:\.compatible\s*=\s*|_DECLARE\w*\s*\([^,()]+,\s*)"([^"]+)"')
drivers = {}
for top in ("drivers", "sound", "arch/arm64"):
    for d, _, files in os.walk(os.path.join(src, top)):
        for f in files:
            if f.endswith(".c"):
                for c in match.findall(open(os.path.join(d, f), errors="ignore").read()):
                    drivers.setdefault(c, []).append(os.path.join(d, f))


def makefile(d):
    for n in ("Makefile", "Kbuild"):
        if os.path.exists(os.path.join(d, n)):
            return open(os.path.join(d, n), errors="ignore").read().replace("\\\n", " ")
    return ""


def state(d, obj, seen=()):
    """y / m / n and the symbol, for object `obj` in directory `d`"""
    best = ("?", "not in Makefile")
    for lhs, rhs in re.findall(r"^([\w\-$()]+)\s*[:+]?=\s*(.*)$", makefile(d), re.M):
        if obj not in rhs.split():
            continue
        m = re.match(r"obj-\$\((CONFIG_\w+)\)$", lhs)
        if m:
            r = (cfg.get(m.group(1), "n"), m.group(1))
        elif lhs == "obj-y":
            r = ("y", "obj-y")
        else:
            m = re.match(r"([\w\-]+?)-(?:y|objs|\$\((CONFIG_\w+)\))$", lhs)
            if not m or m.group(1) + ".o" in seen:
                continue
            r = state(d, m.group(1) + ".o", seen + (obj,))
            if m.group(2) and cfg.get(m.group(2)) != "y":
                r = (cfg.get(m.group(2), "n"), m.group(2))
        if r[0] == "y":
            break_here = r
            best = break_here
            break
        best = r
    if best[0] == "y" and os.path.abspath(d) != os.path.abspath(src):
        up = os.path.dirname(d)
        if re.search(r"^obj-\S+\s*[:+]?=.*\b%s/" % re.escape(os.path.basename(d)), makefile(up), re.M):
            parent = state(up, os.path.basename(d) + "/", seen)
            if parent[0] != "y":
                return parent
    return best


dts = subprocess.run(["dtc", "-q", "-I", "dtb", "-O", "dts", dtb], capture_output=True, text=True, check=True).stdout
stack, nodes = [], []
for line in dts.splitlines():
    s = line.strip()
    if s.endswith("{"):
        stack.append({"name": s[:-1].strip(), "off": bool(stack and stack[-1]["off"]), "compat": []})
    elif s == "};":
        n = stack.pop()
        if n["compat"]:
            nodes.append(n)
    elif stack and s.startswith("status = "):
        stack[-1]["off"] = stack[-1]["off"] or s not in ('status = "okay";', 'status = "ok";')
    elif stack and s.startswith("compatible = "):
        stack[-1]["compat"] = re.findall(r'[^"\\0, ][^"\\]*(?:,[^"\\]+)?', s[len("compatible = "):].rstrip(";"))

generic = {"simple-bus", "simple-mfd", "syscon", "fixed-clock", "arm,armv8", "cache"}
bad = 0
for n in nodes:
    compat = [c for c in n["compat"] if c]
    if n["off"] or set(compat) & generic or n["name"].startswith(("cpu@", "l2-cache", "opp", "/")):
        continue
    found = [(state(os.path.dirname(f), os.path.basename(f)[:-2] + ".o"), f, c) for c in compat for f in drivers.get(c, [])]
    if any(s[0] == "y" for s, _, _ in found):
        continue
    bad += 1
    if found:
        (v, sym), f, c = found[0]
        print("%-28s %-34s %s=%s  %s" % (n["name"], c, sym, v, os.path.relpath(f, src)))
    else:
        print("%-28s %-34s no driver" % (n["name"], compat[0] if compat else "?"))
print("%d of %d nodes without a built-in driver" % (bad, len(nodes)))
