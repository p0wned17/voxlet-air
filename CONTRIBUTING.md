# Contributing to Voxlet Air

The most useful reports describe a text field where dictation behaves differently from regular typing. Please include the macOS version, Mac chip, application version and the shortest steps that reproduce the problem. Use a made-up phrase. Never attach a private recording, message or screenshot.

## Working locally

Follow [Install from source](README.md#install-from-source). For development, run `make app` and open `dist/Voxlet Air.app`. Quit any other running copy first so that the shortcut is available. The project targets macOS 14 or newer on Apple silicon. It has been built with Swift 6.2 in Swift 5 language mode.

- Run `make check` and `make offline-test`. The latter builds normally, generates local speech fixtures and then blocks networking for the test executable. Install the Samantha and Milena system voices for English and Russian fixtures.
- Open [the local Chrome check](Tests/Chrome/index.html) in Chrome from your checkout. Dictate once in each field, press Enter without editing and type one letter. The page observes only its own fields and does not send anything. Check that the first Enter is received without a modifier and that the letter appears.
- Try both Auto-paste settings, an interrupted recording, Esc, a focus change and a protected field. Confirm that dictation never presses Send.
- Keep the interface strings in `Resources/en.lproj` and `Resources/ru.lproj` in sync. Test both appearances and Reduce Motion.

## Demo and packaging

`make showcase` needs FFmpeg, the WebP tools (`img2webp`) and both system voices. It runs the local recognition pipeline on synthetic speech, renders the SwiftUI capsule offscreen, and composites it over an illustrated chat draft. It writes the README assets to `docs/assets/` and silent MP4 files to `dist/`. The app itself needs none of these media tools.

`make dmg` produces the app and disk image. From a committed checkout, `make release` also creates the matching source archive and SHA-256 checksums. The default signature is ad hoc. A maintainer can set `SIGN_ID` to an installed signing identity. Notarization is a separate step.

Please keep changes focused and explain how you tested them. Contributions are licensed under [GPL-3.0-or-later](LICENSE).
