# Changelog

All notable changes to the app are listed here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- A notification when an account you follow starts a live: "Alice went live", with its title and its summary. It arrives within about 5 minutes of the start, once, even if the stream drops and comes back within the hour. Lives streamed through zap.stream, streamstr, Shosho, Let's Fo Live and StreamRoad count, and so do those the account signs itself; a live that a stranger publishes in its name does not. A switch in each account's settings, "Lives from accounts you follow", turns them off. A tap opens the live in your client when it plays lives, and on zap.stream otherwise. This needs the server's next version, and each device needs this version of the app.

### Fixed

- On Android, when a UnifiedPush distributor is installed and Cladonia keeps its own connection all the same, the Delivery screen now says why: the distributor had no network, waits for you to do something in it, asks for a VAPID key, dropped Cladonia's registration, did not answer, or gave an address Cladonia cannot post to. Until now the screen only showed the connection. Cladonia also asks the distributor again each time you come back to the app, where it used to wait for the next start.
- The Delivery screen now also shows the card that offers to add Cladonia to an account's relay lists, which was only on the home screen: without Cladonia in them, delivery works and there is little to deliver.
- On Android, a test notification sent through UnifiedPush now says what became of it: accepted by the push server of your distributor, refused with its error, left without an answer, or sent to an address it no longer knows. Until now, a refused test looked the same as one that was late. This needs the server's next version; until then, the test works as before.
- With a signer app or a remote signer, deleting a message, reporting spam or adding Cladonia to your relay lists no longer fails when you take more than 10 seconds to approve. The dialog says that your signer is waiting for you, for as long as you need, and Cancel gives up. The buttons of a notification still wait 10 seconds: they run without the app on screen.

## [0.12.0] - 2026-12-18

### Added

- A notification when an account you follow publishes an article: "Alice published an article", with its title and its summary. Cladonia looks for the articles of the accounts you follow on the relays where they publish, so one arrives within about 5 minutes, once, and its later edits notify nothing. A switch in each account's settings, "Articles from accounts you follow", turns them off, and muting an account from the notification covers its articles. A tap opens the article in your client when it shows articles, and on njump.me otherwise; a custom link can name a format for articles. Each device needs this version.

### Fixed

- The home screen said "Nothing in the last 7 days" when the 50 newest entries of the history were all private messages the app hides, such as the labels a mail client writes while you sort your mailbox. The app now reads the older pages until something shows, and says there is nothing only once it has read them all. With an account selected that has nothing in the pages read so far, "Show older notifications" stays in reach.

## [0.11.0] - 2026-12-18

### Added

- A notification seen on one device leaves the others. Tap it on your computer, or open the app there, and it goes from your phone too, and from the unread count of your other computers. A computer that was asleep does not notify, when it wakes, what you saw elsewhere meanwhile. A notification you dismiss without opening it stays on your other devices. Each device needs this version.

## [0.10.0] - 2026-12-18

### Added

- A card on the home screen when the relay lists of a key (kind 10002 and kind 10050) do not name Cladonia, which is why little reaches it and nothing is notified. "Add Cladonia" shows the lists as they will be, has the key sign them and publishes them. A signer app or a remote signer is asked for these two kinds at login; with a login made before this version, the signer asks when the lists are signed, or refuses until the key logs in again.

### Changed

- The macOS disk image window is a little taller, and its arrow is lighter, in the green of the icon, and centered between Cladonia and Applications.

## [0.9.0] - 2026-12-17

### Added

- On macOS, Windows and Linux, the remote signer login offers "Open in a signer app" when an app such as Peridot opens `nostrconnect://` links, so the link no longer has to be copied into it.

### Changed

- The macOS disk image opens on a window laid out for the install: Cladonia on the left, an arrow, and Applications on the right.
- A remote signer shows the Cladonia icon next to the app's name, as it now comes with the connection request.
- When a signer refuses the login and says why, the error gives its reason, such as "Permission denied for sign_event:27235".
- The remote signer login shows a spinner while it waits for the signer.
- On macOS, Windows and Linux, the ways to add an account open in a dialog, instead of a sheet that rose from the bottom of the window.

