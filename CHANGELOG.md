# Changelog

All notable changes to the app are listed here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- Windows and Linux: each GitHub release now has a zip for Windows and an archive for Linux, both for x64 computers. As on a Mac, closing the window keeps the app running in the system tray, where a badge on its icon says that notifications wait and its menu opens the window, turns on the launch at login or quits the app. Launched at login, it starts in the tray, without its window. The website's `cladonia://` pairing links open the app, which registers itself for them each time it starts. On Linux, this also adds it to the applications menu. The app keeps its keys there in the Secret Service (GNOME Keyring or KWallet), which must be running, and its tray icon needs libayatana-appindicator and a desktop that shows tray icons (on GNOME, the AppIndicator extension). Without them, closing the window quits the app.
- A private message can be deleted, from its notification or from a long press on it in the list (after a confirmation). The app signs the deletion with your account and sends it to the Cladonia relay and to your private message relays, so your Nostr apps stop showing it. Your signer is asked to sign deletions (kind 5) and relay logins (kind 22242), which it may not have allowed yet.
- A private message's notification and its row in the list offer to mute its sender.

### Changed

- The "Who can notify you" setting now applies to private messages on a device where the account is logged in: a message from someone outside it no longer notifies, nor shows in the list. The same goes for muted accounts. Cladonia cannot see who sends a private message, so the app reads the whole filter and sorts the messages itself. Emails still come from anyone, but not from muted accounts. It needs a server that gives the filter; until then, everyone gets through as before.

## [0.5.0] - 2026-12-04

### Added

- The operator of a Cladonia server answers access requests in the app: a card on the home screen counts the requests that wait, and the Access requests screen shows who asks and their message, to accept or refuse, with the requests already answered below. A tap on a request's notification opens it. It needs the operator's key logged in in the app; a key paired from the website still answers on the website.
- Custom emojis (NIP-30) show as their pictures in the list, in reactions, notes, zap messages and private messages, unless pictures are turned off. It needs a server that sends them; notifications still show the shortcode, such as `:purple:`.

### Changed

- A `nostr:` link in a note's text shows as `@name` when it names a key, and as a shortened code when it points to a note, in the list and in notifications, instead of the whole link.
- A private message has its own badge in the list, a speech bubble, so it no longer looks like an email.

## [0.4.0] - 2026-12-02

### Added

- The operator of a Cladonia server is notified of each access request, with who asks and their message. A tap opens the website's administration page, where the request is answered.
- The list shows what arrived since you last left the app, in bold with a dot. Opening the app clears its notifications from the system's list.
- The reactions, reposts and zaps that one note received in a day make one row in the list, such as "Alice, Bob and 3 others reacted". A tap lists each of them.
- With several accounts, chips above the list show the notifications of one account, and each row shows the picture and name of the account it concerns.

### Changed

- The list has a heading for each day, and each row shows its time beside its title. A mark on each picture says what happened: a reply, a mention, a reaction, a repost, a zap or a message.
- The Delivery screen moved into the settings, and the accounts button shows their pictures.

### Fixed

- In the app's list, an email with a long subject hid the start of its text, so emails on one subject looked the same. The subject and the text now have a line each.
- The names and pictures of your accounts, and of the people who send you private messages, could be missing. The app now also looks on the relays where each person says they publish, and no longer waits for a relay that does not answer.

## [0.3.0] - 2026-12-01

### Added

- Reactions to private messages notify you when you turned on reactions for the account, with who reacted and how, for the accounts you logged in with in the app.
- Emails from Nostr Mail show who sent them, their subject and the start of their text, for the accounts you logged in with in the app. The emails of one sender gather in one notification, and a tap opens Nmail, or its web app when it is not installed.

### Fixed

- Labels from a Nostr mail app (read, folder, star) could show as "New private message" on the accounts you logged in with in the app. Anything the app decrypts that is not a private message no longer notifies you or shows in the list.

## [0.2.0] - 2026-12-01

### Changed

- Private messages show who wrote them and what they say, in notifications and in the app's list, for the accounts you logged in with in the app. The app opens them on your phone: Cladonia still cannot read them. A signer app or a remote signer you logged in with before this version may ask once to allow it.
- Your own messages sent from another app, and old messages copied to Cladonia again, no longer notify you or show in the list.

## [0.1.1] - 2026-12-01

### Fixed

- Logging in with Amber failed with "The signer app returned no key", even after accepting in Amber.

## [0.1.0] - 2026-12-01

First release, for Android.

### Added

- Log in with a NIP-55 signer app such as Amber, a NIP-46 remote signer, an nsec or an ncryptsec, or pair a key from the link or QR code shown on cladonia.net.
- Several accounts on one phone, each shown with its Nostr name and picture, and the devices it is paired with.
- Notifications for replies, mentions, zaps, reactions, reposts and private messages, grouped by thread or conversation, with the sender's name and picture. Profile pictures can be turned off.
- A tap opens the event in the Nostr app you choose.
- Settings for each account: which types notify, who can notify you (everyone, the people you follow, or them and the people they follow), muted accounts and threads, and crowded threads. Mute an account or a thread right from a notification.
- The notifications of the last 7 days, and a single summary for what arrived while the phone was offline.
- Delivery through UnifiedPush, or through the app's own connection when no distributor is installed. A delivery screen shows the channel in use and the last notification received, and sends a test notification.
- No account yet? Ask for one or accept an invitation from the app, and get notified when your account opens.
- English and French, following the system's language or the one chosen in the settings.

[Unreleased]: https://github.com/nogringo/cladonia-app/compare/v0.5.0...HEAD
[0.5.0]: https://github.com/nogringo/cladonia-app/compare/v0.4.0...v0.5.0
[0.4.0]: https://github.com/nogringo/cladonia-app/compare/v0.3.0...v0.4.0
[0.3.0]: https://github.com/nogringo/cladonia-app/compare/v0.2.0...v0.3.0
[0.2.0]: https://github.com/nogringo/cladonia-app/compare/v0.1.1...v0.2.0
[0.1.1]: https://github.com/nogringo/cladonia-app/compare/v0.1.0...v0.1.1
[0.1.0]: https://github.com/nogringo/cladonia-app/releases/tag/v0.1.0
