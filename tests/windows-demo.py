#!/usr/bin/env python3
"""AC251 proof in the simulator: boots QEMU_IMAGES (default artifacts/qemu_windows, with the selftest jar at
/system/etc/jbrtest.jar) with the corpus disk and drives the window frames, split screen and settings by touch,
mouse and keys. usage: windows-demo.py [step ...]   Screenshots: artifacts/shots/ac251-*.png
Steps: frame snap mouse keys split dialog apps measure idle recents settings (default: the first six; recents
and settings need NAVBAR=1 SIZE=480x768; idle wants WINDOWS=0)."""
import json, os, re, sys, time
R = "/Volumes/Android-Source"
os.environ["QEMU_IMAGES"] = os.environ.get("QEMU_IMAGES", R + "/artifacts/qemu_windows")
os.environ["QEMU_DRIVES"] = "-drive file=%s/artifacts/corpus-fat32.img,format=raw,if=none,id=corp,readonly=on -device virtio-blk-device,drive=corp" % R
sys.path.insert(0, R + "/scripts")
import qemu_lib

CALC, SET = "com.android.calculator2", "com.android.settings"
COMP = {CALC: CALC + "/.Calculator", SET: SET + "/.Settings", "com.android.deskclock": "com.android.deskclock/.DeskClock"}
TOUCH = "CLASSPATH=/system/etc/jbrtest.jar app_process /system/bin com.jbr.selftest.Touch"
q = None
failed = []


def sh(c, t=90):
    out = q.sh(c, t)
    return "\n".join(l for l in out.split("\n") if "@@" not in l)


def check(name, ok, detail=""):
    print("%s %s %s" % ("PASS" if ok else "FAIL", name, "" if ok else str(detail)[-500:]), flush=True)
    if not ok:
        failed.append(name)


def windows():
    """[(title, frame)] of the windows ready for display, top first"""
    out = sh("dumpsys window windows | grep -E '^  Window #|mFrame=|isReadyForDisplay' ")
    res, title, ready = [], None, False
    for line in out.split("\n"):
        m = re.search(r"Window #\d+ Window\{\S+ \S+ (.*)\}:", line)
        if m:
            title, ready = m.group(1), False
        if "isReadyForDisplay()=true" in line:
            ready = True
        m = re.search(r"mFrame=\[(-?\d+),(-?\d+)\]\[(-?\d+),(-?\d+)\]", line)
        if m and title and ready:
            res.append((title, tuple(map(int, m.groups()))))   # dumpsys lists the top one first
            title = None
    return res


def frame(part, ws=None):
    for t, f in ws if ws is not None else windows():
        if part in t:
            return f
    return None


def caption():
    return frame(":98")


def app(p):
    return frame(p + "/")


def focus():
    return sh("dumpsys window windows | grep -E 'mCurrentFocus|mFocusedApp'")


def fatal():
    out = sh("logcat -d -v brief '*:E' | grep -E -A14 'FATAL EXCEPTION|FATAL EXCEPTION IN SYSTEM'")
    return out if "FATAL" in out else ""


def settle(t=6):
    time.sleep(t)


def start(p, wait=90):
    sh("am start -n %s" % COMP.get(p, p))
    end = time.time() + wait
    while time.time() < end and p.split("/")[0] not in focus():
        time.sleep(1)
    settle(5)


def task(action, tid=-1, t=7):
    sh("am task window %d %s" % (tid, action))
    settle(t)


def touch(x1, y1, x2=None, y2=None, ms=400, extra=""):
    sh("%s %d %d %d %d %d %s" % (TOUCH, x1, y1, x1 if x2 is None else x2, y1 if y2 is None else y2, ms, extra), 60)
    settle(6)


def home():
    sh("input keyevent 3")
    settle()


def clear():
    for p in (CALC, SET, "com.android.deskclock"):
        sh("am force-stop %s" % p)
    home()


def window(p):
    start(p)
    task("window")


def buttons(c):
    """centres of minimize, maximize, close in a caption rect (36 dp each, at 240 dpi)"""
    y = (c[1] + c[3]) // 2
    return (c[2] - 135, y), (c[2] - 81, y), (c[2] - 27, y)