### Fixed

- In a small window, such as the one the macOS app opens with, the remote signer login hid the bunker address field below the visible part of the dialog, leaving its heading with nothing under it. The field now opens from "I have a bunker address", with its own Connect button, and the dialog scrolls to it.
- On macOS, a dialog dimmed the window except its title bar, which stayed light above it.

## [0.8.0] - 2026-12-15

### Added

- A macOS version: each GitHub release has a disk image, signed and notarized by Apple, for Macs with macOS 12 or later.
- A Windows installer next to the zip in each GitHub release. It installs the app for the current user, without administrator rights, and adds it to the Start menu. Before an update or an uninstall it quits the app if it is running, and the uninstaller removes the launch at login and the `cladonia://` links the app registered.
- A Linux AppImage next to the archive in each GitHub release, with the same requirements. Launch at login and `cladonia://` links name the AppImage file, so move it where you keep it, then start it once from there.

## [0.7.0] - 2026-12-06

### Added

- You are notified when someone you follow asks for a Cladonia account and you have an invitation to use. A tap opens the website's sponsorship page, where you can sponsor them.

## [0.6.0] - 2026-12-04

### Added

- Windows and Linux versions: each GitHub release has a zip for Windows and an archive for Linux, both for x64 computers.
- On Windows and Linux, closing the window keeps the app running in the system tray. A badge on the tray icon shows when notifications are waiting, and its menu opens the window, turns on launch at login or quits the app. Launched at login, the app starts in the tray, without its window.
- On Windows and Linux, the website's `cladonia://` pairing links open the app. It registers itself for them each time it starts, which on Linux also adds it to the applications menu.
- On Linux, the app keeps its keys in the Secret Service (GNOME Keyring or KWallet), which must be running. The tray icon needs libayatana-appindicator and a desktop that shows tray icons (on GNOME, the AppIndicator extension). Without a tray icon, closing the window quits the app.
- You can delete a private message (NIP-17), a reaction to one or an email, from its notification or from its row in the list (long press or right click), after a confirmation. It goes to your trash on Cladonia for 30 days, and Undo brings it back. When your account is logged in to the app, the app also signs a deletion for your other private message relays, so your Nostr apps no longer receive it from them. Your signer is asked to sign deletions (kind 5) and relay logins (kind 22242), which it may not have allowed yet.
- You can mute the sender of a private message, of a reaction to one or of an email from a Nostr account, from its notification or its row in the list.
- You can remove a reply, a mention, a reaction, a repost, a zap or an old-style private message (kind 4) from your inbox on Cladonia, from its row in the list. It goes to your trash on Cladonia for 30 days: Undo brings it back, and so does the Trash page on the website. Copies on other relays stay. Nothing is signed, so this works for an account paired from the website too.
- You can report any of them but a zap as spam, from its notification or from its row in the list: the app removes it from your inbox, mutes its author and publishes a report (NIP-56) that reaches Cladonia's moderators and your relays. Your signer is asked to sign reports (kind 1984), which it may not have allowed yet.

### Changed

- "Who can notify you" and your muted accounts now apply to private messages, for accounts logged in to the app: a message from someone they leave out no longer notifies you or shows in the list. Emails still come from anyone, except muted accounts. Cladonia cannot see who sends a private message, so the app applies the filter itself. This needs a server that provides the filter; until then, every message gets through as before.

## [0.5.0] - 2026-12-04

### Added

- Server operators can answer access requests in the app. A card on the home screen counts the pending requests, and the Access requests screen shows who is asking and their message, to accept or refuse, with the requests already answered below. A tap on a request's notification opens it. This needs the operator's key to be logged in to the app; a key paired from the website still answers on the website.
- Custom emojis (NIP-30) show as images in the list, in reactions, notes, zap messages and private messages, unless pictures are turned off. This needs a server that sends them; notifications still show the shortcode, such as `:purple:`.

### Changed

- A `nostr:` link in a note's text now shows as `@name` when it points to a key, and as a shortened code when it points to a note, in the list and in notifications, instead of the whole link.
- Private messages have their own badge in the list, a speech bubble, so they no longer look like emails.

