#!/usr/bin/env python3
"""Files of one ci.android.com build (Google's GKI kernels and their virtio modules), unmodified, into
artifacts/scratch/a64/gki/<build>/<target>/; size and sha256 of each appended to gki/SHA256.tsv.
usage: fetch.py BUILD TARGET FILE..."""
import hashlib, json, os, re, shutil, sys, urllib.request

GKI = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))) + "/artifacts/scratch/a64/gki"
bid, target = sys.argv[1], sys.argv[2]
os.makedirs("%s/%s/%s" % (GKI, bid, target), exist_ok=True)
for name in sys.argv[3:]:
    out = "%s/%s/%s/%s" % (GKI, bid, target, os.path.basename(name))
    if os.path.exists(out):
        continue
    page = "https://ci.android.com/builds/submitted/%s/%s/latest/%s" % (bid, target, name)
    try:
        html = urllib.request.urlopen(page, timeout=60).read().decode()
        v = json.loads(re.search(r"var JSVariables = (\{.*?\});\s*\n", html).group(1))
        with urllib.request.urlopen(v["artifactUrl"], timeout=600) as r, open(out + ".part", "wb") as f:
            shutil.copyfileobj(r, f)
    except Exception as e:      # an artifact that does not exist has no artifactUrl or answers 404
        print("MISSING", bid, target, name, type(e).__name__, str(e)[:80])
        continue
    os.rename(out + ".part", out)
    h = hashlib.sha256()
    with open(out, "rb") as f:
        for b in iter(lambda: f.read(1 << 20), b""):
            h.update(b)
    line = "%s\t%s\t%s\t%d\t%s\t%s\n" % (bid, target, name, os.path.getsize(out), h.hexdigest(), page)
    open(GKI + "/SHA256.tsv", "a").write(line)
    print(line, end="")
