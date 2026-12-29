<picture>
  <source media="(prefers-reduced-motion: reduce)" srcset="docs/assets/cover-en.png">
  <img src="docs/assets/demo-en.webp" width="100%" alt="Voxlet Air for Mac. Press Control, Option and Space to dictate. A floating transcript follows your voice, then lands in a chat draft.">
</picture>

<p align="center">
  <strong>Dictate into any text field on your Mac.</strong><br>
  English and Russian. Fully offline from the first launch. Under 50 MB, model included.
</p>

<p align="center">
  <a href="https://github.com/p0wned17/voxlet-air/releases/download/v1.1.0/VoxletAir-1.1.0-arm64.dmg"><strong>Download for Mac ↓</strong></a> &nbsp; · &nbsp;
  <a href="#install-from-source">Install from source</a> &nbsp; · &nbsp;
  <a href="README.ru.md">Русский</a>
</p>

## Speak where you type

Click into a Telegram chat, a ChatGPT prompt in Chrome, a GitHub comment or a note. Press <kbd>⌃ Control</kbd> + <kbd>⌥ Option</kbd> + <kbd>Space</kbd> once and speak. Press it again and **Voxlet Air inserts your words right at the cursor**. Your message stays a draft until you send it.

- **See the words as you speak.** A small floating panel shows the live transcript and responds to your voice. Press <kbd>Esc</kbd> to discard it.
- **Choose when to paste.** Turn off Auto-paste to edit, copy or paste the result yourself. If focus changes, Voxlet Air offers a review instead of pasting into the new field.
- **Choose English or Russian.** Pick the language before speaking. The interface follows your Mac's language independently.
- **Work offline.** The app includes [tinyasr](https://github.com/dkaraush/tinyasr) and the model. You can start your first dictation in airplane mode, without an account or API key.

<p align="center">
  <img src="docs/assets/review-en.png" alt="Review the transcript in light mode, edit it and choose Copy or Paste" width="516">
</p>

## Install on your Mac

**Apple silicon (M1 or newer) · macOS 14 or later**

1. Download the [DMG and checksums](https://github.com/p0wned17/voxlet-air/releases/latest). Open the disk image, drag **Voxlet Air** into **Applications** and launch the installed copy.
2. Allow **Microphone** for dictation. Enable **Accessibility** for automatic pasting, or leave it off and use **Copy**. The setup button opens the relevant section of System Settings.
3. Pick your dictation language. Click **Done**. Look for the waveform in the menu bar to change the shortcut or turn on **Open at login**.

> The public build is ad hoc signed and has not been notarized by Apple. macOS may warn on first launch. Review [Apple's guidance](https://support.apple.com/en-us/102445) or build it locally below.

## Install from source

On a fresh Mac, install the [Apple command line tools](https://developer.apple.com/documentation/xcode/installing-the-command-line-tools) in Terminal. Skip this step if you already have them.

```sh
xcode-select --install
```

Wait for the installer to finish. Then run the following in a directory where you want the source code.

```sh
git clone https://github.com/p0wned17/voxlet-air.git
cd voxlet-air
make install
open "$HOME/Applications/Voxlet Air.app"
```

This builds the native app and puts it in your personal Applications folder. Follow steps 2 and 3 above. The first build fetches pinned source files and model weights. If Cargo is missing, the build downloads a verified Rust toolchain into `.build/rust` without changing your shell profile. The installed app needs neither Rust nor a network connection.

Already installed? Quit Voxlet Air, run `make app` and replace the old copy with `dist/Voxlet Air.app` in Finder. `make install` leaves existing installations untouched.

<details>
<summary><strong>Build, test and verify offline operation</strong></summary>

| Command | What it does |
| --- | --- |
| `make check` | Type-check the Swift sources and validate both localizations. |
| `make app` | Build and locally sign `dist/Voxlet Air.app`. |
| `make test` | Check recognition, pauses, two audio sample rates, shortcut handling, paste events and UI rendering. |
| `make offline-test` | Run the same tests with networking denied to the test process after the build and fixtures are ready. |
| `make dmg` | Build and verify a drag-and-drop disk image in `dist/`. |

Tests use local speech samples synthesized with the Samantha and Milena system voices. Run in a logged-in desktop session with these voices installed. Tests do not record the microphone or type into your apps. See [Contributing](CONTRIBUTING.md) to reproduce the animation or test a browser editor.

</details>

## Privacy and compatibility

**Audio stays on your Mac.** Voxlet Air has no analytics, hosted transcription or recording history. It keeps the last copied or inserted transcript in memory for **Copy last transcript** until another result replaces it, you quit, the Mac sleeps or your session becomes inactive.

- Auto-paste checks the original app, window and focused control where macOS exposes them. It skips recognized password fields. Some sites and custom editors block pasting.
- In Chrome, Chromium and editors without direct text insertion, the app places the transcript on the local clipboard and requests a normal <kbd>⌘V</kbd>. This replaces the previous clipboard contents. Clipboard managers and the app receiving the text have their own privacy policies.
- If a paste is missed, choose **Copy last transcript** from the menu bar and paste manually. If an update breaks Accessibility access, remove the old Voxlet Air entry in **System Settings → Privacy & Security**, add the installed copy again and restart the app.

## Project

Built with SwiftUI, AppKit, AVFoundation and the [pinned tinyasr engine](https://github.com/dkaraush/tinyasr/tree/8bdecc4d2bdd3eb53f3c7961372f8b102ea86dd0). Voxlet Air is released under [GPL-3.0-or-later](LICENSE). See [third-party notices](NOTICE.md) for the bundled models and libraries.

If Voxlet Air has earned a spot in your menu bar, a **star** helps other Mac users find it. [Tell us where dictation could work better](https://github.com/p0wned17/voxlet-air/issues/new/choose).
