# Releasing

## The Android signing key

Android release builds are signed with the key named in `android/key.properties` (ignored by git), and with the debug key when that file is missing:

```
storeFile=<keystore path, relative to android/app>
storePassword=<password>
keyAlias=<alias>
keyPassword=<password>
```

Android refuses an update signed with another key, and Zapstore binds the listing to this one: keep the keystore and its passwords safe.

## A new version

1. In [CHANGELOG.md](../CHANGELOG.md), move the notes under `[Unreleased]` to a new `## [<version>] - <date>` section, and add its comparison link at the bottom. The Release workflow takes the release notes from that section, and stops when it is missing or empty.
2. Raise `version` in `pubspec.yaml`, the build number too. The workflow stops when the tag does not match it.
3. Commit, push, then push the tag `v<version>`.

The Release workflow runs CI's checks, builds a universal APK and an arm64 one with the keystore from the `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` and `ANDROID_KEY_PASSWORD` secrets, a Windows zip (with the Visual C++ runtime beside the app) and a Linux archive (built on Ubuntu 22.04, so that it runs where glibc is 2.35 or later), and attaches them all to a GitHub release. The Windows and Linux builds are not signed.

## Zapstore

Once the GitHub release exists, publish to Zapstore from the repository's root with [zsp](https://github.com/zapstore/zsp) 2 or later: `zsp publish` reads [zapstore.yaml](../zapstore.yaml) and signs with the remote signer given as `SIGN_WITH=bunker://...` in a `.env` that only you can read. The first time, run `zsp` alone: its wizard claims the app with the keystore.

The listing's screenshots in `docs/screenshots` come from demo data. After a visible change, render the app's screens again with `flutter test tool/screenshots_test.dart`, and the notification shade with `ANDROID_SERIAL=<emulator> tool/notifications_screenshot.sh`. That script replaces the app on the device, so give it an emulator kept for screenshots, never one where the app is paired.
