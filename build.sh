#!/bin/zsh
set -euo pipefail
case "${1:-}" in
  --local) output=dist/local ;;
  --first-release) output=dist/release ;;
  --update)
    [[ $# == 2 && -d "$2" ]] || { echo "Supply the previous release .app" >&2; exit 2; }
    previous="${2:A}"
    output=dist/release ;;
  *) echo "Usage: ./build.sh --local | --first-release | --update previous.app" >&2; exit 2 ;;
esac
cd "${0:A:h}"
identity="${CATBOARD_SIGN_IDENTITY:--}"
if [[ "$1" != --local && "$identity" == - ]]; then
  echo "Release blocked. Set CATBOARD_SIGN_IDENTITY to a Developer ID Application certificate." >&2
  exit 1
fi
if [[ "$1" == --update && "$previous" == "${PWD}/$output/CatBoard.app" ]]; then
  echo "Archive the previous release outside the output directory before building." >&2
  exit 1
fi
swift build -c release --cache-path .build/spm
stage=$(mktemp -d .build/package.XXXXXX)
app="$stage/CatBoard.app"
mkdir -p "$app/Contents/MacOS"
mkdir -p .build/CatBoard.iconset "$app/Contents/Resources"
swiftc -module-cache-path .build/cache Sources/CatBoard/Cat.swift Tools/Icon.swift -o .build/icon
.build/icon
iconutil -c icns .build/CatBoard.iconset -o "$app/Contents/Resources/CatBoard.icns"
cp Info.plist "$app/Contents/"
cp .build/release/CatBoard "$app/Contents/MacOS/"
mkdir -p "$app/Contents/Library/LaunchDaemons"
cp local.catboard.Capture.plist "$app/Contents/Library/LaunchDaemons/"
codesign --options runtime --force --sign "$identity" "$app"
codesign --verify --strict --verbose "$app"

if [[ "$1" != --local ]]; then
  codesign --verify --strict -R='identifier "local.catboard.CatBoard" and anchor apple generic and certificate 1[field.1.2.840.113635.100.6.2.6] exists and certificate leaf[field.1.2.840.113635.100.6.1.13] exists' "$app"
  if [[ "$1" == --update ]]; then
    Tools/check-update.sh "$previous" "$app"
  fi
fi
mkdir -p "$output"
if [[ -e "$output/CatBoard.app" ]]; then
  mv "$output/CatBoard.app" "$stage/previous.app"
fi
mv "$app" "$output/CatBoard.app"
echo "Built $output/CatBoard.app"
