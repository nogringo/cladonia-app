# Cladonia: Nostr Notifications

[Cladonia](https://cladonia.net) is free Nostr hosting: a relay and a Blossom server. This app shows what reaches a key that has an account there, lets a key without one ask for it, and opens each event in the client you chose. It does not replace your Nostr client: it has no feed, and you do not post from it. You add a key by logging in with it (a remote signer, a signer app on Android, an nsec or an ncryptsec) or by scanning a pairing code from the website, and everything the app receives is encrypted for the device alone.

Status: in development. The first version targets Android (UnifiedPush, or a connection of its own without a distributor; published on Zapstore) and macOS. Windows and Linux builds come with each GitHub release, still without a tray icon. iOS comes after.

- [docs/app.md](docs/app.md): what the app does, platform by platform.
- [docs/protocol.md](docs/protocol.md): what it expects from the server (pairing, routes, payloads, delivery).

## Development

Requirements: Flutter 3.50.1 (the version CI uses), and for each platform its usual tools (Android Studio or the Android SDK with Java 17, Xcode for macOS, Visual Studio with its C++ desktop workload for Windows). On Linux, the build also needs the GTK 3 and libsecret development packages: `sudo apt-get install clang cmake ninja-build pkg-config libgtk-3-dev libstdc++-12-dev libsecret-1-dev` on Debian or Ubuntu.

```sh
flutter pub get
flutter run -d macos
```

On Android, run `flutter run -d <id>` with the id of a device or emulator from `flutter devices`.

The server's code is not public, so to try the app, use Cladonia itself: log in from the app with a key that has an account on [cladonia.net](https://cladonia.net), or log in on the website, ask for a pairing code, and scan it or open its link.

Built without a team, the Mac app is signed ad hoc: each build is a new app to the Keychain, and macOS asks for the login password again. To avoid it, create `macos/Runner/Configs/Signing.xcconfig` (ignored by git) with your team:

```
DEVELOPMENT_TEAM = <your team id>
CODE_SIGN_IDENTITY = Apple Development
```

Checks, as CI runs them:

```sh
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
```

Texts live in `lib/l10n/app_en.arb` and `app_fr.arb`; `flutter pub get` generates the Dart code in `lib/l10n/generated`. That code is in git: commit it with the change to the `.arb` files, since CI generates its own and would not notice stale files.

The launcher icons come from the SVGs in `assets/icon`, drawn from the website's mark. After changing one, run `tool/app_icons.sh` (it needs `rsvg-convert` and `magick`, from `brew install librsvg imagemagick`).

## Releasing

Android release builds are signed with the key named in `android/key.properties` (ignored by git), and with the debug key when that file is missing:

```
storeFile=<keystore path, relative to android/app>
storePassword=<password>
keyAlias=<alias>
keyPassword=<password>
```

Android refuses an update signed with another key, and Zapstore binds the listing to this one: keep the keystore and its passwords safe.

To release, raise `version` in `pubspec.yaml` (the build number too) and push the tag `v<version>`. The Release workflow runs CI's checks, builds a universal APK and an arm64 one with the keystore from the `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` and `ANDROID_KEY_PASSWORD` secrets, a Windows zip (with the Visual C++ runtime beside the app) and a Linux archive (built on Ubuntu 22.04, so that it runs where glibc is 2.35 or later), and attaches them all to a GitHub release. The Windows and Linux builds are not signed.

Then publish to Zapstore from this folder with [zsp](https://github.com/zapstore/zsp) 2 or later: `zsp publish` reads [zapstore.yaml](zapstore.yaml) and signs with the remote signer given as `SIGN_WITH=bunker://...` in a `.env` that only you can read. The first time, run `zsp` alone: its wizard claims the app with the keystore. The listing's screenshots in `docs/screenshots` come from demo data: after a visible change, render the app's screens again with `flutter test tool/screenshots_test.dart`, and the notification shade with `ANDROID_SERIAL=<emulator> tool/notifications_screenshot.sh`. That script replaces the app on the device, so give it an emulator kept for screenshots, never one where the app is paired.

## Adding a Nostr client

On a computer, notifications open in a client chosen from [assets/clients.json](assets/clients.json). Android does not read this file: there, the system asks which app opens `nostr:` links. To add a client, add an entry to the file:

```json
{
  "id": "example",
  "name": "Example",
  "links": {
    "web": {
      "event": "https://example.com/e/{nevent}",
      "messages": "https://example.com/messages",
      "home": "https://example.com/"
    },
    "macos": {
      "event": "example:nostr:{nevent}",
      "home": "example:"
    }
  }
}
```

- `links` holds `web`, which works everywhere, and the platforms where the client has its own app: `ios`, `macos`, `windows`, `linux`. The app tries the platform's links first, then the web's.
- `event` holds `{nevent}`, `{note}` or `{hex}` (the event id in hex), whichever the client reads. The `nevent` carries the relay where the event was written.
- `messages` (optional) opens the client's private messages, and `home` (optional) the client itself, for a private message when there is no `messages`.
- Give the source of each link format (a route in the client's code, or its documentation) in the pull request. `flutter test` checks the file's shape.

## License

MIT, see [LICENSE](LICENSE). The Atkinson Hyperlegible Next and Mono fonts are under the SIL Open Font License, see [assets/fonts/OFL.txt](assets/fonts/OFL.txt).
