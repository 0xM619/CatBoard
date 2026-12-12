#!/bin/zsh -f
set -euo pipefail
[[ $# == 1 || $# == 2 ]] || { echo "Usage: $0 [previous.app] candidate.app" >&2; exit 2; }
identity=$("${0:A:h}/local-identity.sh")
rule="identifier \"local.catboard.CatBoard\" and certificate leaf = H\"${identity:l}\""
for app in "$@"; do
  codesign --verify --strict -R="$rule" "$app"
  actual=$(codesign -d -r- "$app" 2>&1 | sed -n 's/^designated => //p')
  plist="$app/Contents/Library/LaunchDaemons/local.catboard.Capture.plist"
  [[ "$actual" == "$rule" &&
     $(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist") == local.catboard.CatBoard &&
     $(plutil -extract Label raw "$plist") == local.catboard.Capture &&
     $(plutil -extract BundleProgram raw "$plist") == Contents/MacOS/CatBoard ]] || {
    echo "Local signing rule, bundle or helper changed. Refusing replacement." >&2
    exit 1
  }
done
if [[ $# == 2 ]]; then
  old=$(plutil -extract CFBundleVersion raw "$1/Contents/Info.plist")
  new=$(plutil -extract CFBundleVersion raw "$2/Contents/Info.plist")
  [[ "$old" == <-> && "$new" == <-> && "$new" -ge "$old" ]] || {
    echo "Refusing a local build downgrade." >&2; exit 1
  }
fi
