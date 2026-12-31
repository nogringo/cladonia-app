# What the app expects from the server

Status: 2026-12-31, payload version 4. This is the contract between the app and Cladonia's notification service, as the server implements it. The server's code is not public yet, so this page is the reference for anyone who reads or changes the app.

## 1. What sends a notification

An event notifies a key when the key has an open account on Cladonia and at least one device, the event is stored for the first time on any path but `/private`, it names the key in a `p` tag, the key is not its author and the write did not come on a connection authenticated as that key, the key may read it, it is of a type the key turned on and passes the key's filters (section 4), and it is dated at most one hour before it arrived (two days and one hour for a gift wrap, which NIP-59 dates up to two days back).

| Type | Events | Default |
|---|---|---|
| `reply` | Kinds 1 and 1111 whose parent has the key as author | On |
| `mention` | The other kinds 1 and 1111 | On |
| `reaction` | Kind 7 | Off |
| `repost` | Kinds 6 and 16 | Off |
| `zap` | Kind 9735: sender and message from the zap request, amount from `bolt11` | On |
| `dm` | Kinds 1059 and 4 | On |

Other types never come from an event: `summary`, sent once a minute when a burst was held back (section 6), `test`, sent when the device asks for one, the three of joining, sent to a key without an account (section 9): `invitation`, `welcome` and `refusal`, `request`, sent to the operator's keys, `vouch`, sent to a member who follows a key that asks for an account (section 10), and `seen`, which shows nothing and takes off the screen what the key saw on another device (section 12). Two types come from an event that does not name the key: `article`, for an article of an account the key follows (section 13), and `live`, for a live it hosts (section 14), which the service reads on other relays. The service never decrypts anything: a gift wrap arrives with no sender, and a kind 4 with its sender but not its content.

## 2. Pairing

A key logged in on the website asks for a pairing code, which the website shows as a QR code and as a link:

```
cladonia://pair?code=<code>&api=<origin>
```

- `code`: 16 random bytes in unpadded base64url, single use, valid 10 minutes.
- `api`: the website's origin, URL-encoded (`https%3A%2F%2Fcladonia.net`). The API lives under `<origin>/api`.

The app logged in as the key asks for a code itself (section 9), and uses it at once.

The app pairs with `POST <origin>/api/device/pair`:

```json
{
  "code": "...",
  "platform": "android",
  "name": "Pixel 9",
  "channel": "unifiedpush",
  "endpoint": "https://push.example/abc",
  "public_key": "...",
  "auth_secret": "...",
  "payload_version": 4
}
```

- `platform`: `android`, `ios`, `macos`, `windows` or `linux`.
- `name`: 1 to 64 characters, shown in the device lists.
- `channel`: `unifiedpush` or `connection` (section 6). `endpoint` is only for `unifiedpush`, may be left out until the distributor gives one, and must be a public HTTPS URL of at most 2,048 bytes.
- `public_key`: the device's P-256 public key, uncompressed (65 bytes starting with `0x04`), in unpadded base64url.
- `auth_secret`: 16 random bytes, in unpadded base64url.
- `payload_version`: the newest payload version the app reads (section 5), 1 when left out. The service sends the device nothing newer.

A device that already has a credential sends it in `Authorization: Bearer <credential>`: the key is added to that device, and the registration replaces the stored one. The answer:

```json
{ "device_id": 12, "credential": "...", "pubkey": "<hex>" }
```

`credential` is 32 random bytes in unpadded base64url, given only to a new device (it is `null` otherwise). The server keeps only its SHA-256, so the app must store it safely: losing it means pairing again.

Any key can pair but one whose account is closed. A key without an account gets only the notifications of joining (section 9) until its account opens.

| Status | Meaning |
|---|---|
| `400` | The registration is invalid |
| `401` | The credential sent is unknown |
| `403` | The key's account is closed |
| `404` | The code is unknown, used or expired |
| `409` | The device already has 10 keys, or the key already has 10 devices |

Errors carry a JSON body `{ "error": "..." }`.

## 3. Routes of a device

Every route below takes `Authorization: Bearer <credential>`. The credential opens nothing else on Cladonia: the rest goes through a session (section 9). `{pubkey}` is one of the device's keys, in hex or as an npub; another key gets `404`.

