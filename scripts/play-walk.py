#!/usr/bin/env python3
"""A random walk over every Settings page and every app with a launcher icon, without a model (the first pass of play-testing).
usage: scripts/play-walk.py --serial unimalade-j7 [--steps 14] [--seed 1] [--only REGEX]
After each step: FATAL EXCEPTION, Fatal signal, ANR, restarted system process. What may not be tapped is decided by
phone_ops.forbidden() (no resets, joins, accounts, calls, messages, lock/date/USB changes, uninstalls). Findings: artifacts/logs/play/."""
import argparse, os, random, re, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); import phone_ops

SETTINGS = ["Settings"] + ["Settings$%sActivity" % n for n in (
    "WirelessSettings WifiSettings AdvancedWifiSettings BluetoothSettings DataUsageSummary SoundSettings DisplaySettings StorageSettings PowerUsageSummary "
    "ManageApplications RunningServices StorageUse LocationSettings SecuritySettings InputMethodAndLanguageSettings SpellCheckersSettings UserDictionarySettings "
    "TextToSpeechSettings PrivacySettings ManageAccountsSettings AccountSyncSettings AccessibilitySettings DeviceInfoSettings UsbSettings DreamSettings WifiDisplaySettings AndroidBeamSettings").split()]

def candidates(ph, act):
    """(key, x, y) of everything on screen that may be tapped"""
    t = ph.tree
    title = " ".join(n["text"] for n in t if n["box"][1] < 150)[:40]
    out = []
    for i, n in enumerate(t):
        row = n["parent"] >= 0 and t[n["parent"]]["cls"] in ("ListView", "GridView", "ExpandableListView")
        x1, y1, x2, y2 = n["box"]
        if not (row or n["click"]) or not n["enabled"] or n["cls"] in ("ListView", "GridView", "ScrollView") or x2 <= x1 or y2 <= y1 or y1 < 50: continue
        x, y = (x1 + x2) // 2, (y1 + y2) // 2
        if phone_ops.forbidden(t, x, y, act): continue
        words = "|".join(w for m in phone_ops.target_group(t, x, y) for w in (m["text"], m["desc"], m["id"]) if w)
        out.append(("%s/%s/%s" % (title, words[:80], "" if words else "%d,%d" % (x, y)), x, y))
    return out

def walk(ph, name, start, pkg, budget, rnd, root, steps):
    seen, stuck, found = set(), 0, 0
    def log(s): steps.append("%s [%s] %s" % (time.strftime("%H:%M:%S"), name, s)); open(os.path.join(root, "steps.txt"), "a").write(steps[-1] + "\n")
    def check():
        nonlocal found
        hits, lc = ph.check()
        if not hits: return False
        d = ph.save_finding(root, hits, lc, steps)
        log("FINDING %s: %s" % (os.path.basename(d) if d else "(known)", hits[0][:200])); found += bool(d)
        return True
    log("start")
    if "Error" in ph.sh(start): log("no such activity"); return None
    time.sleep(2)
    for step in range(budget):
        if check():
            ph.sh("input keyevent 4"); ph.sh(start); time.sleep(2)
        ph.a_ui()
        if not ph.tree:
            stuck += 1; log("no dump")
            if stuck > 2: break
            ph.run("back"); continue
        if any(re.search(r"has stopped|isn't responding", n["text"]) for n in ph.tree):
            ok = [n for n in ph.tree if n["cls"] == "Button" and n["text"] == "OK"]
            if ok: x1, y1, x2, y2 = ok[0]["box"]; ph.sh("input tap %d %d" % ((x1 + x2) // 2, (y1 + y2) // 2))
            else: ph.run("back")
            log("closed a crash dialog"); continue
        cur, act = ph.tree[0]["pkg"], ph.activity()
        if cur not in (pkg, "android"):
            log("left to %s: start again" % cur); ph.sh(start); time.sleep(2); stuck += 1
            if stuck > 4: break
            continue
        if any(n["cls"] == "EditText" and n["focused"] and not n["pw"] for n in ph.tree) and rnd.random() < 0.3 and pkg != "com.android.email":
            log(ph.run("type", {"text": "abc"})); ph.run("back"); continue
        new = [c for c in candidates(ph, act) if c[0] not in seen]
        if new and rnd.random() > 0.08:
            key, x, y = rnd.choice(new); seen.add(key); log("tap %s @%d,%d: %s" % (key[:90], x, y, ph.run("tap", {"x": x, "y": y})[:80]))
        elif rnd.random() < 0.5 and any(n["cls"] in ("ListView", "ScrollView", "GridView") for n in ph.tree):
            log(ph.run("swipe", {"x1": 360, "y1": 900, "x2": 360, "y2": 300}))
        else:
            log(ph.run("back"))
        time.sleep(0.5)
    check()
    return found

def main():
    ap = argparse.ArgumentParser(description=__doc__); ap.add_argument("--serial", required=True); ap.add_argument("--steps", type=int, default=14)
    ap.add_argument("--seed", type=int, default=1); ap.add_argument("--only", default=""); ap.add_argument("--out")
    a = ap.parse_args(); rnd = random.Random(a.seed)
    ph = phone_ops.Phone(a.serial, play=True)
    root = a.out or os.path.join(phone_ops.R, "artifacts/logs/play", "walk-" + time.strftime("%Y%m%d-%H%M%S")); os.makedirs(root, exist_ok=True)
    targets = [("settings:" + s.replace("Settings$", "").replace("Activity", ""), "am start -S -n 'com.android.settings/.%s'" % s, "com.android.settings") for s in SETTINGS]
    for p, comps in sorted(ph.main_activities().items()):
        if phone_ops.PKG_RE.match(p) and p != "com.android.settings":
            targets.append((p, "am start -a android.intent.action.MAIN -c android.intent.category.LAUNCHER -f 0x10008000 -n '%s'" % comps[0], p))
    ph.sh("input keyevent 224; input keyevent 82; input keyevent 3"); ph.check()
    steps, total, done, skipped = [], 0, 0, []
    for name, start, pkg in targets:
        if a.only and not re.search(a.only, name): continue
        n = walk(ph, name, start, pkg, a.steps, rnd, root, steps)
        ph.sh("input keyevent 3")
        if n is None: skipped.append(name)
        else: done += 1; total += n
        print("%-50s %s" % (name, "-" if n is None else "%d new finding(s)" % n), flush=True)
    print("%d targets walked, %d without a launcher or activity, %d findings -> %s" % (done, len(skipped), total, root))

if __name__ == "__main__": main()
