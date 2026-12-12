#!/bin/zsh
# Check both directions, as required for sharing macOS privacy grants.
set -euo pipefail
[[ $# == 1 || $# == 2 ]] || { echo "Usage: $0 [previous.app] candidate.app" >&2; exit 2; }
for app in "$@"; do
  codesign --verify --strict -R='identifier "local.catboard.CatBoard" and anchor apple generic and certificate 1[field.1.2.840.113635.100.6.2.6] exists and certificate leaf[field.1.2.840.113635.100.6.1.13] exists' "$app"
  plist="$app/Contents/Library/LaunchDaemons/local.catboard.Capture.plist"
  [[ $(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist") == local.catboard.CatBoard &&
     $(plutil -extract Label raw "$plist") == local.catboard.Capture &&
     $(plutil -extract BundleProgram raw "$plist") == Contents/MacOS/CatBoard ]] || {
    echo "Unexpected release bundle or helper identity in $app" >&2
    exit 1
  }
done
if [[ $# == 1 ]]; then exit 0; fi
team() { codesign -dv "$1" 2>&1 | sed -n 's/^TeamIdentifier=//p'; }
priorTeam=$(team "$1")
[[ -n "$priorTeam" && "$priorTeam" != "not set" && "$priorTeam" == "$(team "$2")" ]] || {
  echo "Developer ID team changed or unavailable." >&2
  exit 1
}
priorBuild=$(plutil -extract CFBundleVersion raw "$1/Contents/Info.plist")
nextBuild=$(plutil -extract CFBundleVersion raw "$2/Contents/Info.plist")
[[ "$priorBuild" == <-> && "$nextBuild" == <-> && "$nextBuild" -gt "$priorBuild" ]] || {
  echo "Increase the integer CFBundleVersion before shipping an update." >&2
  exit 1
}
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
