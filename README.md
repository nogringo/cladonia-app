# Cladonia: Nostr Notifications

Get notified when someone replies to you, mentions you, zaps you or sends you a private message on Nostr.

[Cladonia](https://cladonia.net) is free Nostr hosting: a relay and a Blossom server. This app notifies a key that has an account there, lets a key without one ask for it, and opens each event in the client you chose. It does not replace your Nostr client: it has no feed, and you do not post from it. You add a key by logging in with it (a remote signer, a signer app on Android, an nsec or an ncryptsec) or by scanning a pairing code from the website, and everything the app receives is encrypted for the device alone.

<p>
  <img src="docs/screenshots/notifications.png" alt="Cladonia notifications in the Android notification shade" width="270">
  <img src="docs/screenshots/home.png" alt="The list of recent notifications in the app" width="270">
</p>

## Install

- **Android**: get it from [Zapstore](https://zapstore.dev/apps/net.cladonia.app). Each [GitHub release](https://github.com/nogringo/cladonia-app/releases) also has the APKs: `cladonia-v<version>-arm64.apk` for most phones, and `cladonia-v<version>.apk` for the others. Zapstore serves the same arm64 APK, so an app installed from one place updates from the other.
- **Windows**: the GitHub releases after 0.7.0 have `cladonia-v<version>-windows-x64-setup.exe`, an installer that needs no administrator rights. Those after 0.5.0 have `cladonia-v<version>-windows-x64.zip`, to unzip and run `cladonia.exe` without installing. Neither is signed, so Windows may warn before the first launch.
- **Linux**: the GitHub releases after 0.7.0 have `cladonia-v<version>-linux-x64.AppImage`: make it executable (`chmod +x`) and run it. Those after 0.5.0 have `cladonia-v<version>-linux-x64.tar.gz`, to extract and run `cladonia/cladonia`. Both need glibc 2.35 or later (Ubuntu 22.04 or later, for example) and a running Secret Service (GNOME Keyring or KWallet), where the app keeps its keys. The tray icon needs libayatana-appindicator and a desktop that shows tray icons (on GNOME, the AppIndicator extension). Without one, closing the window quits the app.
- **macOS**: the GitHub releases after 0.7.0 have `cladonia-v<version>-macos.dmg`, signed and notarized by Apple. Open it and drag Cladonia to Applications. It needs macOS 12 or later, and does not update itself yet.
- **iOS**: later.

## Documentation

- [docs/app.md](docs/app.md): what the app does, platform by platform.
- [docs/protocol.md](docs/protocol.md): what it expects from the server (pairing, routes, payloads, delivery).
- [docs/releasing.md](docs/releasing.md): how a version is released, on GitHub and Zapstore.

## Development

Requirements: Flutter 3.50.2 (the version CI uses), and for each platform its usual tools (Android Studio or the Android SDK with Java 17, Xcode for macOS, Visual Studio with its C++ desktop workload for Windows). On Linux, the build also needs the GTK 3 and libsecret development packages: `sudo apt-get install clang cmake ninja-build pkg-config libgtk-3-dev libstdc++-12-dev libsecret-1-dev` on Debian or Ubuntu.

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

## Adding a Nostr client

On a computer, notifications open in a client chosen from [assets/clients.json](assets/clients.json). Android does not read this file: there, the system asks which app opens `nostr:` links. To add a client, add an entry to the file:

```json
{
  "id": "example",
  "name": "Example",
  "links": {
    "web": {
      "event": "https://example.com/e/{nevent}",
      "article": "https://example.com/a/{naddr}",
      "live": "https://example.com/live/{naddr}",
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
- `article` (optional) holds `{naddr}`, the address of an article (NIP-23), for a client that shows articles. Without it, an article opens on njump.me.
- `live` (optional) holds `{naddr}` too, the address of a live (NIP-53), for a client that plays lives. Without it, a live opens on zap.stream.
- `messages` (optional) opens the client's private messages, and `home` (optional) the client itself, for a private message when there is no `messages`.
- Give the source of each link format (a route in the client's code, or its documentation) in the pull request. `flutter test` checks the file's shape.

## License

MIT, see [LICENSE](LICENSE). The Atkinson Hyperlegible Next and Mono fonts are under the SIL Open Font License, see [assets/fonts/OFL.txt](assets/fonts/OFL.txt).
