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

## The Apple signing secrets

The Mac app is signed with a Developer ID Application certificate, then Apple notarizes the disk image. The workflow takes them from these repository secrets:

- `APPLE_DEVELOPER_ID_APPLICATION_CERTIFICATE_BASE64`: the certificate with its private key, exported from Keychain Access as a `.p12` file, in base64: `base64 -i certificate.p12 | gh secret set APPLE_DEVELOPER_ID_APPLICATION_CERTIFICATE_BASE64`.
- `APPLE_DEVELOPER_ID_APPLICATION_CERTIFICATE_PASSWORD`: the password given at the export.
- `APPLE_ID`: the Apple Account of the developer team.
- `APPLE_APP_SPECIFIC_PASSWORD`: an app-specific password for that account, made at [account.apple.com](https://account.apple.com) under Sign-In and Security.
- `APPLE_TEAM_ID`: the team's ID, the ten characters in parentheses in the certificate's name.

A Developer ID certificate lasts five years. Before it expires, make a new one and replace the first two secrets. Apps already signed keep working, since their signature carries a secure timestamp.

## A new version

1. In [CHANGELOG.md](../CHANGELOG.md), move the notes under `[Unreleased]` to a new `## [<version>] - <date>` section, and add its comparison link at the bottom. The Release workflow takes the release notes from that section, and stops when it is missing or empty.
2. Raise `version` in `pubspec.yaml`, the build number too. The workflow stops when the tag does not match it.
3. Commit, push, then push the tag `v<version>`.

The Release workflow runs CI's checks, builds a universal APK and an arm64 one with the keystore from the `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` and `ANDROID_KEY_PASSWORD` secrets, a Windows installer and zip (with the Visual C++ runtime beside the app), a macOS disk image signed and notarized with the Apple secrets below, and a Linux archive and AppImage (built on Ubuntu 22.04, so that they run where glibc is 2.35 or later), and attaches them all to a GitHub release. The Windows and Linux builds are not signed. The workflow stops when a signing secret is missing.

The Windows installer is made by Inno Setup from [windows/installer.iss](../windows/installer.iss). Its `AppId` ties updates and the uninstaller to the app: it must never change. The workflow installs and uninstalls it silently before publishing.

The macOS disk image is made by dmgbuild 2.0.0 from [macos/dmg.py](../macos/dmg.py), which sets the window Finder opens: Cladonia on the left, an arrow, and Applications on the right. dmgbuild 2 needs Python 3.11 or later and macOS 14 or later. The arrow is the window's background, drawn in [macos/dmg/background.svg](../macos/dmg/background.svg) between the icon positions that `dmg.py` sets. After changing it, render both sizes, which dmgbuild joins into one image for regular and Retina screens: `rsvg-convert -w 640 macos/dmg/background.svg -o macos/dmg/background.png` and `rsvg-convert -w 1280 macos/dmg/background.svg -o macos/dmg/background@2x.png`.

The AppImage is made by appimagetool 1.9.1 with the type2 runtime 20251108, both downloaded from their GitHub releases and checked against their SHA-256 in the workflow: to move to newer ones, change each URL and its checksum together.

## Zapstore

Once the GitHub release exists, publish to Zapstore from the repository's root with [zsp](https://github.com/zapstore/zsp) 2 or later: `zsp publish` reads [zapstore.yaml](../zapstore.yaml) and signs with the remote signer given as `SIGN_WITH=bunker://...` in a `.env` that only you can read. The first time, run `zsp` alone: its wizard claims the app with the keystore.

The listing's screenshots in `docs/screenshots` come from demo data. After a visible change, render the app's screens again with `flutter test tool/screenshots_test.dart`, and the notification shade with `ANDROID_SERIAL=<emulator> tool/notifications_screenshot.sh`. That script replaces the app on the device, so give it an emulator kept for screenshots, never one where the app is paired.