| Route | Answer |
|---|---|
| `GET /api/device` | `{ id, name, platform, channel, endpoint, payload_version, last_push, keys }`, `keys` in hex, `last_push` in section 6 |
| `PUT /api/device` | Replaces the registration (the body of pairing without `code`): `204` |
| `DELETE /api/device` | Removes the device and all its pairings: `204` |
| `POST /api/device/test` | Asks for a test notification through the device's channel: `202`, or `429` within a minute of the last one |
| `POST /api/device/seen` | `{ ids, up_to }`: what the user saw on this device (section 12), `204` |
| `GET /api/device/notifications?before=&limit=` | The history (section 7) |
| `GET /api/device/messages/{id}` | `{ event }`, a direct message of the history (section 7), or `404` |
| `DELETE /api/device/keys/{pubkey}` | Removes the key from this device: `204` |
| `GET /api/device/keys/{pubkey}/settings` | The key's settings (section 4) |
| `PUT /api/device/keys/{pubkey}/settings` | New settings, answered with what was stored |
| `GET /api/device/keys/{pubkey}/mutes` | `{ mutes: [{ kind, target, created_at }] }` |
| `POST /api/device/keys/{pubkey}/mutes` | `{ kind, target }`: `204`, or `409` past 1,000 mutes |
| `DELETE /api/device/keys/{pubkey}/mutes/{kind}/{target}` | `204` |
| `POST /api/device/keys/{pubkey}/inbox/remove` | `{ ids }`, at most 200 event ids in hex: moves the key's inbox pins on them to its trash (section 11), `204`. The others are skipped |
| `POST /api/device/keys/{pubkey}/inbox/restore` | `{ ids }`: brings them back out of the trash, all or none: `204`, `409` when the inbox quota has no room for them, or `403` when the key's account is closed |
| `GET /api/device/keys/{pubkey}/senders` | `{ senders, allowed, muted }` (section 4), with an `ETag`: `304` to `If-None-Match` while it has not changed |
| `GET /api/device/keys/{pubkey}/devices` | `{ devices: [{ id, name, platform, channel, paired_at, seen_at }] }` |
| `DELETE /api/device/keys/{pubkey}/devices/{id}` | Removes one of the key's devices: `204` |

Times are Unix seconds. A device that has not reached the service for 30 days (no delivery accepted, no connection, no request) is removed, and so is a device whose last key goes.

## 4. Settings and mutes

Settings belong to the key and apply to all its devices:

```json
{
  "replies": true,
  "mentions": true,
  "reactions": false,
  "reposts": false,
  "zaps": true,
  "direct_messages": true,
  "articles": true,
  "lives": true,
  "senders": "trusted",
  "max_p_tags": 20
}
```

- `senders`: `everyone`, `trusted` (the keys the key follows and the keys they follow) or `follows`. While the key's follow list is empty or unknown, everyone passes. The server lets every gift wrap through, since their sender is hidden: the app filters them (below). The sender of a zap is the author of its zap request.
- `max_p_tags`: from 1 to 10,000. An event that tags more keys notifies only as a reply.
- `articles`: the articles of the accounts the key follows (section 13). An app that leaves it out of a `PUT` keeps the key's choice, so an app written before this setting does not reset it.
- `lives`: the lives that the accounts the key follows host (section 14). Leaving it out of a `PUT` keeps the key's choice too.

Mutes come from two places: the public part of the key's kind 10000 (accounts, threads, hashtags and words), which the server reads by itself, and the mutes made from the app. A mute made from the app has a `kind`, `account` or `thread`, and a `target`: a public key or an event id, 32 bytes in hex. A muted thread covers every event whose root (the NIP-10 `root` marker, or the NIP-22 `E` tag) is that event. These mutes stay on Cladonia, for notifications only. The private part of a kind 10000 is encrypted to its key, so Cladonia cannot apply it.

The server cannot see who wrote a gift wrap, so an app that decrypts one applies the senders setting and the muted accounts itself, from `GET /api/device/keys/{pubkey}/senders`:

```json
{
  "senders": "trusted",
  "allowed": "<base64>",
  "muted": ["<hex>"]
}
```

- `allowed`: the keys that pass `senders`, each cut to its first 8 bytes, sorted and joined end to end, in base64. `null` when everyone passes: `senders` is `everyone`, or the key's follow list is empty or unknown. A web of trust holds tens of thousands of keys, and finding a key that shares its first 8 bytes with one of them takes about 2^47 tries.
- `muted`: the accounts muted from the app and in the public part of the key's kind 10000, in hex.

