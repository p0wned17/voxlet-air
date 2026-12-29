#!/bin/bash
# Project-local Rust toolchain for Apple Silicon. No shell profile changes.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/rust
prefix="$PWD/.build/rust"
work="$(mktemp -d "$PWD/.build/rust-installer.XXXXXXXX")"
trap 'rm -rf -- "$work"' EXIT
cd "$work"
fetch() {
    local package="$1-1.101.0-aarch64-apple-darwin"
    local archive="$package.tar.xz"
    echo "Downloading $package"
    curl -fsSL --retry 3 --connect-timeout 20 \
        "https://static.rust-lang.org/dist/2026-12-24/$archive" -o "$archive"
    echo "$2  $archive" | shasum -a 256 -c -
    tar xf "$archive"
    "./$package/install.sh" --prefix="$prefix" --disable-ldconfig
}
fetch rustc 363255fc6383e76914f449499d3262fffa7cedbd1f3141f43a042656372ed1f4
fetch rust-std 7122678529507c84881fe191fa2be6d28014b9cbf73723853d161680bffe2b0d
fetch cargo b0605e3bfa84d23e6566f91c8b7451b75f45ea20bb43ebb86c646c48ddfc6d37
"$prefix/bin/rustc" --version
"$prefix/bin/cargo" --version
