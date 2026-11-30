# Cladonia: Nostr Notifications

The app that shows what reaches your Nostr key on [Cladonia](https://cladonia.net), and opens each event in the client you chose. It is not a Nostr client, and it holds no Nostr key: a device joins a key by scanning a pairing code from the website, and everything it receives is encrypted for the device alone.

Status: in development. The first version targets Android (UnifiedPush, through Zapstore) and macOS. iOS, Windows and Linux come after.

- [docs/app.md](docs/app.md): what the app does, platform by platform.
- [docs/protocol.md](docs/protocol.md): what it expects from the server (pairing, routes, payloads, delivery).

## Development

Requirements: Flutter 3.50.1 (the version CI uses), and for each platform its usual tools (Android Studio or the Android SDK with Java 17, Xcode for macOS).

```sh
flutter pub get
flutter run -d macos
```

Checks, as CI runs them:

```sh
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
```

Texts live in `lib/l10n/app_en.arb` and `app_fr.arb`; `flutter pub get` generates the Dart code in `lib/l10n/generated`.

The launcher icons come from the SVGs in `assets/icon`, drawn from the website's mark. After changing one, run `tool/app_icons.sh` (it needs `rsvg-convert`, from `brew install librsvg`).

## License

MIT, see [LICENSE](LICENSE). The Atkinson Hyperlegible Next and Mono fonts are under the SIL Open Font License, see [assets/fonts/OFL.txt](assets/fonts/OFL.txt).
