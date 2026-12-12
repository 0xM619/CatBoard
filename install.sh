#!/bin/zsh -f
# Build from reviewed source as the login user. Never run as root.
set -euo pipefail
cd "${0:A:h}"
[[ $EUID != 0 ]] || { echo "Run without sudo." >&2; exit 1; }
target=/Applications/CatBoard.app
app="$PWD/dist/local/CatBoard.app"
case "${1:-}" in
  --prepare|'') ./Tools/local-identity.sh --create >/dev/null; ./build.sh --local ;;
  --prepared|--migrate) ;;
  *) echo "Usage: ./install.sh [--prepare | --prepared | --migrate]" >&2; exit 2 ;;
esac
[[ -d "$app" && "${app:A}" == "$app" ]] || { echo "Run ./install.sh --prepare first." >&2; exit 1; }
Tools/check-local.sh "$app"
if [[ ${1:-} == --prepare ]]; then
  echo "Package verified. No changes to Applications."
  exit 0
fi
previous=""
if [[ -L "$target" ]]; then
  previous="${target:A}"
  [[ ${1:-} == --migrate && "$previous" == "$PWD"/dist/development-*/CatBoard.app &&
     $(plutil -extract CFBundleIdentifier raw "$previous/Contents/Info.plist") == local.catboard.dev*.CatBoard ]] || {
    echo "Refusing to replace a link. For a development install from this checkout see README." >&2; exit 1
  }
  codesign --verify --strict "$previous"
  for plist in "$previous"/Contents/Library/LaunchDaemons/*.plist; do
    if launchctl print "system/$(plutil -extract Label raw "$plist")" >/dev/null 2>&1; then
      echo "Use Settings → Remove helper and quit in the development app first." >&2; exit 1
    fi
  done
elif [[ -e "$target" ]]; then
  Tools/check-local.sh "$target" "$app"
fi
if pgrep -x CatBoard >/dev/null || launchctl print system/local.catboard.Capture >/dev/null 2>&1; then
  echo "Use Settings → Remove helper and quit before installing." >&2; exit 1
fi
work=$(mktemp -d /Applications/.CatBoard.XXXXXXXX)
trap 'if [[ -d "$work/new.app" ]]; then /usr/bin/trash "$work/new.app"; fi; rmdir "$work" 2>/dev/null || true' EXIT
ditto "$app" "$work/new.app"
Tools/check-local.sh "$work/new.app"
if [[ -e "$target" ]]; then mv "$target" "$work/previous.app"; fi
if ! mv "$work/new.app" "$target" || ! Tools/check-local.sh "$target"; then
  if [[ -e "$target" ]]; then mv "$target" "$work/new.app"; fi
  if [[ -e "$work/previous.app" ]]; then mv "$work/previous.app" "$target"; fi
  echo "Installation failed. Check $target." >&2
  exit 1
fi
if [[ -n "$previous" ]]; then
  unlink "$work/previous.app"
  /usr/bin/trash "$previous"
elif [[ -d "$work/previous.app" ]]; then
  /usr/bin/trash "$work/previous.app"
fi
echo "Installed $target. Open it from Applications and run the safety test."
