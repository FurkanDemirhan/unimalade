#!/bin/bash
# Build a scrubbed, re-authored clone of the umbrella repo for publication.
# Usage: publish/export-umbrella.sh OUT_DIR REPLACE_FILE
#   REPLACE_FILE (kept OUTSIDE the repo) lines: SECRET==>PLACEHOLDER  (device IMEI, serial, ...)
# Needs git-filter-repo (pip install git-filter-repo in a venv). Working tree is never touched.
set -euo pipefail
out=$1; rep=$2
. artifacts/private.env   # P_SERIAL, P_USER, P_MAIL_RE: private values, git-ignored; without the file nothing is published
mm=$(mktemp); trap 'rm -f "$mm"' EXIT
echo "Furkan Demirhan <$P_MAIL> <$(git log -1 --format=%ae)>" > "$mm"
rm -rf "$out"; git clone -q --no-local "$(git rev-parse --show-toplevel)" "$out"
cd "$out" && git-filter-repo --force --replace-text "$rep" --mailmap "$mm"
git log --all --format=%ae | sort -u