def step_frame():
    clear()
    sh("logcat -c")
    window(CALC)
    c, a = caption(), app(CALC)
    q.shot("ac251-frame")
    check("caption above the app", c and a and c[3] == a[1] and (c[0], c[2]) == (a[0], a[2]), windows())
    y = (c[1] + c[3]) // 2
    touch(c[0] + 90, y, c[0] + 130, y + 120, 600)
    c2 = caption()
    check("drag by the caption moves", c2 and c2[1] > c[1] + 60 and c2[2] - c2[0] == c[2] - c[0], (c, c2))
    q.shot("ac251-moved")
    a = app(CALC)
    touch(a[2] - 8, a[3] - 8, a[2] - 60, a[3] - 40, 600)
    a2 = app(CALC)
    check("grip resizes", a2 and a2[2] < a[2] and (a2[0], a2[1]) == (a[0], a[1]), (a, a2))
    a = a2
    touch(a[0] - 8, (a[1] + a[3]) // 2, 2, (a[1] + a[3]) // 2, 600)
    a2 = app(CALC)
    check("left edge (outside the window) resizes", a2 and a2[0] < a[0] and a2[2] == a[2], (a, a2))
    q.shot("ac251-resized")
    normal = app(CALC)
    c = caption()
    touch(c[0] + 90, (c[1] + c[3]) // 2, ms=40, extra="double")
    m = app(CALC)
    q.shot("ac251-maximized")
    check("double tap maximizes", m and m[0] == 0 and m[2] - m[0] >= 470 and m[3] - m[1] > normal[3] - normal[1], (normal, m))
    c = caption()
    touch(*buttons(c)[1], ms=60)
    check("maximize button restores", app(CALC) == normal, (normal, app(CALC)))
    touch(*buttons(caption())[0], ms=60)
    q.shot("ac251-minimized")
    check("minimize button hides", not caption() and not app(CALC) and "Launcher" in focus(), (windows(), focus()))
    start(CALC)
    check("reopened: same window", app(CALC) == normal, (normal, app(CALC)))
    touch(*buttons(caption())[2], ms=60)
    check("close button closes", not caption() and not app(CALC), windows())
    window(CALC)
    check("bounds remembered per app", app(CALC) == normal, (normal, app(CALC)))
    check("no crash (frame)", not fatal(), fatal())


def step_snap():
    clear()
    window(CALC)
    c = caption()
    y = (c[1] + c[3]) // 2
    touch(c[0] + 90, y, 2, 300, 600)
    a = app(CALC)
    q.shot("ac251-snap-left")
    check("drag to the left edge: left half", a and a[0] == 0 and a[2] in range(236, 245) and a[3] > 650, a)
    c = caption()
    touch(c[0] + 40, (c[1] + c[3]) // 2, 250, 10, 700)
    a = app(CALC)
    check("drag to the top: maximized", a and a[0] == 0 and a[2] >= 470 and a[3] > 650, a)
    c = caption()
    touch(c[0] + 60, (c[1] + c[3]) // 2, c[0] + 100, 260, 700)
    a = app(CALC)
    check("drag off the top restores the size", a and a[2] - a[0] < 470, a)
    check("no crash (snap)", not fatal(), fatal())


def step_mouse():
    clear()
    window(CALC)
    c, a = caption(), app(CALC)
    y = (c[1] + c[3]) // 2
    touch(c[0] + 90, y, c[0] + 90, y - 90, 500, "mouse")
    c2 = caption()
    check("mouse drag moves", c2 and c2[1] < c[1] - 40, (c, c2))
    a = app(CALC)
    touch(a[2] + 8, a[3] + 8, a[2] - 30, a[3] - 30, 500, "mouse")
    a2 = app(CALC)
    check("mouse drag at the corner resizes both ways", a2 and a2[2] < a[2] and a2[3] < a[3], (a, a2))
    c = caption()
    touch(c[0] + 90, (c[1] + c[3]) // 2, ms=40, extra="mouse double")
    check("double click maximizes", app(CALC) and app(CALC)[2] - app(CALC)[0] >= 470, app(CALC))
    q.shot("ac251-mouse")
    check("no crash (mouse)", not fatal(), fatal())


def key(k):
    q.monitor("sendkey " + k)
    settle(7)


def step_keys():
    clear()
    window(CALC)
    a = app(CALC)
    key("meta_l-left")
    check("meta+left snaps", app(CALC) and app(CALC)[0] == 0 and app(CALC)[2] < 245, app(CALC))
    key("meta_l-right")
    check("meta+right snaps", app(CALC) and app(CALC)[0] > 235, app(CALC))
    key("meta_l-up")
    check("meta+up maximizes", app(CALC) and app(CALC)[2] - app(CALC)[0] >= 470, app(CALC))
    key("meta_l-down")
    check("meta+down restores", app(CALC) == a, (a, app(CALC)))
    key("alt-f4")
    check("alt+f4 closes", not app(CALC) and not caption(), windows())
    check("no crash (keys)", not fatal(), fatal())


def split_frames():
    ws = windows()
    return frame(":96", ws) or frame("JbrFrame divider", ws), frame(CALC + "/", ws), frame(SET + "/", ws)


def step_split():
    clear()
    sh("logcat -c")
    start(SET)
    start(CALC)
    task("split", t=12)
    d = frame("JbrFrame divider")
    q.shot("ac251-split-choose")
    check("split: the other half offers apps", frame("JbrFrame chooser") and frame(CALC + "/")[3] == d[1], windows())
    touch(240, d[3] + 108, ms=60)     # first app of the list
    settle(8)
    d, one, two = split_frames()
    q.shot("ac251-split")
    check("split: two halves and a divider", d and one and two and one[3] == d[1] and two[1] == d[3], (d, one, two))
    st = sh("dumpsys activity activities | grep -E 'Hist #|state=|visible=' ")
    check("launcher not drawn under the split", re.search(r"launcher(?:(?!Hist #).)*visible=false", st, re.S), st[-600:])
    y = (d[1] + d[3]) // 2
    touch(240, y, 240, 260, 700)
    d2, one2, two2 = split_frames()
    q.shot("ac251-split-third")
    check("divider to one third", d2 and one2[3] - one2[1] < one[3] - one[1] - 60 and two2[1] == d2[3], (one, one2, d2))
    y = (d2[1] + d2[3]) // 2
    touch(240, y, 240, 560, 700)
    d3, one3, two3 = split_frames()
    q.shot("ac251-split-twothirds")
    check("divider to two thirds", d3 and one3[3] - one3[1] > one[3] - one[1] + 60, (one, one3, d3))
    touch(240, 200, ms=60)
    check("tap focuses the top half", CALC in focus(), focus())
    touch(240, 650, ms=60)
    check("tap focuses the bottom half", SET in focus(), focus())
    sh("settings put system accelerometer_rotation 0; settings put system user_rotation 1")
    settle(20)
    d, one, two = split_frames()
    q.shot("ac251-split-landscape")
    check("landscape: side by side", d and one and two and one[2] == d[0] and two[0] == d[2], (d, one, two))
    sh("settings put system user_rotation 0")
    settle(20)
    d = split_frames()[0]
    touch(240, (d[1] + d[3]) // 2, 240, 795, 700)
    q.shot("ac251-split-dismissed")
    w = windows()
    a = frame(CALC + "/", w)
    check("divider to the end: the other app full screen", not frame("JbrFrame", w) and a and a[3] - a[1] > 600, w)
    check("no crash (split)", not fatal(), fatal())


def step_recents():
    """needs NAVBAR=1 SIZE=480x768 (coordinates of that layout): the recent apps menu and the Recents key"""
    def nav():
        f = frame("NavigationBar")
        return ((f[2] - f[0]) * 5 // 6, (f[1] + f[3]) // 2)

    clear()
    sh("logcat -c")
    start(SET)
    start(CALC)
    touch(*nav(), ms=60)
    settle(8)
    touch(320, 590, ms=1200)          # hold the Calculator card
    q.shot("ac251-recents-menu")
    touch(136, 436, ms=60)            # "Split screen"
    settle(8)
    q.shot("ac251-recents-split")
    check("recents > Split screen", frame("JbrFrame chooser"), windows())
    d = frame("JbrFrame divider")
    touch(240, d[3] + 108, ms=60)
    settle(8)
    touch(*nav(), ms=1200)
    settle(8)
    check("hold Recents: leaves split", not frame("JbrFrame") and "Recents" not in focus(), (windows(), focus()))
    touch(*nav(), ms=1200)
    settle(10)
    q.shot("ac251-longpress-split")
    check("hold Recents again: split", frame("JbrFrame chooser"), windows())
    task("toggle-split", t=9)
    clear()
    start(SET)
    start(CALC)
    touch(*nav(), ms=60)
    settle(8)
    touch(320, 590, ms=1200)
    touch(136, 510, ms=60)            # "Window"
    settle(8)
    q.shot("ac251-recents-window")
    check("recents > Window", caption() and app(CALC), windows())
    check("no crash (recents)", not fatal(), fatal())


class Mouse:
    """the simulator's PS/2 mouse through the QEMU monitor; slow moves, so that no pointer acceleration applies.
    The monitor takes one client: connected only while used, so that screenshots work between."""
    def __init__(self):
        self.c = None
        self.x = self.y = 0
        self.send(*["mouse_move -100 -100"] * 25)   # into the top left corner
        self.close()

    def send(self, *lines, **kw):
        import socket
        if self.c is None:
            self.c = socket.create_connection(("127.0.0.1", q.port), timeout=10)
            self.c.recv(4096)
        for line in lines:
            self.c.sendall((line + "\n").encode())
            time.sleep(kw.get("pause", 0.06))
            self.c.recv(65536)

    def close(self):
        if self.c:
            self.c.close()
            self.c = None

    def move(self, x, y):
        while (self.x, self.y) != (x, y):
            dx, dy = max(-10, min(10, x - self.x)), max(-10, min(10, y - self.y))
            self.send("mouse_move %d %d" % (dx, dy))
            self.x, self.y = self.x + dx, self.y + dy
        time.sleep(0.5)

    def click(self, x, y, twice=False):
        self.move(x, y)
        for _ in range(2 if twice else 1):
            self.send("mouse_button 1", "mouse_button 0", pause=0.08)
        self.close()
        settle(6)

    def drag(self, x1, y1, x2, y2):
        self.move(x1, y1)
        self.send("mouse_button 1", pause=0.3)
        self.move(x2, y2)
        self.send("mouse_button 0")
        self.close()
        settle(6)


def step_large():
    """needs SIZE=1280x800 DENSITY=160 NAVBAR=1: taskbar, borders and the real mouse on a large screen"""
    clear()
    sh("logcat -c")
    window(SET)
    window(CALC)
    bar = frame("JbrTaskbar")
    check("large screen: a taskbar over the navigation bar", bar and bar[2] == 1280 and bar[3] - bar[1] == 48
          and bar[3] <= frame("NavigationBar")[1], (bar, windows()))
    m = Mouse()
    c = caption()
    m.drag(c[0] + 100, c[1] + 16, c[0] + 10, c[1] + 76)
    c2 = caption()
    check("real mouse: drag by the caption", c2 and abs(c2[0] - c[0] + 90) <= 12 and abs(c2[1] - c[1] - 60) <= 12, (c, c2))
    a = app(CALC)
    m.drag(a[2] + 5, a[3] - 6, a[2] - 95, a[3] - 66)   # just outside the right edge: under the window is the taskbar
    a2 = app(CALC)
    check("real mouse: resize at the corner", a2 and a2[2] < a[2] - 60 and a2[3] < a[3] - 30, (a, a2))
    q.shot("ac251-large-two-windows")
    m.click(caption()[0] + 100, caption()[1] + 16, twice=True)
    a = app(CALC)
    check("real mouse: double click maximizes, up to the taskbar", a and a[0] == 0 and a[2] == 1280 and a[3] == bar[1], (a, bar))
    q.shot("ac251-large-maximized")
    buttons_y = (bar[1] + bar[3]) // 2
    calc = (48 + 48 + 24, buttons_y)     # all apps, Settings, Calculator: in the order they started
    m.click(*calc)
    check("taskbar: click on the app in front minimizes", not app(CALC) and app(SET), windows())
    q.shot("ac251-large-minimized")
    m.click(*calc)
    check("taskbar: click again brings it back", app(CALC) and CALC in focus(), focus())
    m.click(48 + 24, buttons_y)
    check("taskbar: click raises a window behind", SET in focus() and app(CALC), focus())
    m.click(24, buttons_y)
    settle(6)
    q.shot("ac251-large-allapps")
    check("all apps button: the launcher", "com.android.launcher" in focus() and frame("JbrTaskbar"), focus())
    home()
    start(SET)
    task("full")
    q.shot("ac251-large-fullscreen-app")
    check("full window app ends above the taskbar", app(SET) and app(SET)[3] == bar[1], (app(SET), bar))
    check("no crash (large)", not fatal(), fatal())


def step_rotate():
    clear()
    sh("logcat -c")
    window(SET)
    window(CALC)
    q.shot("ac251-free-two")
    sh("settings put system accelerometer_rotation 0; settings put system user_rotation 1")
    settle(25)
    w = windows()
    q.shot("ac251-free-landscape")
    a, c = frame(CALC + "/", w), frame(":98", w)
    check("rotated: the windows fit the screen", a and c and c[0] >= 0 and c[1] >= 38 and a[2] <= 800 and a[3] <= 480, w)
    sh("settings put system user_rotation 0")
    settle(25)
    a, c = app(CALC), caption()
    check("rotated back", a and c and a[2] <= 480 and a[3] <= 800, windows())
    check("no crash (rotate)", not fatal(), fatal())


def step_keyboard():
    """removes the simulator's hardware keyboard (last step of a run), so that the soft one shows"""
    clear()
    sh("logcat -c")
    dev = sh("cat /proc/bus/input/devices")
    for block in dev.split("\n\n"):
        m = re.search(r"Handlers=.*\b(event\d+)", block)
        if m and "keyboard" in block.lower():
            sh("rm /dev/input/%s" % m.group(1))
    settle(15)
    sh("am start --bounds 0,300,480,720 -a android.intent.action.VIEW -d about:blank -n com.android.browser/.BrowserActivity")
    settle(40)
    before = app("com.android.browser")
    touch(200, before[1] + 30, ms=60)
    settle(12)
    q.shot("ac251-keyboard")
    ime, after = frame("InputMethod"), app("com.android.browser")
    shown = sh("dumpsys input_method | grep mInputShown")
    check("soft keyboard: shown, the window moved up", "mInputShown=true" in shown and after and after[1] < before[1], (before, after, ime, shown))
    ws = windows()
    titles = [t for t, _ in ws]
    c = frame(":98", ws)
    check("soft keyboard: the caption moved with it", c and after and c[3] == after[1], (c, after))
    check("soft keyboard: over the whole frame", "InputMethod" in titles
          and all(titles.index("InputMethod") < i for i, t in enumerate(titles) if "JbrFrame" in t), titles)
    sh("input keyevent 4")
    settle(8)
    check("keyboard closed: the window is back", app("com.android.browser") == before, (before, app("com.android.browser")))
    sh("am force-stop com.android.browser")
    check("no crash (keyboard)", not fatal(), fatal())


def step_ten():
    """restarts the framework in Ten light and in Ten dark: frames, taskbar and chooser in both"""
    for look, name in ((1, "light"), (2, "dark")):
        sh("setprop persist.sys.jbr_look %d; setprop sys.boot_completed 0; stop; sleep 3; start" % look)
        time.sleep(10)
        assert q.wait_for(r"(?m)^1\s*$", timeout=900, poll="getprop sys.boot_completed"), "restart failed"
        time.sleep(25)
        sh("input keyevent 224; input keyevent 82; setprop persist.sys.jbr_windows 1; settings put system jbr_taskbar 1")
        time.sleep(8)
        clear()
        sh("logcat -c")
        window(SET)
        window(CALC)
        q.shot("ac251-ten-%s-windows" % name)
        check("Ten %s: two windows with frames, taskbar" % name,
              caption() and app(CALC) and app(SET) and frame("JbrTaskbar"), windows())
        task("full")
        task("split", t=12)
        q.shot("ac251-ten-%s-split" % name)
        check("Ten %s: split asks for the second app" % name, frame("JbrFrame chooser"), windows())
        task("toggle-split", t=9)
        check("Ten %s: no crash" % name, not fatal(), fatal())
    sh("setprop persist.sys.jbr_look 0; settings put system jbr_taskbar 0")


def step_dialog():
    clear()
    sh("am start -a android.settings.DISPLAY_SETTINGS")
    settle(20)
    task("window")
    a = app(SET)
    touch((a[0] + a[2]) // 2, a[1] + 75, ms=60)
    q.shot("ac251-dialog")
    check("dialog inside the window", caption(), windows())
    sh("input keyevent 4")
    settle()
    # keyboard: the browser's address bar in a window low on the screen
    clear()
    sh("am start --bounds 0,300,480,720 -a android.intent.action.VIEW -d about:blank -n com.android.browser/.BrowserActivity")
    settle(40)
    a = app("com.android.browser")
    if a:
        touch(200, a[1] + 30, ms=60)
        settle(8)
        q.shot("ac251-keyboard")
        print("keyboard: before", a, "after", app("com.android.browser"), "caption", caption(),
              sh("dumpsys input_method | grep -E 'mInputShown'"))
        sh("input keyevent 4")
    sh("am force-stop com.android.browser")
    check("no crash (dialog, keyboard)", not fatal(), fatal())


def step_settings():
    """taps through to Unimalade > Windows; coordinates of NAVBAR=1 SIZE=480x768"""
    clear()
    start(SET)
    for _ in range(4):
        touch(240, 650, 240, 80, 300)
    touch(152, 512, ms=60)            # "Unimalade"
    touch(240, 650, 240, 150, 600)
    touch(152, 525, ms=60)            # "Windows"
    q.shot("ac251-settings")
    clear()


def step_idle():
    step_measure(idle=True)


def step_measure(idle=False):
    def numbers(label):
        settle(8)
        def pss(name):
            m = re.search(r"(?m)^\s*TOTAL\s+(\d+)", sh("dumpsys meminfo %s" % name, 120))
            return m.group(1) if m else "?"
        free = re.search(r"MemFree:\s+(\d+)", sh("cat /proc/meminfo"))
        sf = sh("dumpsys SurfaceFlinger", 120)
        total = re.findall(r"Total allocated[^\n]*?([\d.]+) ?K", sf)
        print("MEASURE", label, "| PSS kB system_server", pss("system"), "systemui", pss("com.android.systemui"), "| MemFree", free.group(1) if free else "?",
              "| graphic buffers KiB", total[-1] if total else "?", "| layers", len(re.findall(r"\+ Layer ", sf)), flush=True)

    def frames_of(label):
        """frame times of the focused window's surface over a swipe"""
        name = re.search(r"mCurrentFocus=Window\{\S+ \S+ (\S+?)[ }]", focus())
        if not name:
            return
        name = name.group(1)
        sh("dumpsys SurfaceFlinger --latency-clear")
        for _ in range(3):
            sh("input swipe 240 600 240 200; input swipe 240 200 240 600")
        out = sh("dumpsys SurfaceFlinger --latency '%s'" % name)
        t = [int(l.split()[1]) for l in out.split("\n") if len(l.split()) == 3 and l.split()[1].isdigit()]
        t = [v for v in t if 0 < v < 2 ** 62]
        d = sorted((b - a) / 1e6 for a, b in zip(t, t[1:]) if b > a and b - a < 3e8)
        print("FRAMES", label, name, "n=%d median=%.1f ms p90=%.1f ms" % (len(d), d[len(d) // 2], d[len(d) * 9 // 10])
              if d else "no data", flush=True)

    if idle:
        sh("setprop persist.sys.jbr_windows 0")
        clear()
        settle(60)
        numbers("idle, switch off")
        start(SET)
        numbers("one app, switch off")
        return
    clear()
    start(SET)
    numbers("full screen, one app")
    frames_of("full screen")
    task("window")
    start(CALC)
    task("window")
    numbers("two windows")
    start(SET)
    frames_of("two windows")
    for p in ("com.android.deskclock", "com.android.browser/.BrowserActivity"):
        start(p)
        task("window", t=10)
    numbers("four windows")
    q.shot("ac251-four")
    start(SET)
    frames_of("four windows")
    clear()
    numbers("closed again")


APPS = ["com.marktka.calculatorYou_33", "org.secuso.privacyfriendlydicer_101", "org.secuso.privacyfriendlysudoku_101",
        "org.secuso.privacyfriendlyruler_100", "org.secuso.privacyfriendlybattleship_101",
        "org.secuso.privacyfriendlyludo_100",
        "privacyfriendlyshoppinglist.secuso.org.privacyfriendlyshoppinglist_100", "com.daycalculator.dynamic.app_84",
        "dev.samyu.compoundcalculator_1", "com.tomatodev.timerdroid_1412312"]


def step_apps():
    table = []
    names = os.environ.get("APPS", ",".join(APPS)).split(",")
    for apk in names:
        p = apk.rsplit("_", 1)[0]
        if "package:" not in sh("pm path %s" % p):
            q.run("pm install -r /mnt/corpus/%s.apk" % apk, r"Success|Failure[^\n]*", 400)
    for i, apk in enumerate(names):
        p = apk.rsplit("_", 1)[0]
        row = {"app": p}
        clear()
        sh("logcat -c")
        sh("monkey -p %s -c android.intent.category.LAUNCHER 1" % p)
        settle(25)
        row["starts"] = p in focus()
        task("window", t=12)
        a, c = app(p), caption()
        row["window"] = bool(row["starts"] and a and c and c[3] == a[1])
        if i % 3 == 0:
            q.shot("ac251-app-window-%d" % i)
        if a and c:
            touch(c[0] + 60, (c[1] + c[3]) // 2, c[0] + 70, c[1] + 70, 500)
            a = app(p)
            touch(a[2] - 8, a[3] - 8, a[2] - 70, a[3] - 90, 600)
            a2 = app(p)
            row["resize"] = bool(a2 and a2[2] - a2[0] < a[2] - a[0] and p in focus())
            task("full", t=10)
        start(SET)
        sh("monkey -p %s -c android.intent.category.LAUNCHER 1" % p)
        settle(12)
        task("split", t=14)
        start(SET)
        d, mine, other = frame("JbrFrame divider"), app(p), app(SET)
        row["split"] = bool(d and mine and other and mine[3] <= d[1])
        q.shot("ac251-app-split-%d" % i)
        f = fatal()
        row["crash"] = f.split("\n")[1:4] if f else ""
        table.append(row)
        print("APP", json.dumps(row), flush=True)
        task("toggle-split", t=8)
        sh("am force-stop %s" % p)
    print("TABLE", json.dumps(table))


def main():
    global q
    q = qemu_lib.Qemu()
    print("qemu pid", q.p.pid, flush=True)
    try:
        assert q.wait_for(r"(?m)^1\s*$", timeout=900, poll="getprop sys.boot_completed"), "boot failed"
        sh("su")
        if os.environ.get("NAVBAR"):
            sh("setprop qemu.hw.mainkeys 0; stop; sleep 3; setprop sys.boot_completed 0; start")
            time.sleep(10)
            assert q.wait_for(r"(?m)^1\s*$", timeout=900, poll="getprop sys.boot_completed"), "reboot failed"
        sh("am display-size %s; am display-density %s" % (os.environ.get("SIZE", "480x800"), os.environ.get("DENSITY", "240")))
        sh("svc power stayon true")
        time.sleep(20)
        for _ in range(20):
            sh("input keyevent 224; input keyevent 82")
            time.sleep(6)
            f = focus()
            if "Keyguard" not in f and "com.android.launcher" in f:
                break
        sh("setprop persist.sys.jbr_windows %s" % os.environ.get("WINDOWS", "1"))
        for s in sys.argv[1:] or ["frame", "snap", "mouse", "keys", "split", "dialog"]:
            try:
                globals()["step_" + s]()
            except Exception as e:
                check("step " + s, False, repr(e))
                q.shot("ac251-error-" + s)
        print(sh("logcat -d -v brief | grep -E 'JbrWindows|AndroidRuntime'"))
    finally:
        q.stop(R + "/artifacts/logs/ac251-demo-console.log")
        print("FAILED:", failed if failed else "none", flush=True)


main()
