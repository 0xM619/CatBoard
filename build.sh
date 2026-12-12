#!/bin/zsh
set -euo pipefail
case "${1:-}" in
  --local) output=dist/local ;;
  --development) output=dist/development-$(plutil -extract CFBundleShortVersionString raw "${0:A:h}/Info.plist" | cut -d. -f1-2) ;;
  --first-release) output=dist/release ;;
  --update)
    [[ $# == 2 && -d "$2" ]] || { echo "Supply the previous release .app" >&2; exit 2; }
    previous="${2:A}"
    output=dist/release ;;
  *) echo "Usage: ./build.sh --local | --development | --first-release | --update previous.app" >&2; exit 2 ;;
esac
cd "${0:A:h}"
identity="${CATBOARD_SIGN_IDENTITY:--}"
release=true
swiftFlags=()
if [[ "$1" == --local || "$1" == --development ]]; then release=false; fi
if [[ "$1" == --development ]]; then swiftFlags=(-Xswiftc -DCATBOARD_DEVELOPMENT); fi
signFlags=()
if [[ "$release" == true ]]; then
  if [[ "$identity" == - ]]; then
    echo "Release blocked. Set CATBOARD_SIGN_IDENTITY to a Developer ID Application certificate." >&2
    exit 1
  fi
  if [[ -e "$output/CatBoard.app" || -L "$output/CatBoard.app" ]]; then
    echo "Archive the existing release outside the output directory before building." >&2
    exit 1
  fi
  if [[ "$1" == --update ]]; then Tools/check-update.sh "$previous"; fi
  signFlags=(--timestamp)
fi
swift build -c release --cache-path .build/spm "${swiftFlags[@]}"
stage=$(mktemp -d .build/package.XXXXXX)
app="$stage/CatBoard.app"
trap 'if [[ -d "$stage/CatBoard.app" ]]; then /usr/bin/trash "$stage/CatBoard.app"; fi' EXIT
mkdir -p "$app/Contents/MacOS"
mkdir -p .build/CatBoard.iconset "$app/Contents/Resources"
swiftc -module-cache-path .build/cache Sources/CatBoard/Cat.swift Tools/Icon.swift -o .build/icon
.build/icon
iconutil -c icns .build/CatBoard.iconset -o "$app/Contents/Resources/CatBoard.icns"
cp Info.plist "$app/Contents/"
cp .build/release/CatBoard "$app/Contents/MacOS/"
mkdir -p "$app/Contents/Library/LaunchDaemons"
if [[ "$1" == --development ]]; then
  plutil -replace CFBundleIdentifier -string local.catboard.dev06.CatBoard "$app/Contents/Info.plist"
  sed 's/local.catboard.Capture/local.catboard.dev06.Capture/g' local.catboard.Capture.plist > "$app/Contents/Library/LaunchDaemons/local.catboard.dev06.Capture.plist"
  plutil -lint "$app/Contents/Library/LaunchDaemons/local.catboard.dev06.Capture.plist"
else
  cp local.catboard.Capture.plist "$app/Contents/Library/LaunchDaemons/"
fi
codesign --options runtime "${signFlags[@]}" --force --sign "$identity" "$app"
codesign --verify --strict --verbose "$app"

if [[ "$release" == true ]]; then
  if [[ "$1" == --update ]]; then
    Tools/check-update.sh "$previous" "$app"
  else
    Tools/check-update.sh "$app"
  fi
  # Packaging for distribution must never switch the live development install.
  mkdir -p "$output"
  mv -n "$app" "$output/CatBoard.app"
  [[ ! -e "$app" ]] || exit 1
  rmdir "$stage"
  echo "Built $output/CatBoard.app for notarization."
  exit 0
fi
if [[ "$1" == --development && "${CATBOARD_STAGE_ONLY:-0}" == 1 ]]; then
  trap - EXIT
  echo "Validated. After removing the previous helper and quitting, run:"
  echo "zsh Tools/publish-build.sh $app $output"
else
  zsh Tools/publish-build.sh "$app" "$output"
fi
