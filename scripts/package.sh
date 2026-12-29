#!/bin/bash
# Keep the release and its matching source package together.
set -euo pipefail
cd "$(dirname "$0")/.."
version="$(plutil -extract CFBundleShortVersionString raw -o - Resources/Info.plist)"
name="VoxletAir-$version"
app="Voxlet Air.app"
work="$(mktemp -d "$PWD/.build/package.XXXXXXXX")"
trap 'rm -rf -- "$work"' EXIT
export COPYFILE_DISABLE=1
mkdir -p "$work/disk"
ditto --noextattr --norsrc "dist/$app" "$work/disk/$app"
codesign --verify --strict "$work/disk/$app"
ln -s /Applications "$work/disk/Applications"
hdiutil create -quiet -volname "Voxlet Air" -fs HFS+ -format UDZO \
    -imagekey zlib-level=9 -srcfolder "$work/disk" "$work/$name-arm64.dmg"
hdiutil verify -quiet "$work/$name-arm64.dmg"
if [[ "${1:-dmg}" == release ]]; then
    # Include the exact library sources, headers, notices and compressed
    # model files. The regular build checks these against tinyasr.lock.
    git diff --quiet HEAD -- || { echo "Commit release changes before packaging." >&2; exit 1; }
    src="$work/$name"
    mkdir -p "$src"
    git archive HEAD | tar -xf - -C "$src"
    while read -r hash path; do
        file=".build/tinyasr/$path"
        [[ "$(git hash-object "$file")" == "$hash" ]]
        mkdir -p "$src/$(dirname "$file")"
        cp "$file" "$src/$file"
    done < "$src/scripts/tinyasr.lock"
    # Leave personal account names and local filesystem metadata out of the archive.
    tar -czf "$work/$name-source.tar.gz" --uid 0 --gid 0 --uname root --gname wheel \
        --no-xattrs --no-acls --no-fflags -C "$work" "$name"
    (cd "$work" && shasum -a 256 "$name-arm64.dmg" "$name-source.tar.gz" > SHA256SUMS)
    cp "$work/$name-source.tar.gz" "$work/SHA256SUMS" dist/
fi
cp "$work/$name-arm64.dmg" dist/
echo "Verified dist/$name-arm64.dmg"
