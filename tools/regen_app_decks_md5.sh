#!/bin/bash
# Regenerate one path's lines of app_decks.md5 — the list of decks the APPS ship, which is the only thing this repo
# may serve.
#
# ONE update path: regenerate from the iOS release branch that ships the decks, commit it in the same PR as the deck
# change here, and the deck-parity check verifies the PR against it.
# (Android's bundled decks are held byte-identical to iOS by the apps' own md5 parity test.)
#
#   usage:  tools/regen_app_decks_md5.sh <path-to-forbidden-ios-checkout> <ref> [topics7|topics8]
#   e.g.    tools/regen_app_decks_md5.sh ../ios origin/release/2.9.0            # the root (apps up to 2.13.0)
#           tools/regen_app_decks_md5.sh ../ios origin/release/2.14.0 topics7    # the apps that ship Geography
#           tools/regen_app_decks_md5.sh ../ios v2.16.0-90 topics8               # the apps that ship seasonal topics
#
# Without a third argument it rewrites the ROOT lines (and the legacy game_data.json alias) and refuses a deck with a
# topic outside the six older ones: older apps read the root (contract topic_rotation.md section 8). With `topics7`
# it rewrites only the `topics7/` lines and refuses a topic outside the seven (section 8b: 2.14/2.15 would show a
# seasonal topic all year). With `topics8` it rewrites only the `topics8/` lines, any topic. Lines of the other paths
# are kept as they are. Writes app_decks.md5 only.
case "${1:-}" in -h|--help) sed -n '2,/^[^#]/{/^#/s/^# \{0,1\}//p;}' "$0"; exit 0 ;; esac
set -euo pipefail
IOS="${1:?path to the forbidden-ios checkout}"; REF="${2:?git ref of the shipping release, e.g. origin/release/2.9.0}"
PATHNAME="${3:-}"
case "$PATHNAME" in ""|topics7|topics8) ;; *) echo "unknown path '$PATHNAME' (root, topics7 or topics8)" >&2; exit 2 ;; esac
PRE="${PATHNAME:+$PATHNAME/}"
DIR="Taboo/Resources/Data"
SHA=$(git -C "$IOS" rev-parse --short "$REF^{commit}")
OUT="$(cd "$(dirname "$0")/.." && pwd)/app_decks.md5"
files=$(git -C "$IOS" ls-tree --name-only "$REF" "$DIR/" | sed "s#^$DIR/##" | grep -E '^game_data_[a-z]+\.json$')
[ -n "$files" ] || { echo "no game_data_*.json under $DIR at $REF" >&2; exit 1; }
md5of() { git -C "$IOS" show "$REF:$DIR/$1" | python3 -c 'import hashlib,sys;print(hashlib.md5(sys.stdin.buffer.read()).hexdigest())'; }
if [ "$PATHNAME" != topics8 ]; then
  for f in $files; do
    git -C "$IOS" show "$REF:$DIR/$f" | python3 -c '
import json,sys
f,path=sys.argv[1],sys.argv[2]
old={"cultural","sports","movies_tv","food_drink","science","history"}
allowed=old if path=="root" else old|{"geography"}
extra=sorted({t.get("topic") for t in json.load(sys.stdin).get("data",[])}-allowed)
hint="topics7" if path=="root" else "topics8"
if extra: sys.exit(f"{f}: carries {extra}; {path} serves only {len(allowed)} topics (use: ... {hint})")
' "$f" "${PATHNAME:-root}"
  done
fi
tmp=$(mktemp)
{
  echo "# App-bundled decks. Do not edit by hand: tools/regen_app_decks_md5.sh writes each path's lines."
  echo "# game_data.json is the legacy (v2.0.0) alias of the English deck. topics7/ = apps that ship Geography."
  echo "# topics8/ = apps that ship seasonal topics (iOS 2.16.0+)."
  # every path in a fixed order: the one being regenerated fresh, the others kept (lines and source note)
  for p in root topics7 topics8; do
    if [ "$p" = "${PATHNAME:-root}" ]; then
      echo "# $p: from forbidden-ios $REF @ $SHA ($DIR)"
      for f in $files; do
        printf '%s  %s\n' "$(md5of "$f")" "$PRE$f"
      done
      [ -z "$PRE" ] && printf '%s  %s\n' "$(md5of game_data_en.json)" "game_data.json"
    elif [ -f "$OUT" ]; then
      grep -E "^# $p: " "$OUT" || true
      grep -vE '^#' "$OUT" | awk -v p="$p" 'NF==2 { n=split($2, a, "/"); q=(n==1 ? "root" : a[1]); if (q==p) print }'
    fi
  done
  true
} > "$tmp"
mv "$tmp" "$OUT"
echo "wrote $OUT ($(grep -vc '^#' "$OUT") decks; ${PATHNAME:-root} from $REF @ $SHA)"
