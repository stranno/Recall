<p align="center"><img src="./docs/icon.svg" width="104" height="104" alt="Recall"></p>

<h1 align="center">Recall</h1>

<p align="center">An Android gallery for photos, panoramas and videos, built on Aves Libre.</p>

<p align="center"><strong>✓ English</strong> &nbsp; <a href="./README.es.md"><img src="./docs/es.svg" alt="Leer en español" align="middle"></a></p>

<p align="center">
  <a href="https://github.com/stranno/Recall/releases"><strong>↓ Android releases</strong></a>
  &nbsp; · &nbsp; <a href="./docs/ROADMAP.md">Roadmap</a>
  &nbsp; · &nbsp; <a href="https://github.com/stranno/Recall/issues">Report a problem</a>
</p>

## 0.0.5 · Telegram and updates

Open **Telegram** in the drawer and select **Photos** to show only indexed Telegram images. Filter by source or include local media. Use **Update** for new messages and a full scan for deletions. Removing a source hides its records until selected again. **Settings → Recall → Telegram → Cache management** shows thumbnail sizes and estimated index sizes, with separate clearing per source and a single anonymous group for removed sources.

**Install the signed `recall-universal.apk` from [Releases](https://github.com/stranno/Recall/releases).** Android 8 or later is required. Export private vault content before uninstalling 0.0.1. Its temporary signature cannot be upgraded. CI artifacts use test keys and are unsuitable for in-place updates.

- **Settings → Recall → Updates** checks the newest public build. Switch to stable releases or enable checks on launch in that menu. Approve installation in Android after verification.
- **Settings → Recall → Telegram** opens phone and QR sign-in directly in builds with application credentials. Use your phone number on a single device. To use QR, scan from Telegram on another signed-in device under Settings → Devices. Builds without credentials first ask for an [API ID and hash](https://my.telegram.org/apps). Complete any code or password challenge and select groups, channels or topics. Tap Save. This unofficial client obtains a full cloud session. Use a test account during development.
- **Local diagnostics** samples frame timings for 30 seconds. Scroll and reopen the panel to see results and the number of items awaiting cataloging.

Photos, video and spherical viewing still use local files without Enricher or Telegram. Open **Settings → Recall → Telegram → Remote catalog** to scan a saved source. Pause and resume by source, then browse the resulting file list. Small [RecallCatalogV1](docs/RECALL-CATALOG.md) documents from your own account can supply capture dates. Full-size remote viewing, playback and backup are pending. See the [privacy notice](assets/terms.md), [build notes](docs/BUILD.md) and [roadmap](docs/ROADMAP.md).

## Credits

Recall is distributed under [GPL-3.0-only](LICENSE). Based on [Aves Libre 1.15.14](https://github.com/deckerst/aves/tree/v1.15.14) by Thibault Deckers and contributors under [BSD 3-Clause](LICENSE-AVES), with components adapted from [Replay](https://github.com/stranno/Replay) and [Relay](https://github.com/stranno/Relay). See [NOTICE](NOTICE). Language buttons come from [PocketGamer-iOS](https://github.com/stranno/PocketGamer-iOS).
