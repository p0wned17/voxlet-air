#!/bin/bash
# Spoken examples for offline integration tests. macOS writes synthetic speech to AIFF.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/fixtures
voice() {
    local file=".build/fixtures/$1.aiff"
    if [[ -f "$file" && $(stat -f %z "$file") -gt 30000 ]]; then
        return
    fi
    say -v "$2" -o "$file" "$3"
    if [[ $(stat -f %z "$file") -lt 30000 ]]; then
        echo "Could not create speech fixture for $2 at $file" >&2
        exit 1
    fi
}
voice ru Milena "Привет, как дела? Проверка голосового ввода."
voice en Samantha "Hello, how are you today? This is a test of voice recognition."
