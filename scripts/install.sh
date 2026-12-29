#!/bin/bash
# Keep the signed app at a stable path when opening it for the first time.
set -euo pipefail
cd "$(dirname "$0")/.."
dest="${1:-$HOME/Applications}"
app="Voxlet Air.app"
mkdir -p "$dest"
if [[ -e "$dest/$app" || -L "$dest/$app" ]]; then
    echo "An app already exists at $dest/$app. Quit it and replace it in Finder with dist/$app." >&2
    exit 1
fi
stage="$(mktemp -d "$dest/.voxlet-air.XXXXXXXX")"
trap 'rm -rf -- "$stage"' EXIT
ditto "dist/$app" "$stage/$app"
codesign --verify --strict "$stage/$app"
mv -n "$stage/$app" "$dest/$app"
[[ ! -e "$stage/$app" ]]
echo "Installed $dest/$app"
