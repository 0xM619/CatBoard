#!/bin/zsh
# Check both directions, as required for sharing macOS privacy grants.
set -euo pipefail
[[ $# == 2 ]] || { echo "Usage: $0 previous.app candidate.app" >&2; exit 2; }
requirement() {
  local rule
  rule=$(codesign -d -r- "$1" 2>&1 | sed -nE 's/^(# )?designated => //p')
  [[ -n "$rule" ]] || { echo "Missing designated requirement for $1" >&2; exit 1; }
  print -r -- "$rule"
}
old=$(requirement "$1")
new=$(requirement "$2")
if ! codesign --verify --strict -R="$old" "$2" ||
   ! codesign --verify --strict -R="$new" "$1"; then
  echo "Incompatible signing identities. This update may invalidate macOS privacy grants." >&2
  exit 1
fi
echo "Both builds satisfy each other's designated requirements."
