<p align="center"><img src="./docs/icon.svg" width="104" height="104" alt="Recall"></p>

<h1 align="center">Recall</h1>

<p align="center">An Android gallery for photos, panoramas and videos, built on Aves Libre.</p>

<p align="center"><strong>✓ English</strong> &nbsp; <a href="./README.es.md"><img src="./docs/es.svg" alt="Leer en español" align="middle"></a></p>

<p align="center">
  <a href="https://github.com/stranno/Recall/actions/workflows/android.yml"><strong>↓ Android builds</strong></a>
  &nbsp; · &nbsp; <a href="./docs/ROADMAP.md">Roadmap</a>
  &nbsp; · &nbsp; <a href="https://github.com/stranno/Recall/issues">Report a problem</a>
</p>

## 0.0.1 · Local gallery preview

Browse your device by date, open the information panel to inspect capture metadata, or view a tagged spherical panorama in 360°. Recall keeps the Aves gallery, gestures, filters, maps and video player.

**This preview works with local media only.** Telegram sign-in, remote catalogs and automatic backup are planned. Keep independent copies of your originals.

## Try it

1. Open **Android builds**, select a successful main run and download **Recall-preview** under Artifacts. GitHub requires sign-in.
2. Extract the ZIP and install **Recall-preview.apk** on Android. The package ID is `recall.app`, so Aves can stay installed.
3. Allow access to a test folder or selected photos where supported. Both apps can edit the same device files. Use copies for destructive tests.

Each preview build uses a temporary signing key. Changing builds may require uninstalling Recall, which removes its private settings and data. Avoid storing anything irreplaceable in the app vault.

## Where the library is headed

[Enricher](https://github.com/stranno/Enricher) will prepare bulk uploads on Windows. Recall will back up selected device folders, publish incremental catalog updates and show which items still need metadata. [Relay](https://github.com/stranno/Relay) and [Replay](https://github.com/stranno/Replay) are references for streaming and indexing.

## Source and credits

Based on [Aves Libre 1.15.14](https://github.com/deckerst/aves/tree/v1.15.14) by Thibault Deckers and contributors. See the [BSD 3-Clause license](./LICENSE). Dependencies retain their respective licenses. The language selector uses the original SVGs from [PocketGamer-iOS](https://github.com/stranno/PocketGamer-iOS).

See [build and test notes](./docs/BUILD.md) for the pinned Flutter SDK, Android requirements and smoke tests.
