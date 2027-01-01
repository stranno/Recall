# Build and test Recall

Use a clean checkout on Linux with Git, OpenSSL, Java 21, the Android SDK (API 37, build tools and NDK 28.2.13676358) and accepted Android SDK licenses. Set ANDROID_SDK_ROOT. Run the following from the repository root.

```sh
bash scripts/recall_preview.sh
```

The script selects the Libre manifest and lockfile in the working tree, fetches the pinned Flutter 3.50.2 submodule and generates translations. It signs the universal release APK with a disposable key. The script checks the signature and package name and writes the APK, package details and SHA-256 checksum to dist/. Keep private media out of preview builds. Install only the release APK for persistent upgrades.

## Device checklist

- Install alongside Aves. Verify both launcher identities and switch between English and Spanish.
- Grant limited and full media access separately. Reopen after a process restart.
- Compare thumbnail orientation, swipe, zoom, EXIF capture date and map position with Aves.
- Try a complete GPano sphere and a cropped panorama. Check seams, orientation and return to the same grid position.
- Seek in a portrait video and a landscape video. Check orientation and sound after resume.
- Use expendable files for edits. Never attach personal metadata to public issues.

Upstream revision: [28d88f3](https://github.com/deckerst/aves/commit/28d88f3889140c6b49779f8166a4e1e128deca67). The Android namespace and Dart imports retain their upstream names. The installable Libre application ID is recall.app.

## Signed releases from 0.0.2

1. Verify the trusted main run and download its Recall-preview artifact. Verify the artifact digest, APK checksum, package name and version. Keep the release keystore and its password file in separate private storage outside Git.
2. Use Android build-tools 35 or newer. Sign the extracted Recall-preview.apk with the pinned key. Use apksigner sign with --alignment-preserved true --v1-signing-enabled false --v4-signing-enabled false --ks KEYSTORE --ks-key-alias recall --ks-pass file:PASSWORD_FILE --out SIGNED_APK INPUT_APK. Run apksigner verify --print-certs on the output and compare the SHA-256 certificate to PIN in scripts/recall_release.py.
3. Run python3 scripts/recall_release.py prepare INPUT_APK SIGNED_APK RUN_ID VERSION VERSION_CODE with Python 3.11+. This records the public signing block and ZIP directory after the unchanged APK payload. Only the exact CI artifact can be used to reproduce the signed bytes. Never commit signing keys or passwords.
4. Push a lightweight vVERSION tag at the successful build commit, then commit the reviewed .github/preview.json and .github/preview.md to main. The release job checks the run, tag, digest, Android signer, version and package and publishes a preview with recall-update.json. Promote the same assets to stable only after device testing.

## Connected smoke tests

Use a test account. Check QR rotation, phone login and 2FA, relaunch after airplane mode, save a topic, reopen the source picker, sign out, then verify the session has ended in Telegram Devices. Confirm the local gallery works with no account. Check both channels, deny and grant installer permission, and verify an in-place upgrade retains sources on the next signed build.

## Telegram application credentials

For direct phone and QR login, set the Recall repository Actions secrets `RECALL_API_ID` and `RECALL_API_HASH` before starting a trusted main build. Register the application at https://my.telegram.org/apps. Never paste credentials into issues, source files, command arguments or build logs. Anyone with the APK can recover bundled application credentials. These identify the client. Never bundle a personal Telegram session.

Pull requests use manual setup. Both values must be valid together. Trusted main builds require the pair. With both omitted, local development builds show the manual credentials form. The widget tests exercise both modes using a mock native channel. Confirm the build log reports the intended Telegram mode before signing.
