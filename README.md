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

Texts live in `lib/l10n/app_en.arb` and `app_fr.arb`; `flutter pub get` generates the Dart code in `lib/l10n/generated`.

The launcher icons come from the SVGs in `assets/icon`, drawn from the website's mark. After changing one, run `tool/app_icons.sh` (it needs `rsvg-convert`, from `brew install librsvg`).

## Nostr clients

On a computer, notifications open in a client chosen from [assets/clients.json](assets/clients.json) (on Android, the system asks which app opens `nostr:` links). To add a client, add an entry there:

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

- `links` holds `web`, which works everywhere, and the platforms where the client has its own app: `android`, `ios`, `macos`, `windows`, `linux`. The app tries the platform's links first, then the web's.
- `event` holds `{nevent}`, `{note}` or `{hex}` (the event id in hex), whichever the client reads. The `nevent` carries the relay where the event was written.
- `messages` (optional) opens the client's private messages, and `home` (optional) the client itself, for a private message when there is no `messages`.
- Give the source of each link format (a route in the client's code, or its documentation) in the pull request. `flutter test` checks the file's shape.

## License

MIT, see [LICENSE](LICENSE). The Atkinson Hyperlegible Next and Mono fonts are under the SIL Open Font License, see [assets/fonts/OFL.txt](assets/fonts/OFL.txt).
