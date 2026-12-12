#!/bin/zsh -f
# Only the public fingerprint persists outside Keychain.
set -euo pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
umask 077
name="CatBoard Local Signing"
dir="$HOME/Library/Application Support/CatBoard"
pin="$dir/local-signing.sha1"
keychain="$HOME/Library/Keychains/login.keychain-db"
[[ $EUID != 0 && -f "$keychain" ]] || { echo "Run as your Mac login user with a login keychain." >&2; exit 1; }
if [[ ! -f "$pin" ]]; then
  [[ ${1:-} == --create ]] || { echo "Run ./Tools/local-identity.sh --create once before building." >&2; exit 1; }
  if security find-certificate -c "$name" "$keychain" >/dev/null 2>&1; then
    echo "Existing CatBoard certificate without a saved fingerprint. See README before restoring the pin." >&2
    exit 1
  fi
  mkdir -p "$dir"
  temp=$(mktemp -d "${TMPDIR:-/tmp}/CatBoard.XXXXXXXX")
  trap 'rm -f "$temp/key" "$temp/cert" "$temp/config" "$temp/identity.pem"; rmdir "$temp"' EXIT
  cat > "$temp/config" <<CONFIG
[req]
prompt = no
distinguished_name = subject
x509_extensions = extensions
[subject]
CN = $name
[extensions]
basicConstraints = critical,CA:FALSE
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
CONFIG
  openssl req -newkey rsa:3072 -sha256 -nodes -x509 -days 3650 -config "$temp/config" \
    -keyout "$temp/key" -out "$temp/cert" >&2
  fingerprint=$(openssl x509 -in "$temp/cert" -noout -fingerprint -sha1 | cut -d= -f2 | tr -d :)
  [[ "$fingerprint" =~ '^[0-9A-F]{40}$' ]] || exit 1
  cat "$temp/key" "$temp/cert" > "$temp/identity.pem"
  security import "$temp/identity.pem" -k "$keychain" -f pemseq -x -T /usr/bin/codesign >&2
  print -r -- "$fingerprint" > "$pin"
fi
fingerprint=$(cat "$pin")
[[ "$fingerprint" =~ '^[0-9A-F]{40}$' ]] || { echo "Invalid CatBoard fingerprint." >&2; exit 1; }
if ! security find-identity -p codesigning "$keychain" | awk -v id="$fingerprint" '$2 == id { found=1 } END { exit !found }'; then
  echo "Pinned signing identity unavailable. Check login Keychain. No replacement key created." >&2
  exit 1
fi
print -r -- "$fingerprint"
