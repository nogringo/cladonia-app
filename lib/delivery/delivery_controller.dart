import 'dart:async';

import 'package:flutter/foundation.dart';

import '../accounts/accounts_controller.dart';
import '../device/device_service.dart';
import '../history/history_item.dart';
import '../l10n/generated/app_localizations.dart';
import '../messages/direct_messages.dart';
import '../messages/moderation.dart';
import '../protocol/api.dart';
import '../protocol/models.dart';
import '../protocol/payload.dart';
import '../settings/mutes.dart';
import 'conversations.dart';
import 'notification_text.dart';
import 'notifier.dart';
import 'pictures.dart';
import 'seen.dart';
import 'seen_report.dart';

/// Shows what reaches the paired keys, through the channel a
/// `ChannelController` keeps.
class DeliveryController {
  DeliveryController({
    required this._accounts,
    required this._device,
    required this._notifier,
    required this._l10n,
    this._onReceived,
    this._onSeen,
    this._pictures,
    this._messages,
  });

  final AccountsController _accounts;
  final DeviceService _device;
  final Notifier _notifier;

  /// The texts in the language chosen, read again for each notification.
  final AppLocalizations Function() _l10n;

  /// Each payload received and each event caught up, for the list of
  /// notifications and, on Android, the app's window.
  final void Function(Payload payload)? _onReceived;

  /// What the user saw on another device, which no longer counts as unread
  /// here.
  final void Function(Seen seen)? _onSeen;

  /// Loads senders' pictures, unless the device turned them off.
  final PictureSource? _pictures;

  /// Decrypts direct messages for the keys this device logged in with.
  final MessageOpener? _messages;

  late final _conversations = Conversations(_device);

  /// One at a time, since each adds to what the previous one showed.
  Future<void> _showing = Future.value();

  /// When this device last received a notification, through any engine.
  final lastArrival = ValueNotifier<DateTime?>(null);

  final _shown = <String>{};

  static const _historyPage = 100;
  static const _historyPages = 5;

  /// Another engine may have received something meanwhile, such as the one
  /// UnifiedPush starts while the app is closed.
  Future<void> loadArrival() async {
    final stored = await _device.lastArrival();
    final known = lastArrival.value;
    if (stored != null && (known == null || stored.isAfter(known))) {
      lastArrival.value = stored;
    }
  }

  /// What the Android service's engine received, handed to the window.
  Future<void> forwarded(Payload payload) async {
    await loadArrival();
    _onReceived?.call(payload);
  }

  /// Throws [ApiException] 429 within a minute of the last test.
  Future<void> sendTest() async {
    final pairing = _accounts.pairing;
    if (pairing != null) await _device.api(pairing).requestTest();
  }

  /// The device as the server knows it, with what became of its last push.
  Future<DeviceInfo?> registered() async {
    final pairing = _accounts.pairing;
    return pairing == null ? null : _device.api(pairing).device();
  }

  /// The app's window lists them now. The next event of a thread starts a
  /// new notification.
  Future<void> clearShown() => _notifier.clear();

  /// The app's window shows its list, which holds what arrived up to
  /// [listed]: the keys' other devices take it off their screen too.
  Future<void> sawEverything({DateTime? listed}) =>
      SeenReport(_device).everything(listed: listed);

  /// Takes off the screen the notifications whose every event the user saw
  /// on another device.
  Future<void> _seenElsewhere(Seen seen) {
    final done = _showing.then((_) async {
      final gone = await _conversations.seenElsewhere(
        seen,
        shown: await _notifier.onScreen(),
      );
      if (gone.isNotEmpty) await _notifier.cancel(gone);
    });
    _showing = done.catchError((Object _) {});
    _onSeen?.call(seen);
    return done;
  }

  /// In the notification of its thread or conversation, which lists what
  /// it gathered since it appeared. Returns what showed, a direct message
  /// decrypted when it could be, or null for one that must not show.
  Future<Payload?> show(Payload payload) {
    final opened = _messages?.open(payload) ?? Future.value(payload);
    final shown = _showing.then((_) async {
      final readable = await opened;
      if (readable != null) await _show(readable);
      return readable;
    });
    _showing = shown.catchError((Object _) => null);
    return shown;
  }

