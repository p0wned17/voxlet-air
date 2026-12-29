#!/bin/bash
# Fetch only the tinyasr sources and models used by Voxlet Air.
set -euo pipefail
cd "$(dirname "$0")/.."
commit=8bdecc4d2bdd3eb53f3c7961372f8b102ea86dd0
base="https://raw.githubusercontent.com/dkaraush/tinyasr/$commit"
dest=.build/tinyasr

while read -r hash path; do
    file="$dest/$path"
    if [[ -f "$file" && "$(git hash-object "$file")" == "$hash" ]]; then
        continue
    fi
    mkdir -p "$(dirname "$file")"
    echo "tinyasr · $path"
    curl -fsSL --retry 3 --connect-timeout 20 "$base/$path" -o "$file.part"
    if [[ "$(git hash-object "$file.part")" != "$hash" ]]; then
        echo "Checksum mismatch for $path" >&2
        exit 1
    fi
    mv "$file.part" "$file"
done < scripts/tinyasr.lock

for archive in "$dest"/models/{en-ru-uk.tzf,silero_vad.onnx,tinypar.tpar}.gz; do
    file="${archive%.gz}"
    if [[ ! -s "$file" || "$archive" -nt "$file" ]]; then
        gzip -dc "$archive" > "$file.part"
        mv "$file.part" "$file"
    fi
done