## [0.4.0] - 2026-12-02

### Added

- Server operators are notified of each access request, with who is asking and their message. A tap opens the website's administration page to answer it.
- What arrived since you last left the app shows in bold, with a dot, in the list. Opening the app clears its notifications from the system.
- The reactions, reposts and zaps a note received in one day are grouped into a single row in the list, such as "Alice, Bob and 3 others reacted". A tap lists each of them.
- With several accounts, chips above the list filter the notifications by account, and each row shows the picture and name of the account it concerns.

### Changed

- The list has a heading for each day, and each row shows its time next to its title. A mark on each picture shows what happened: a reply, a mention, a reaction, a repost, a zap or a message.
- The Delivery screen moved into the settings, and the accounts button shows the accounts' pictures.

### Fixed

- In the list, an email with a long subject hid the start of its text, so emails on the same subject looked identical. The subject and the text now have a line each.
- The names and pictures of your accounts, and of the people who send you private messages, could be missing. The app now also looks on the relays where each person says they publish, and no longer waits for a relay that does not answer.

## [0.3.0] - 2026-12-01

### Added

- Reactions to private messages now notify you, with who reacted and how, if reactions are turned on for the account. This works for accounts logged in to the app.
- Emails sent with Nostr Mail now show their sender, their subject and the start of their text, for accounts logged in to the app. The emails of one sender are grouped into one notification, and a tap opens Nmail, or its web app when it is not installed.

### Fixed

- Labels from a Nostr mail app (read, folder, star) could show as "New private message" for accounts logged in to the app. Anything the app decrypts that is not a private message, a reaction or an email no longer notifies you or shows in the list.

## [0.2.0] - 2026-12-01

### Added

- Private messages now show who wrote them and what they say, in notifications and in the list, for accounts logged in to the app. The app decrypts them on your device: Cladonia still cannot read them. A signer app or a remote signer you logged in with before this version may ask for permission once.

### Fixed

- Your own messages sent from another app, and old messages copied to Cladonia again, showed as new private messages. For accounts logged in to the app, they no longer notify you or show in the list.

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
- Settings for each account: which types notify you, who can notify you (everyone, the people you follow, or them and the people they follow), muted accounts and threads, and crowded threads. Mute an account or a thread right from a notification.
- The notifications of the last 7 days, and a single summary of what arrived while the phone was offline.
- Delivery through UnifiedPush, or through the app's own connection when no distributor is installed. The Delivery screen shows the channel in use and the last notification received, and sends a test notification.
- No account yet? Ask for one or accept an invitation from the app, and get notified once your account is open.
- English and French, following the system's language or the one chosen in the settings.

[Unreleased]: https://github.com/nogringo/cladonia-app/compare/v0.12.0...HEAD
[0.12.0]: https://github.com/nogringo/cladonia-app/compare/v0.11.0...v0.12.0
[0.11.0]: https://github.com/nogringo/cladonia-app/compare/v0.10.0...v0.11.0
[0.10.0]: https://github.com/nogringo/cladonia-app/compare/v0.9.0...v0.10.0
[0.9.0]: https://github.com/nogringo/cladonia-app/compare/v0.8.0...v0.9.0
[0.8.0]: https://github.com/nogringo/cladonia-app/compare/v0.7.0...v0.8.0
[0.7.0]: https://github.com/nogringo/cladonia-app/compare/v0.6.0...v0.7.0
[0.6.0]: https://github.com/nogringo/cladonia-app/compare/v0.5.0...v0.6.0
[0.5.0]: https://github.com/nogringo/cladonia-app/compare/v0.4.0...v0.5.0
[0.4.0]: https://github.com/nogringo/cladonia-app/compare/v0.3.0...v0.4.0
[0.3.0]: https://github.com/nogringo/cladonia-app/compare/v0.2.0...v0.3.0
[0.2.0]: https://github.com/nogringo/cladonia-app/compare/v0.1.1...v0.2.0
[0.1.1]: https://github.com/nogringo/cladonia-app/compare/v0.1.0...v0.1.1
[0.1.0]: https://github.com/nogringo/cladonia-app/releases/tag/v0.1.0