The answer carries an `ETag`, and is `304` to an `If-None-Match` that names it. The app asks for the whole filter rather than about one sender, so that the server never learns who writes to the key, which NIP-17 hides.

## 5. Payloads

Every payload is JSON, encrypted for the device with RFC 8291 (`aes128gcm`), whatever the channel:

- one record, with a record size of 4,096 in the header;
- the header: a 16-byte salt, the record size (4 bytes, big-endian), the key id length (1 byte, 65) and the sender's ephemeral P-256 public key (65 bytes);
- then the ciphertext: the JSON, the delimiter `0x02`, and zeros up to 2,048 bytes, followed by the 16-byte GCM tag.

So every message has the same size, 2,150 bytes, and its size does not tell a direct message from a reply.

```json
{
  "v": 1,
  "keys": ["<hex>"],
  "type": "reply",
  "at": 1764500000,
  "id": "<event id>",
  "thread": "<root event id>",
  "author": "<hex>",
  "name": "Alice",
  "picture": "https://...",
  "content": "The start of the note... :lichen:",
  "emojis": {"lichen": "https://..."},
  "amount_msat": 21000,
  "link": "nostr:nevent1...",
  "count": 12
}
```

- `v`: the version of the format the payload needs: 1, 2 for a `seen` (section 12), 3 for an `article` (section 13), or 4 for a `live` (section 14). A device gets only what the `payload_version` it registered reads (section 2), as a payload and in its history (section 7), since an app shows a type it does not know as a plain notification. An app that meets a field it does not know shows what it understands.
- `keys`: the device's keys this event notifies. A device paired with several of them gets one payload naming them all, with the highest-ranked type among them (`dm`, then `reply`, `zap`, `mention`, `repost`, `reaction`).
- `at`: when the event arrived, in Unix seconds.
- Every other field is optional. `name` and `picture` come from the author's kind 0. `content` is the start of the event, never present for a kind 4. `emojis` gives the image of each custom emoji (NIP-30) that `content` names as `:shortcode:`, by shortcode, taken from the `emoji` tags of the event (of the zap request for a zap); only HTTPS images are kept. When the JSON would not fit, the content is cut first (the emojis it no longer names go with it), then the emojis, the picture, the name, the title of an article and the link are dropped, in that order. `amount_msat` is for zaps, `count` for summaries. `link` opens the event in a Nostr client (NIP-21), with the relay as hint.
- A gift wrap's payload holds `keys`, `type`, `at` and `id` (the wrap's id), nothing more. The service never decrypts anything, and a wrap does not fit in 2,048 bytes: an app that holds the key reads the wrap from the history (section 7) and decrypts it itself.
- The payloads of joining (section 9) name no event: `invitation` holds the sponsor in `author`, with its `name` and `picture`; `welcome` and `refusal` hold only `keys`, `type` and `at`. A `request` (section 10) names no event either: `author` is the key that asks, with its `name` and `picture`, and `content` is its message. A `vouch` is the same without `content`.

## 6. Delivery

- **UnifiedPush** (Android): the service sends a `POST` (RFC 8030) to the device's endpoint, with a `TTL` of one day, and `Urgency: high` for replies and direct messages. A `404` or `410` drops the endpoint: the app registers a new one with `PUT /api/device` when it next starts. A `5xx`, a `429` or no answer is tried 3 times over a minute.
- **What became of a push**: `last_push` of `GET /api/device` is `{ outcome, status, at }` for the last push to the device's endpoint, or `null`. `outcome` is `accepted` (the push server took it, which does not say that it reached the device), `refused`, or `failed` once the service gave up; `status` is the HTTP status of the push server, `null` when it did not answer; `at` is when the service began to send it, in Unix seconds. It goes back to `null` when the endpoint changes and when the device asks for a test, so what comes next tells what became of the test, or of a push sent after it. A connection has none. The answer of an older server lacks the field.
- **Connection** (computers, and Android without a distributor): a websocket to `wss://push.cladonia.net`, with `Authorization: Bearer <credential>`. Each binary message is one encrypted payload. The service pings every 30 seconds and closes a connection silent for 90 seconds, so the app answers pings. A device that is not connected gets nothing at that moment, and finds it in its history.
- **Bursts**: a device gets at most 20 notifications per key per minute. Beyond that, the service sends one `summary` per minute with the `count` held back.

## 7. History

`GET /api/device/notifications` returns, newest first, the notifications of the device's keys from the last 7 days that passed their settings (at most 500 per key):

