#!/bin/bash
# Make a GitHub release like v2026.12.09: patches tarball (patches + overlay + kernel-patches), aosp-art.diff.xz, the two manifests.
#   usage: RELNOTE_IMAGE=r170 GH_TOKEN=<token> publish/make-release.sh [--dry-run]   (text: publish/release-notes.md, @SHA@ = commit)     run publish/update-github.sh first (the tag points at main)
#   TAGX=-r174: added to the tag, for a second release on one day
#   BIN=dir: also uploads the files of that folder as they are (installer zip, recovery tar), with a SHA256SUMS over all assets
# Everything is scrubbed like update-github.sh (serial, local user, e-mail). No blobs. Token only in curl headers.
set -euo pipefail
cd "$(dirname "$0")/.."
. artifacts/private.env   # P_SERIAL, P_USER, P_MAIL_RE: private values, git-ignored; without the file nothing is published
OWNER=FurkanDemirhan; REPO=unimalade; D=${DAY:-$(date +%Y-%m-%d)}; TAG="v${D//-/.}${TAGX:-}"; DRY=0; [ "${1:-}" = "--dry-run" ] && DRY=1
NAME="Unimalade $D (${RELNOTE_IMAGE:?set RELNOTE_IMAGE, for example r170}$([ -n "${BIN:-}" ] && echo ", with installer" || echo " sources"))"
W=$(mktemp -d /private/tmp/jbr-release.XXXXXX)
SHA=$(git rev-parse HEAD); mkdir "$W/src"; git archive "$SHA" | tar -x -C "$W/src"
scrub() { perl -pi -e 's/\Q$ENV{P_SERIAL}\E/<DEVICE_SERIAL>/g; s/\Q$ENV{P_USER}\E/user/g; s/$ENV{P_MAIL_RE}/noreply\@users.noreply.github.com/gi' "$@"; }
{ find "$W/src" -type f -size -80000k -print0 | xargs -0 grep -IliE "$P_SERIAL|$P_USER|$P_MAIL_RE" 2>/dev/null || true; } | while read -r f; do scrub "$f"; done
A="$W/assets"; mkdir "$A"
tar -czf "$A/jbr-patches-$D.tar.gz" -C "$W/src" patches overlay kernel-patches
cp "$W/src/publish/manifests/default.xml" "$A/jbr-default-manifest.xml"; cp "$W/src/publish/local_manifests/jbr.xml" "$A/jbr-local-manifest.xml"
xz -dc publish/art/aosp-art.diff.xz > "$W/art.diff"; scrub "$W/art.diff"; xz -9 -T4 -c "$W/art.diff" > "$A/aosp-art.diff.xz"
bad=0
for pat in "$P_SERIAL_PART" "$P_USER" "$P_MAIL_RE" 'gh[pousr]_[A-Za-z0-9]{30}' 'github_pat_' 'BEGIN (RSA|OPENSSH|EC|DSA) PRIVATE'; do
  i=; case $pat in "$P_SERIAL_PART"|"$P_USER"|"$P_MAIL_RE") i=i;; esac   # private values in any case, token formats as they are
  n=$({ tar -xzOf "$A/jbr-patches-$D.tar.gz" | grep -a${i}Ec "$pat" || true; }); m=$({ grep -a${i}Ec "$pat" "$W/art.diff" || true; })
  echo "   ${pat:0:3}...${#pat}: tarball $n, diff $m"; [ "$n" != 0 ] || [ "$m" != 0 ] && bad=1
done
if [ -n "${BIN:-}" ]; then cp "$BIN"/* "$A/"; fi
(cd "$A" && shasum -a 256 * > /tmp/jbr-sums && mv /tmp/jbr-sums SHA256SUMS)
ls -l "$A" | awk 'NR>1 {printf "   %-34s %.1f MB\n", $9, $5/1048576}'
[ $bad = 0 ] || { echo "STOP: secret-like text in the assets"; exit 3; }
BODY=$(sed "s/@SHA@/${SHA:0:7}/" publish/release-notes.md)
if [ $DRY = 1 ]; then echo "dry run done (nothing published): tag $TAG, name '$NAME'"; echo "$BODY"; exit 0; fi
: "${GH_TOKEN:?set GH_TOKEN}"
api() { curl -sS -H "Authorization: Bearer $GH_TOKEN" -H "Accept: application/vnd.github+json" "$@"; }
if api "https://api.github.com/repos/$OWNER/$REPO/releases/tags/$TAG" | grep -q '"id"'; then echo "release $TAG already exists"; exit 4; fi
JSON=$(python3 -c "import json,sys; print(json.dumps({'tag_name':sys.argv[1],'target_commitish':'main','name':sys.argv[2],'body':sys.argv[3],'draft':False,'prerelease':False}))" "$TAG" "$NAME" "$BODY")
REL=$(api -X POST "https://api.github.com/repos/$OWNER/$REPO/releases" -d "$JSON")
ID=$(printf '%s' "$REL" | python3 -c "import sys,json; print(json.load(sys.stdin)['id'])")
echo "created release $TAG (id $ID)"
for f in "$A"/*; do
  api -X POST -H "Content-Type: application/octet-stream" -T "$f" "https://uploads.github.com/repos/$OWNER/$REPO/releases/$ID/assets?name=$(basename "$f")" | python3 -c "import sys,json; d=json.load(sys.stdin); print('   uploaded', d.get('name'), d.get('size'))"
done
echo "done: https://github.com/$OWNER/$REPO/releases/tag/$TAG"
