#!/usr/bin/env python3
"""Drive a VM of scripts/a64/kvm.sh (the PC image) by QMP. usage: qmp.py HOST:PORT VMNAME CMD...
CMDs, any number, in order:  shot=FILE.png   key=alt+tab (qcodes; meta_l, left, ret ...)   down=KEY  up=KEY
  move=X,Y (mouse to that screen pixel: into the corner, then small slow steps, so no acceleration)   click  dblclick
  press  release  drag=X,Y (with the button held)   wheel=N (negative: down)   sleep=SECONDS   powerdown"""
import json, os, socket, subprocess, sys, time

addr, vm = sys.argv[1].split(":"), sys.argv[2]
s = socket.create_connection((addr[0], int(addr[1])), 60)
f = s.makefile("rw")
f.readline()
pos = None


def run(name, **args):
    f.write(json.dumps({"execute": name, "arguments": args}) + "\n")
    f.flush()
    while True:
        r = json.loads(f.readline())
        assert "error" not in r, r
        if "return" in r:
            return r["return"]


def events(*ev):
    run("input-send-event", events=list(ev))


def key(k, down):
    events({"type": "key", "data": {"down": down, "key": {"type": "qcode", "data": k}}})


def button(b, down):
    events({"type": "btn", "data": {"down": down, "button": b}})


def rel(dx, dy):
    events({"type": "rel", "data": {"axis": "x", "value": dx}}, {"type": "rel", "data": {"axis": "y", "value": dy}})


def walk(dx, dy):
    while dx or dy:
        x, y = max(-6, min(6, dx)), max(-6, min(6, dy))
        rel(x, y)
        dx, dy = dx - x, dy - y
        time.sleep(0.02)


run("qmp_capabilities")
for cmd in sys.argv[3:]:
    c, _, v = cmd.partition("=")
    if c == "shot":
        run("screendump", filename=vm + ".png", format="png")
        loq = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../../artifacts/loq.sh")
        out = lambda a: subprocess.run([loq, a], capture_output=True, text=True, check=True).stdout.strip()
        subprocess.run(["rsync", "-q", "-e", out("--rsh"), out("--host") + ":unimalade/%s.png" % vm, v], check=True)
    elif c in ("key", "down", "up"):
        ks = v.split("+")
        if c != "up":
            for k in ks:
                key(k, True)
                time.sleep(0.05)
        if c != "down":
            for k in reversed(ks):
                key(k, False)
                time.sleep(0.05)
    elif c in ("move", "drag"):
        x, y = map(int, v.split(","))
        if c == "move" or pos is None:
            for _ in range(30):
                rel(-200, -200)
                time.sleep(0.005)
            time.sleep(0.2)
            pos = (0, 0)
        walk(x - pos[0], y - pos[1])
        pos = (x, y)
    elif c in ("click", "dblclick"):
        for _ in range(2 if c == "dblclick" else 1):
            button("left", True)
            time.sleep(0.08)
            button("left", False)
            time.sleep(0.08)
    elif c in ("press", "release"):
        button("left", c == "press")
    elif c == "wheel":
        for _ in range(abs(int(v))):
            button("wheel-up" if int(v) > 0 else "wheel-down", True)
            button("wheel-up" if int(v) > 0 else "wheel-down", False)
            time.sleep(0.1)
    elif c == "sleep":
        time.sleep(float(v))
    elif c == "powerdown":
        run("system_powerdown")
    else:
        sys.exit("unknown command " + cmd)
    time.sleep(0.1)