```json
{ "notifications": [{ "id": 381, "created_at": 1764500000, "body": { "v": 1, "...": "..." }, "seen": true }] }
```

- `body` is the payload of section 5, in clear (it comes over HTTPS).
- `limit` is 1 to 100 (100 by default). For the next page, pass the smallest `id` received as `before`.
- `seen` is `true` once a device of the key said its user saw the notification (section 12), and left out until then.
- An entry is served only while its event is still stored and out of the key's trash (section 11), so a deleted or trashed event leaves the history too, and a restored one comes back. The entries of joining and of access requests have no event, and stay their 7 days. So does the entry of an article or a live, whose event Cladonia does not store (sections 13 and 14).
- The entry of a direct message (a gift wrap or a kind 4) also holds `event`: the event as the relay stores it (NIP-01 JSON), still encrypted. `GET /api/device/messages/{id}` returns that event alone, as `{ "event": {...} }`, while its entry is in the history of one of the device's keys, and `404` otherwise. An app uses it when a payload arrives: by then, the entry is already written.

## 8. Server addresses and profiles

The pairing link names only the website. The app finds the rest from its host:

| Origin | Relay | Notification service |
|---|---|---|
| `https://<host>` | `wss://relay.<host>` | `wss://push.<host>` |
| `http://<host>:<port>`, the server's local stack in development | `ws://<host>:7777` | `ws://<host>:7778` |

The app shows each paired key with the name and picture of its kind 0, and names the senders of the direct messages it decrypts (section 5) the same way. It reads these kinds 0 itself, with no AUTH, where their keys publish, as the server does: on the server's relay and on the indexer relays `wss://purplepag.es` and `wss://user.kindpag.es`, then on the write relays of the key's kind 10002 (NIP-65) found there, since a key's kind 0 may never have been written on Cladonia. The newest event wins, its signature checked. The app uses what arrived within 2.5 seconds, so a relay that never answers holds back no other, and the lookups that go on serve the next 10 minutes. The name is `display_name`, or `name` without one; the picture is kept only when it is an `https` URL.

## 9. Logging in and joining

The app logs in as a key the way the website does, when it holds the key or a signer for it:

- `POST <origin>/api/session` with `Authorization: Nostr <base64>`: a NIP-98 event (kind 27235) whose `u` tag is that exact URL and whose `method` tag is `POST`, dated within 60 seconds of the server's clock, accepted once. The answer is `{ "pubkey": "<hex>" }` with a `cladonia_session` cookie valid 30 days, which the app sends back in a `Cookie` header. A `401` from the routes below means the session is over, and a new event must be signed. `DELETE /api/session` closes it.
- `POST /api/devices/pairing`: a pairing code for the key, `{ code, link, expires_at }`, to send at once to `POST /api/device/pair` (section 2).
- `GET /api/account`: among other fields, `account` (`null` for a key without one), `invitations`, the invitations the key received, as `[{ account, sponsor, created_at }]` with `sponsor` in hex, and `request`, the latest access request of a key without an account, as `{ state, message, created_at, decided_at, again_from }`. `state` is `pending`, `accepted`, `refused`, `withdrawn` or `superseded`, and `again_from` says when a refused key can ask again. For an operator's key only (section 10), `operator` is `{ "pending_requests": <count> }`.
- `POST /api/invitations/{account}/accept` and `DELETE /api/invitations/{account}`: accept or decline an invitation, `204`.
- `POST /api/request` with `{ "message": "..." }`, at most 500 characters: sends the access request, `201` with the request as above. `DELETE /api/request` withdraws it, `204`.

The API refuses a request that changes something when its `Origin` header names another site. The app sends no `Origin`.

Once it has paired a device, a key without an account gets three notifications, whatever its settings, and nothing else until its account opens:

| Type | Sent when |
|---|---|
| `invitation` | An account invites the key; `author` is the sponsor |
| `welcome` | The key's account opens: its access request was accepted, or the operator granted it one. Accepting an invitation sends nothing, since the key did it itself |
| `refusal` | The operator refused the key's access request |

## 10. Access requests

The keys the server names as its operators (`API_OPERATORS`) answer access requests, on the website at `<origin>/account/admin`, or in the app through a session of the key (section 9):

