#!/usr/bin/env bash
set -euo pipefail
git submodule update --init --depth 1 .flutter
git -C .flutter fetch --depth 1 origin tag 3.50.2
test "$(git -C .flutter rev-parse HEAD)" = "$(git -C .flutter rev-parse 3.50.2^{commit})"
export PATH="$PWD/.flutter/bin:$PATH"
cp flavors/pubspec_libre.yaml pubspec.yaml
cp flavors/pubspec_libre.lock pubspec.lock
flutter pub get --enforce-lockfile
flutter gen-l10n
flutter test --no-pub test/recall_settings_test.dart
if [[ -n "${RECALL_API_ID:-}" && -n "${RECALL_API_HASH:-}" ]]; then
  echo 'Telegram mode: bundled'
else
  echo 'Telegram mode: manual'
fi
export ANDROID_NDK="$ANDROID_SDK_ROOT/ndk/28.2.13676358"
export ANDROID_NDK_HOME="$ANDROID_NDK" ANDROID_NDK_ROOT="$ANDROID_NDK"
export AVES_GOOGLE_API_KEY=NONE
tmp=$(mktemp -d)
trap 'rm -f "$tmp/preview.jks"; rmdir "$tmp"' EXIT
export AVES_STORE_FILE="$tmp/preview.jks"
AVES_STORE_PASSWORD=$(openssl rand -hex 24)
export AVES_STORE_PASSWORD AVES_KEY_PASSWORD="$AVES_STORE_PASSWORD" AVES_KEY_ALIAS=preview
keytool -genkeypair -keystore "$AVES_STORE_FILE" -storepass:env AVES_STORE_PASSWORD -alias preview -dname "CN=Recall Preview" -keyalg RSA -keysize 3072 -validity 3650
flutter build apk --release --no-pub --flavor libre -t lib/main_libre.dart
mkdir -p dist
cp build/app/outputs/flutter-apk/app-libre-release.apk dist/Recall-preview.apk
cd dist
tools=$(find "$ANDROID_SDK_ROOT/build-tools" -mindepth 1 -maxdepth 1 -type d | sort -V | tail -1)
"$tools/apksigner" verify --print-certs Recall-preview.apk
"$tools/aapt" dump badging Recall-preview.apk > badging.txt
grep "^package: name='recall.app'" badging.txt
grep -Fx "application-label-es:'Recall'" badging.txt
if grep "^application-label" badging.txt | grep -v ":'Recall'$"; then exit 1; fi
sha256sum Recall-preview.apk > SHA256SUMS
