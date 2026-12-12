#!/bin/zsh -f
# Exercise the installer against a disposable directory, never /Applications.
set -euo pipefail
cd "${0:A:h:h}"
Tools/check-local.sh dist/local/CatBoard.app
root=$(mktemp -d "$PWD/.build/install-test.XXXXXX")
trap '/usr/bin/trash "$root"' EXIT
mkdir -p "$root/Applications" "$root/dist/local" "$root/Tools"
cp Tools/{check-local,local-identity}.sh "$root/Tools/"
sed -e 's|/Applications/|$PWD/Applications/|g' -e 's/^if pgrep .*; then$/if false; then/' install.sh > "$root/install.sh"
if grep -qE '(^|[= ])/Applications/' "$root/install.sh"; then exit 1; fi
ditto dist/local/CatBoard.app "$root/dist/local/CatBoard.app"
cd "$root"
app=dist/local/CatBoard.app
live=Applications/CatBoard.app
zsh install.sh --prepared
plutil -replace CFBundleVersion -string 99999 "$app/Contents/Info.plist"
if zsh install.sh --prepared; then exit 1; fi
Tools/check-local.sh "$live"
codesign --force --sign "$(Tools/local-identity.sh)" --timestamp=none --preserve-metadata=identifier,requirements,flags "$app"
Tools/check-local.sh "$live" "$app"
if Tools/check-local.sh "$app" "$live"; then exit 1; fi
zsh install.sh --prepared
[[ $(plutil -extract CFBundleVersion raw "$live/Contents/Info.plist") == 99999 ]] || exit 1
codesign --force --sign - "$app"
if zsh install.sh --prepared; then exit 1; fi
Tools/check-local.sh "$live"
echo "Local install, update, tamper, downgrade and signer checks passed."