- `GET /api/admin/requests`: `{ pending, decided }`, the requests that wait, oldest first, and the last 50 answered, newest first. Each is `{ id, pubkey, message, state, created_at, decided_at }`, with `pubkey` in hex and `state` as in section 9.
- `POST /api/admin/requests/{id}/accept` opens an account for the key, `{ "account": <id> }`. `POST /api/admin/requests/{id}/refuse` refuses it, `204`. Both answer `404` when the request no longer waits (withdrawn, or answered by another operator), and every route of this section answers `403` to a key that is not an operator.
- `GET /api/plan`, without a session: among other fields, `request_again_after_days`, how long a refused key waits before it can ask again.

Once an operator's key has paired a device, it gets a `request` each time a key sends an access request, whatever its settings:

- `author` is the key that asks, with the `name` and `picture` of its kind 0 when the service found one, and `content` is the request's message.
- Nothing comes for a request withdrawn before the service read it, nor for an operator's own request.
- These count in the burst limit (section 6), since anyone can make a key to send a request.

A tap opens the app's Access requests screen when the operator's key is logged in in the app, and the administration page in the browser otherwise.

A member can also accept the request of a key it follows, with one of its invitations, and becomes its sponsor. Its devices get a `vouch` when such a request is sent, whatever the key's settings, if it has an invitation it can use:

- `author` is the key that asks, with its `name` and `picture`. There is no `content`: the request's message is for the operator.
- An operator's key gets the `request` only. The rules on withdrawn requests and on the burst limit are the same.

A tap opens `<origin>/account/sponsorship` in the browser, where the member answers.

## 11. Writing on the relay

The app takes events out of an inbox with the device's credential, which needs no signature, and signs two requests with the key's login.

- **Removing an event from the inbox**: `POST /api/device/keys/{pubkey}/inbox/remove` (section 3) moves the key's inbox pins to its trash, for any kind of event, gift wraps included. A pin in the trash serves nothing, counts in no quota and leaves the history (section 7). The key brings it back with `/inbox/restore`, or from the trash on the website, for 30 days. Then the pin goes for good: the relay deletes the event when no other key pins it, and deletes a gift wrap as its recipient's kind 5 would, so it is never stored again. While a pin is in the trash, the event sent to the relay again leaves it there. Copies on other relays stay.
- **Deleting a direct message**: the app moves the gift wrap to the trash as above. When one of its keys is logged in, it also signs a kind 5 with `["e", <gift wrap id>]` and `["k", "1059"]`, and publishes it on the relays of the key's kind 10050 where the sender may have left the same wrap. A relay deletes a gift wrap whose `p` tag names the signer of the kind 5 (NIP-59), whatever key signed the wrap. The server's relay is left out, on every path: there the kind 5 would delete the wrap at once, past the trash.
- **Reporting spam**: a kind 1984 (NIP-56) with `["e", <id>, "spam"]` and `["p", <author>]`, on the root of the server's relay (section 8). The relay asks every writer to authenticate (NIP-42), so the app answers as that key, and counts the report as done only when the relay answers `OK` true. Every kind 1984 the relay stores joins the operators' moderation queue. The app also publishes it on the key's NIP-65 write relays.

## 12. Seen on another device

A notification that its user saw on one device leaves the screen of the key's other devices.

A device says what was seen with `POST /api/device/seen`, at the two moments when the app takes notifications off its own screen:

```json
{ "ids": ["<event id>"], "up_to": 1764500000 }
```

- `ids`: the events of a notification the user tapped, or chose an action of. At most 16, in hex.
- `up_to`: when the app's window shows its list, the `at` of the newest notification the device knows. Every notification that arrived up to that second was seen. A time in the future counts as now.
- One of the two is required. The service marks the history entries (section 7) they name, for the device's keys only, and answers `204`.

A notification dismissed without being opened says nothing: its user may keep it for another device.

When this is news for a key, each other device of that key that registered `payload_version` 2 or more gets a payload, encrypted and padded like the others (section 5):

```json
{
  "v": 2,
  "keys": ["<hex>"],
  "type": "seen",
  "at": 1764500200,
  "ids": ["<event id>"],
  "up_to": 1764500000
}
```

- `keys`: the keys of the receiving device for which something was marked.
- `ids` and `up_to`: as the device said them, each left out when it was not given.
- It enters no history and counts in no burst (section 6), and saying the same thing twice sends it once. It is not urgent on UnifiedPush.

The app shows nothing for it. It takes off its screen each notification that concerns one of `keys` and whose events are all in `ids` or arrived by `up_to`, so the notification of a thread stays whole while one of its events was not seen. A test notification stays.

