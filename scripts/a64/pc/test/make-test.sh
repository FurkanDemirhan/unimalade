#!/bin/sh
# Host script: sound.jar (Sound.java, Net.java) and music.wav (a scale, 22050 Hz mono) -> artifacts/scratch/x64/pc/test/
R=$(cd "$(dirname "$0")/../../../.." && pwd); O=$R/artifacts/scratch/x64/pc/test; mkdir -p "$O"
python3 -I - "$O/music.wav" <<'PY'
import math, struct, sys, wave
w = wave.open(sys.argv[1], "wb"); w.setnchannels(1); w.setsampwidth(2); w.setframerate(22050)
for hz in (262, 330, 392, 523, 392, 330, 262):
    w.writeframes(b"".join(struct.pack("<h", int(12000 * math.sin(2 * math.pi * hz * i / 22050))) for i in range(6615)))
PY
exec docker run --rm --platform linux/amd64 --ulimit core=0 --network none -v ${OUT32:-jbr-out-art}:/o:ro -v "$R:/w:ro" -v "$O:/t" jbr-builder sh -ec '
  mkdir /tmp/c; J=/o/target/common/obj/JAVA_LIBRARIES
  javac -nowarn -source 1.7 -target 1.7 -bootclasspath $J/core_intermediates/classes.jar -classpath $J/framework_intermediates/classes.jar -d /tmp/c /w/scripts/a64/pc/test/Sound.java /w/scripts/a64/pc/test/Net.java
  /o/host/linux-x86/bin/dx --dex --output=/t/sound.jar /tmp/c; ls -l /t'
