#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p docs/assets
work="$(mktemp -d "$PWD/.build/showcase.XXXXXXXX")"
trap 'rm -rf -- "$work"' EXIT
studio="$work/Studio.app/Contents"
mkdir -p "$studio/MacOS" "$studio/Resources"
cp -R Resources/*.lproj "$studio/Resources/"
cp Resources/Info.plist "$studio/Info.plist"
plutil -replace CFBundleIdentifier -string io.github.p0wned17.VoxletAir.Showcase "$studio/Info.plist"
plutil -replace CFBundleExecutable -string Showcase "$studio/Info.plist"
cp .build/Showcase "$studio/MacOS/"
say -v Samantha -r 156 -o "$work/en.aiff" "Let's grab coffee after the meeting."
say -v Milena -r 156 -o "$work/ru.aiff" "Давай выпьем кофе после встречи."
for lang in en ru; do
    "$studio/MacOS/Showcase" "$lang" "$work" -AppleLanguages "($lang)"
    if [[ "${STILLS_ONLY:-}" == 1 ]]; then continue; fi
    img2webp -loop 0 -min_size -sharp_yuv -lossy -q 88 -m 5 -d 50 \
        "$work/$lang/"*.png -o "docs/assets/demo-$lang.webp"
    ffmpeg -y -v error -framerate 20 -i "$work/$lang/%04d.png" \
        -an -c:v libx264 -pix_fmt yuv420p -crf 16 -movflags +faststart \
        "dist/VoxletAir-preview-$lang.mp4"
done