Nothing is kept for a device that is not connected (section 6). When it connects again and reads its history, the entries marked `seen` tell it what was seen meanwhile: it notifies none of them, and takes off its screen what it had shown before.

## 13. Articles of followed accounts

A key hears of the articles (kind 30023, NIP-23) that the accounts it follows publish, while its `articles` setting is on (section 4), which it is by default. The key picks no account: the service uses the follow list it already reads for the `senders` setting.

Authors write their articles on relays of their own, so nothing reaches Cladonia by itself. Every 5 minutes, the service asks for the articles of the last hour: the ones Cladonia's relay stores, and those on the write relays of each followed account's kind 10002, 2 relays per account at most. A notification therefore comes up to 5 minutes after the article, and an account that publishes no relay list is watched on Cladonia only.

An article notifies once. Each edit of an article is a new event with the same author and `d` tag: the service remembers that address and says nothing of the later versions. An event whose `published_at` tag is more than one hour old is the edit of an older article, and notifies no one either. The key's mutes apply (section 4): the author, the hashtags, and the muted words in the title and the summary.

```json
{
  "v": 3,
  "keys": ["<hex>"],
  "type": "article",
  "at": 1764500000,
  "id": "<event id>",
  "author": "<hex>",
  "name": "Alice",
  "picture": "https://...",
  "title": "Why lichens grow slowly",
  "content": "The summary, or the start of the text...",
  "link": "nostr:naddr1..."
}
```

- Only a device that registered `payload_version` 3 or more gets it (section 2), as a payload and in its history, and a key none of whose devices did hears of no article.
- `title` is the `title` tag of the article, 200 characters at most, and may be missing. `content` is its `summary` tag, or the start of its text, which is Markdown, when it has none.
- `link` is a `nostr:naddr` (kind, author and `d` tag), with at most 2 of the relays where the service found the article as hints. `id` is the version the service saw, which an edit replaces: open the article by its `link`.
- There is no `thread`. Cladonia stores no copy of the article, so there is nothing to remove from the key's inbox (section 11), and the history entry stays its 7 days whatever becomes of the article (section 7).
- A device says an article was seen with its `id`, like any other notification (section 12).

## 14. Lives of followed accounts

A key hears of the lives (kind 30311, NIP-53) that the accounts it follows host, when they start, while its `lives` setting is on (section 4), which it is by default. As for articles, the key picks no account.

The service looks for them in the same pass as articles, every 5 minutes: on Cladonia, on the write relays of the followed accounts, and on two relays that hold nearly every live, `wss://relay.primal.net` and `wss://relay.ditto.pub`. A notification therefore comes up to 5 minutes after the start, and a live shorter than that may bring none.

Streaming services sign most lives and name the host in a `p` tag, as anyone could. An account counts as the host when it signed the live, when its `p` tag carries the proof of NIP-53, or when a service that Cladonia trusts signed the live: zap.stream, streamstr, Shosho, Let's Fo Live and StreamRoad. A live that names no host is its author's.

A live notifies when its status is `live` and it started in the last hour. While a host is live, or was within the hour, another of its lives notifies no one: a stream that drops often comes back as a new live, and a host may stream through two services at once. A live that started more than 12 hours ago does not count, so that a channel that never stops hides no other live. A key hears once of a live with several hosts, and never of a live it hosts. The key's mutes apply (section 4): the host, the hashtags, and the muted words in the title and the summary.

```json
{
  "v": 4,
  "keys": ["<hex>"],
  "type": "live",
  "at": 1764500000,
  "id": "<event id>",
  "author": "<hex>",
  "name": "Alice",
  "picture": "https://...",
  "title": "Lichen walk",
  "content": "The summary",
  "link": "nostr:naddr1..."
}
```

- Only a device that registered `payload_version` 4 or more gets it (section 2), as a payload and in its history, and a key none of whose devices did hears of no live.
- `author`, `name` and `picture` are those of the host. The `naddr` of `link` names the key that signed the live, which is often the streaming service's.
- `title` and `content` are the `title` and `summary` tags of the live. Both may be missing.
- `id` is the version the service saw, which each update of the live replaces: open the live by its `link`.
- The rest is as for an article (section 13): no `thread`, nothing to remove from the key's inbox, a history entry that stays its 7 days whatever becomes of the live, and `id` to say that it was seen.
