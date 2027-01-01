# Build and test Recall

Use a clean checkout on Linux with Git, OpenSSL, Java 21, the Android SDK (API 37, build tools and NDK 28.2.13676358) and accepted Android SDK licenses. Set ANDROID_SDK_ROOT. Run the following from the repository root.

```sh
bash scripts/recall_preview.sh
```

The script selects the Libre manifest and lockfile in the working tree, fetches the pinned Flutter 3.50.2 submodule and generates translations. It signs the universal release APK with a disposable key. The script checks the signature and package name and writes the APK, package details and SHA-256 checksum to dist/. Keep private media out of preview builds. Stable upgrades require a persistent signing key before wider testing.

## Device checklist

- Install alongside Aves. Verify both launcher identities and switch between English and Spanish.
- Grant limited and full media access separately. Reopen after a process restart.
- Compare thumbnail orientation, swipe, zoom, EXIF capture date and map position with Aves.
- Try a complete GPano sphere and a cropped panorama. Check seams, orientation and return to the same grid position.
- Seek in a portrait video and a landscape video. Check orientation and sound after resume.
- Use expendable files for edits. Never attach personal metadata to public issues.

Upstream revision: [28d88f3](https://github.com/deckerst/aves/commit/28d88f3889140c6b49779f8166a4e1e128deca67). The Android namespace and Dart imports retain their upstream names. The installable Libre application ID is recall.app.
