#!/bin/sh
# Host script: run one step of the graphics build in jbr-a64-gfx. Work tree = directory gfx/ of volume jbr-a64 (own, mounted as /work).
# usage: scripts/a64/gfx/run.sh STEP.sh [args]     J=jobs (4)
# image: docker build -t jbr-a64-gfx -f scripts/a64/gfx/Dockerfile scripts/a64/gfx
R=$(cd "$(dirname "$0")/../../.." && pwd); S=$1; shift
docker run --rm --name jbr-a64-gfx-peek-mk --ulimit core=0 -v jbr-a64:/v alpine mkdir -p /v/gfx || exit 1
exec docker run --rm --name "jbr-a64-gfx-${S%.sh}" --platform linux/arm64 --ulimit core=0 --cpus ${J:-4} -e J="${J:-4}" -e ARCH="${ARCH:-arm64}" \
  --mount type=volume,src=jbr-a64,dst=/work,volume-subpath=gfx -v "$R:/w:ro" -v "$R/artifacts/scratch/a64/gfx:/o" jbr-a64-gfx \
  sh /w/scripts/a64/gfx/$S "$@"
