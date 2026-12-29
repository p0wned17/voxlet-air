# Voxlet Air

Copyright © 2026 p0wned17 and contributors.

Voxlet Air is free software. You can redistribute it and modify it under the GNU General Public License as published by the Free Software Foundation, version 3 or, at your option, any later version. It comes without warranty, including the implied warranties of merchantability and fitness for a particular purpose. See [LICENSE](LICENSE).

## Included components

- [tinyasr](https://github.com/dkaraush/tinyasr/tree/8bdecc4d2bdd3eb53f3c7961372f8b102ea86dd0), the speech model and tinypar come from revision `8bdecc4d2bdd3eb53f3c7961372f8b102ea86dd0`. That revision declares [GPL-3.0-or-later](https://github.com/dkaraush/tinyasr/blob/8bdecc4d2bdd3eb53f3c7961372f8b102ea86dd0/Cargo.toml). Its [additional distribution permission](Licenses/tinyasr-exception.md) applies to the upstream work. Voxlet Air makes no changes to those files.
- [Silero VAD](https://github.com/snakers4/silero-vad) is distributed under the [MIT license](Licenses/Silero-VAD.txt). The model is obtained from the same tinyasr revision.

The [release page](https://github.com/p0wned17/voxlet-air/releases) offers the DMG and a matching `-source.tar.gz` archive. The archive includes the application and its build scripts, the tinyasr source files and headers, and the compressed model files under `.build/tinyasr/`. The GitHub-generated source ZIP contains the project and download script. Both builds check the upstream files against [the manifest](scripts/tinyasr.lock).

Voxlet Air is an independent project. The demo uses local test speech and an illustrative draft. It contains no recording of a user's desktop, voice or messages.
