Recall 0.0.3 fixes the blank Recall settings panel and includes Telegram application credentials. Install **recall-universal.apk** over the signed 0.0.2 release. No uninstall or ADB required.

- Settings → Recall → Telegram opens phone and QR sign-in directly. Use your number on the same phone or scan the QR from Telegram on another signed-in device under Settings → Devices. Complete any password challenge. This creates a full Telegram cloud session.
- The Updates and Local diagnostics rows use the same Material components as the rest of the gallery.
- CI tests both credential modes with a simulated Telegram connection. Real device testing is pending.

Source selection is saved locally. Remote media browsing and automatic backup are still in development.
