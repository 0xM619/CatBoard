#!/bin/zsh
# Only handle signed packages in this checkout's build output.
set -euo pipefail
autoload -Uz is-at-least
cd "${0:A:h:h}"
candidate=${1:A}
output=${2:A}
link=/Applications/CatBoard.app
[[ "$candidate" == "$PWD"/.build/package.*/CatBoard.app && "$output" == "$PWD"/dist/development-* ]] || exit 2
codesign --verify --strict "$candidate"
version() { plutil -extract CFBundleShortVersionString raw "$1/Contents/Info.plist"; }
next=$(version "$candidate")
target="$output/CatBoard.app"
mkdir -p "$output"
old=()
for bundle in "$PWD"/dist/{development,development-*}/CatBoard.app(N) "$target"(N); do
  [[ -d "$bundle" && ! -L "$bundle" && "${bundle:A}" == "$bundle" ]] || exit 2
  id=$(plutil -extract CFBundleIdentifier raw "$bundle/Contents/Info.plist")
  [[ "$id" == local.catboard.CatBoard || "$id" == local.catboard.dev*.CatBoard ]] || exit 2
  prior=$(version "$bundle")
  if ! is-at-least "$prior" "$next"; then
    [[ "$bundle" != "$target" ]] || { echo "Refusing to downgrade $target" >&2; exit 1; }
    continue
  fi
  if [[ "$bundle" != "$target" && "$prior" == "$next" ]]; then continue; fi
  for plist in "$bundle"/Contents/Library/LaunchDaemons/*.plist(N); do
    label=$(plutil -extract Label raw "$plist")
    if launchctl print "system/$label" >/dev/null 2>&1; then
      echo "Remove the active $label helper in CatBoard Settings before switching builds." >&2
      exit 1
    fi
  done
  old+=("$bundle")
done
old=("${(@u)old}")
if (( ${#old} )) && pgrep -x CatBoard >/dev/null; then
  echo "Quit CatBoard before switching builds." >&2
  exit 1
fi
# Keep the existing package available until the new one is in place.
backup="${candidate:h}/previous.app"
if [[ -e "$target" ]]; then mv "$target" "$backup"; fi
if ! mv "$candidate" "$target"; then
  if [[ -d "$backup" ]]; then mv "$backup" "$target"; fi
  exit 1
fi
for bundle in "${old[@]}"; do
  if [[ "$bundle" == "$target" ]]; then
    /usr/bin/trash "$backup"
    continue
  fi
  if [[ -L "$link" && "$(readlink "$link")" == "$bundle" ]]; then
    ln -s "$target" "$link.next.$$"
    mv -fh "$link.next.$$" "$link"
  fi
  /usr/bin/trash "$bundle"
done
rmdir "${candidate:h}"
echo "Built $target"