  Future<void> _show(Payload payload) async {
    final conversation = await _conversations.add(
      payload,
      shown: await _notifier.onScreen(),
    );
    await _notifier.show(
      ShownNotification(
        id: notificationIdOf(conversationOf(payload)),
        text: describeConversation(
          conversation,
          _l10n(),
          accountLabel: _accounts.label,
        ),
        group: payload.keys.firstOrNull ?? 'cladonia',
        payload: payload,
        actions: [
          for (final kind in mutesOfferedFor(conversation.events))
            NotificationAction.mute(kind),
          // A notification that gathered several messages names only the
          // newest: the list deletes them one by one.
          if (conversation.count == 1 && canDelete(payload))
            NotificationAction.delete,
          // Android shows three actions at most: removing alone is left to
          // the list.
          if (conversation.count == 1 &&
              canReportSpam(payload) &&
              await _signsFor(payload))
            NotificationAction.reportSpam,
        ],
        picture: await _picture(payload),
      ),
    );
  }

  Future<Uint8List?> _picture(Payload payload) async {
    final url = payload.picture;
    final pictures = _pictures;
    if (url == null || pictures == null || !await _device.showPictures()) {
      return null;
    }
    return pictures.avatar(url);
  }

  Future<bool> _signsFor(Payload payload) async {
    final logins = await _device.logins();
    return payload.keys.any(logins.containsKey);
  }

  /// A message from the channel, encrypted for this device.
  Future<void> received(Uint8List message) async {
    final Payload payload;
    try {
      payload = await _device.open(message);
    } on Exception {
      // Not for this device's keys, or not a payload this app can read.
      return;
    }
    if (payload.type == PayloadType.seen) {
      await _seenElsewhere(Seen.of(payload));
      return;
    }
    final shown = await show(payload);
    final now = DateTime.now();
    lastArrival.value = now;
    await _device.saveLastArrival(now);
    if (isEvent(payload)) {
      _shown.add(payload.id!);
      if (_shown.length > _historyPages * _historyPage) {
        _shown.remove(_shown.first);
      }
    }
    // Decrypted once for both, and a hidden message reaches neither.
    if (shown != null) _onReceived?.call(shown);
    // A summary stands for the events it held back.
    if (payload.type != PayloadType.test) {
      await _device.advanceHistoryUpTo(payload.at);
    }
  }

  /// After a time without a connection, what reached the keys meanwhile shows
  /// as one notification, or as itself when it is alone.
  Future<void> catchUp() async {
    final pairing = _accounts.pairing;
    if (pairing == null) return;
    final upTo = await _device.historyUpTo();
    final api = _device.api(pairing);
    final missed = <HistoryEntry>[];
    final seen = <String>{};
    DateTime? newest;
    int? before;
    try {
      for (var page = 0; page < _historyPages; page++) {
        final entries = await api.history(before: before, limit: _historyPage);
        var caughtUp = false;
        for (final entry in entries) {
          newest ??= entry.createdAt;
          if (entry.payload.id case final id? when entry.seen) seen.add(id);
          if (upTo == null || !entry.createdAt.isAfter(upTo)) {
            caughtUp = true;
          } else if (!caughtUp) {
            missed.add(entry);
          }
        }
        if (caughtUp || entries.length < _historyPage) break;
        before = entries.last.id;
      }
    } on Exception {
      return;
    }
    // What was seen on another device meanwhile, of which no payload came.
    if (seen.isNotEmpty) {
      await _seenElsewhere(Seen(keys: pairing.keys.toSet(), ids: seen));
    }
    if (newest != null) {
      await _device.advanceHistoryUpTo(newest);
    } else if (upTo == null) {
      // An empty history: the device's clock, short of the server's.
      await _device.advanceHistoryUpTo(DateTime.now());
    }
    // Without a mark, from before this version, nothing is known as missed.
    if (upTo == null) return;
    final items = [
      for (final item in itemsOf(missed))
        if (!_shown.contains(item.eventId) && !seen.contains(item.eventId))
          item,
    ];
    if (items.isEmpty) return;
    for (final item in items) {
      _onReceived?.call(item.payload);
    }
    if (items.length == 1) {
      await show(items.single.payload);
      return;
    }
    await show(
      Payload(
        version: 1,
        keys: List.unmodifiable({for (final i in items) ...i.payload.keys}),
        type: PayloadType.summary,
        at: items.first.payload.at,
        count: items.length,
      ),
    );
  }
}
