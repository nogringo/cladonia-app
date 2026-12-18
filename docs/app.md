# Cladonia notification app

Status: draft, 2026-11-30. What the app expects from the server is in [protocol.md](protocol.md).

The goal: the best Nostr app to receive notifications. It shows what reaches a member key on Cladonia, opens each event in the client the user chose, and lets a key without an account join. It does not replace the user's Nostr client: it has no feed, and nothing is posted from it.

Its name is "Cladonia" under the icon, and "Cladonia: Nostr Notifications" on store listings, so that searches for Nostr and notifications find it.

## 1. Principles

- **Open source**, under the MIT license, in a public repository: it is what people install on their devices. Builds are reproducible where the platform allows it, starting with Android, so anyone can check that the published app comes from the published code.
- **Logs in like a Nostr client.** A key is added by logging in with it (a NIP-46 remote signer, nsec, ncryptsec and, on Android, a NIP-55 signer app such as Amber), or by pairing from the website ([protocol](protocol.md#2-pairing)). The app keeps what it is given in the system's secure storage: keeping keys safe is their owner's business, as in any client. The service never decrypts anything: the app decrypts direct messages itself, on the device, for the keys it logged in with. A key paired from the website gets "New private message", with no sender.
- **Several accounts** from the first version: each notification says which key it concerns.
- **Nothing readable on the way**: every payload is encrypted for the device and padded to one size ([protocol](protocol.md#5-payloads)).

## 2. Platforms

| Platform | Delivery ([protocol](protocol.md#6-delivery)) | Distribution | When |
|---|---|---|---|
| Android | UnifiedPush; without a distributor, the Cladonia connection in a foreground service | Zapstore, then Play Store (an FCM build) and F-Droid | First version |
| macOS | Cladonia connection | A disk image on GitHub releases, signed with Developer ID and notarized, then cladonia.net with updates through Sparkle; Mac App Store later | First version |
| iOS | APNs, decrypted by a notification service extension | App Store | Later |
| Windows | Cladonia connection | An installer and a zip on GitHub releases, then cladonia.net | First version |
| Linux | Cladonia connection | An AppImage and an archive on GitHub releases, then cladonia.net | First version |

Zapstore releases are signed with the maintainer's personal Nostr key: Zapstore shows users who among the people they follow trusts the publisher, and a key with a social graph makes that trust meaningful. The key signs from a remote signer at release time, never from CI. Changing it later would start a new Zapstore listing, so it stays.

A computer has no battery to spare, and Linux has no push service at all, so on a computer the app keeps its own connection with Cladonia while it runs, like Signal Desktop. On Android, that connection needs a foreground service with a permanent notification, which is why UnifiedPush comes first there.

## 3. Stack

Flutter: one code for the five platforms, compiled to native code. Native code only where a platform requires it: the iOS notification service extension in Swift, and the Android parts the plugins do not cover, in Kotlin. Mobile push goes through maintained plugins (UnifiedPush's own, and Firebase's for the Play Store build). RFC 8291 decryption is written once in Dart, and once more in Swift for the iOS extension.

## 4. First version

1. **Accounts**:
   - Adding one: log in with the key, and the app pairs at once ([protocol](protocol.md#9-logging-in-and-joining)); or scan the QR code the website shows, or open its `cladonia://` link on the same device. Each account shows with the name and picture of its kind 0.
   - Joining: a key without an account sees the invitations it received, to accept or decline, and the access request form with the state of its request. It is notified when an account invites it, when its account opens, and when its request is refused ([protocol](protocol.md#9-logging-in-and-joining)).
   - Access requests: when a key logged in here is an operator of the server, a card on the home screen counts the requests that wait, and Settings leads to them at any time. The Access requests screen lists who asks, with their profile and message, oldest first, to accept or refuse (a refusal asks first), and the last requests answered below ([protocol](protocol.md#10-access-requests)). A key paired from the website has no session here, so its operator answers on the website.
2. **Notifications**: "Alice replied: ...", "Alice zapped 1,000 sats: ...", "Private message from Alice: ...". They are grouped by account, then by thread or conversation: the events of one thread, or the private messages of one conversation (its participants), make one notification that counts and lists them. The sender's profile picture shows with each, unless pictures are turned off on the device, which then loads none. A notification offers to mute its account and its thread ([protocol](protocol.md#4-settings-and-mutes)). A direct message offers to mute its sender once the app knows it, and to delete it when it is a gift wrap the app decrypted and the notification stands for that message alone. A reply, a mention, a reaction, a repost or a kind 4 alone in its notification also offers to report it as spam when one of its keys is logged in here.
   - A direct message is read from the service, still encrypted ([protocol](protocol.md#7-history)), and decrypted with the key's login: a private key at once, a signer app or a remote signer within 5 seconds. A NIP-17 message is trusted only when its seal is signed by the author its rumor names. The app shows nothing for the copy of a message the key sent itself, for a message dated more than an hour before it arrived (written again from an archive), for anything but a chat message, a file message, a reaction, a kind 4 or an email, or for a gift wrap that decrypts to no valid seal and rumor (a mail client wraps its labels to their author without a seal). Only a message the app could not decrypt (no login, a signer that refuses or does not answer) shows as a private message without its sender or text.
   - The service cannot see who wrote a gift wrap, so the app applies the key's senders setting and its muted accounts itself, once it decrypted the message ([protocol](protocol.md#4-settings-and-mutes)). A message from a sender they leave out shows nothing, as the service does for public events. Emails pass the senders setting, since mail from strangers is the rule, but not the mutes. The app keeps the filter it last read, asks the service again at most every 30 seconds with its `ETag`, and uses what it kept while the service cannot be reached. Until it read one, everyone passes.
   - Removing a reply, a mention, a reaction, a repost, a zap or a kind 4 moves it out of the inbox of each of its keys paired here, into the key's trash on the server, with the device's credential and no signature ([protocol](protocol.md#11-writing-on-the-relay)). The trash keeps it 30 days, and the website lists it there to restore or delete at once.
   - Deleting a direct message moves its gift wrap to the trash the same way. When one of its keys is logged in here, the app also signs a kind 5 that names the gift wrap's id, the only id a relay holds (NIP-59 lets the key in its `p` tag delete it), for the relays of the key's kind 10050 where the sender may have left the same wrap, but not for the server's relay, where it would bypass the trash. A kind 4 belongs to its author (NIP-09), so the app offers to remove it from the inbox instead.
   - Reporting an event as spam removes it, mutes its author for its keys, then publishes a report (NIP-56) signed with the key's login on the server's relay, whose operators read it, and on the reporter's write relays. A zap is not reported: its receipt is signed by the zapped key's LNURL server, not by the zapper it names. The event stays on other relays: no one but its author can delete it there (NIP-09). Android shows three actions at most, so the notification leaves removing alone to the list.
   - What was seen on one device leaves the others ([protocol](protocol.md#12-seen-on-another-device)). A tap on a notification, or one of its actions, tells the service which events it stood for, and the app's list, once in front, tells it that everything up to its newest was seen. The key's other devices then take off their screen each notification whose events were all seen, and a computer drops them from its unread count. A device that could not be reached learns it from the history when it connects again, and notifies nothing of what was seen meanwhile. A notification dismissed without being opened stays on the other devices.
   - When the message cannot be read (a key paired from the website, a signer that does not answer, a message the service no longer has), it shows as "New private message", with no sender. Android shows a notification's content on a locked screen only when its settings allow private content.
   - A reaction in a private conversation (a NIP-17 kind 7) shows as "Alice reacted to a private message", with the reaction, only when the key's Reactions setting is on: the service cannot tell it from a message, so the app reads that setting itself when one arrives, and treats it as off when it cannot read it. The reactions of one conversation make one notification. It opens like a direct message.
   - An access request, for a key of the server's operator, shows as "Alice asks for an account", with the request's message ([protocol](protocol.md#10-access-requests)). A member who follows the key sees the same title, and that they can sponsor it.
   - An article of an account the key follows shows as "Alice published an article", with its title and its summary, or the start of its text made plain when it has no summary ([protocol](protocol.md#13-articles-of-followed-accounts)). It offers to mute its author. Cladonia stores no copy of it, so there is nothing to remove from an inbox or to report.
   - An email ([Nostr Mail](https://openspecs.uid.ovh/spec/npub1kg4sdvz3l4fr99n2jdz2vdxe2mpacva87hkdetv76ywacsfq5leqquw5te/nostr-mail-core), a gift-wrapped kind 1301) shows as "Email from Alice", with its subject and the start of its text, read from its MIME: encoded headers, the text part, or the HTML part made plain. Mail from outside Nostr comes signed by a bridge, so it shows the name or address of its From header instead, with no picture. An email too large to travel inline, stored on Blossom, shows its sender only: the app does not download it. The emails of one sender make one notification that lists their subjects. The Private messages switch covers them, since the service cannot tell them apart.
3. **Opening**: a tap opens the event in the chosen client, through a `nostr:` link (NIP-21).
   - On Android, the system lists the apps that open `nostr:` links, and the choice is remembered.
   - Elsewhere, the app holds a list of known clients with the link format of each on each platform, kept in the repository so that anyone can add one ([assets/clients.json](../assets/clients.json)), plus a custom format and a web viewer (njump.me by default). On iOS, several apps may claim `nostr:` and the system does not say which one opens, hence the list.
   - Until the user chooses, an event opens in the app that claims `nostr:` links, when the system names one, and on the web viewer otherwise. An event the chosen client cannot open (its app is missing, say) opens on the web viewer.
   - An article opens by its address (an `naddr`), which stays the same when its author edits it. A client's formats name a link for articles only when the client shows them, and so may a custom format: an article opens on the web viewer otherwise.
   - A direct message opens the client's messages screen when its format has one, and the client itself otherwise. No link format names a conversation, and a gift wrap id means nothing to another client. An email opens Nmail, the Nostr Mail client, by its app id since it claims no link, and [app.nostrmail.org](https://app.nostrmail.org) when it is not installed. An access request opens the Access requests screen when one of its keys is logged in here, and the website's administration page in the browser otherwise. A request the member can sponsor opens the website's sponsorship page.
4. **Settings** of each account: types, with the articles of followed accounts once the server watches them, senders, mutes and crowded threads ([protocol](protocol.md#4-settings-and-mutes)), shared by every device of the key. The client choice belongs to the device.
5. **History**: the last 7 days from the server ([protocol](protocol.md#7-history)), merged with what the device received. After a time offline, what was missed shows as one notification ("12 new notifications") instead of twelve.
   - The list has a heading for each day. The reactions, reposts or zaps that one note received in a day make one row ("Alice, Bob and 3 others reacted"), which lists them on a tap, so that a popular note does not bury the replies. A mark on each sender's picture says what they did.
   - What arrived since the user last left the app shows in bold with a dot. Opening the app clears its notifications from the system's list, since the list now shows them.
   - With several accounts, each row shows the picture and name of the account it concerns, and chips above the list show one account's notifications.
   - Its direct messages are decrypted like notifications, one at a time, from the events the history holds. A message the notification already decrypted comes in decrypted. What the app read stays on the device with the list, so the signer is asked once per message; the messages that must not show (see above) stay out of the list for good. After three failures in a row, the signer is left alone until the next refresh.
   - A long press, or a right click, on a row offers its mutes, on a gift wrap the app decrypted, to delete it after a confirmation, and on any other event, to remove it from the inbox at once or, unless it is a zap and when one of its keys is logged in here, to report it as spam after a confirmation. What is deleted, removed or reported from the list or from its notification leaves the list at once, or when the app next comes to the front. After a removal or a deletion from the list, an Undo brings it back out of the trash, unless the inbox has no room left for it.
6. **Health**: when the last notification arrived, the channel in use (the UnifiedPush distributor, or the Cladonia connection), and a button that sends a test notification. A warning shows when delivery is at risk: Android battery optimization on, or no distributor installed.
   - Relay lists: for each member key logged in here, the app reads its kind 10002 and its kind 10050 where the key publishes ([protocol](protocol.md#8-server-addresses-and-profiles)). When one does not name Cladonia, little of what is addressed to the key reaches it, so a card on the home screen offers to add it: a dialog shows each list as it will be (the list found, plus the key's inbox relay as a read relay, the root when the inbox path is off, or `/dm`), the key's login signs it, and the app publishes it on Cladonia's relay, on the relays where lists are looked up and on the key's write relays. A list no relay answered for is left alone, since the new one could replace a list the app did not see. A key paired from the website has no login here: the website's relays page does the same for it.
7. **Devices**: the devices of each key, with an action to remove one.
8. **Computers**: an icon in the menu bar or the system tray with the unread count, launch at login, and no window needed.
9. **Languages**: English and French, like the website. The app follows the system's language unless one is chosen in its settings, and its notifications follow that choice too.

Later: the notes of accounts chosen one by one and the replies in followed threads, once the server subscribes to other relays for them, then hashtags and keywords; on Android, Pokey's `com.shared.NOSTR` broadcast, so that apps listening to it work with this one too.

## 5. Against Pokey

Pokey (KoalaSat, Android, MIT) is the reference among Nostr notification apps: a background service connected to the user's inbox relays, Amber, AUTH, Tor, several accounts, detailed settings, mutes, subscriptions to an account, a thread, a hashtag or a search term, and a broadcast to other apps. Its latest version is v0.2.5-beta, from July 2025.

| | Pokey | Cladonia |
|---|---|---|
| Platforms | Android | Android, macOS, Windows and Linux, then iOS |
| Mobile battery | A connection always open, with a permanent notification | Push through UnifiedPush; a connection only without a distributor |
| Sources | Every inbox relay of the user | Cladonia only; the app and the website check that the key's relay lists name it, and add it on request |
| Settings | On each device | On the server, shared by every device of the key |
| Filters | Mutes, crowded threads | Mutes, crowded threads, web of trust |
| What a push service sees | Nothing: no push service | An encrypted payload of fixed size |
| History | Not yet | 7 days, from the server |
| Actions in a notification | Mute an account | Mute an account or a thread |
| Followed accounts and threads | Yes | The articles of every followed account; chosen accounts and threads later |
| Hashtags and search terms | Yes | Later |
| Private mute list | Applied | Not applied: Cladonia cannot read it |
| Tor | Built in | No |
