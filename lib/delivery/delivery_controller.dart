import 'dart:async';

import 'package:flutter/foundation.dart';

import '../accounts/accounts_controller.dart';
import '../device/device_service.dart';
import '../device/device_store.dart';
import '../l10n/generated/app_localizations.dart';
import '../protocol/payload.dart';
import '../protocol/server.dart';
import 'notification_text.dart';
import 'notifier.dart';
import 'push_connection.dart';

typedef ConnectionFactory = PushConnection Function(
  Pairing pairing, {
  required void Function(Uint8List message) onMessage,
  required void Function() onDropped,
});

/// Keeps the connection to the notification service while a key is paired,
/// and shows what arrives.
class DeliveryController {
  DeliveryController({
    required this._accounts,
    required this._device,
    required this._notifier,
    required this._l10n,
    ConnectionFactory? connectionFor,
  }) : _connectionFor = connectionFor ?? _connect;

  final AccountsController _accounts;
  final DeviceService _device;
  final Notifier _notifier;

  /// The texts in the system's language, read again for each notification.
  final AppLocalizations Function() _l10n;
  final ConnectionFactory _connectionFor;

  PushConnection? _connection;
  String? _connectedAs;
  DateTime? _checkedAt;

  PushConnection? get connection => _connection;

  void start() {
    _accounts.addListener(_follow);
    _follow();
  }

  Future<void> stop() async {
    _accounts.removeListener(_follow);
    await _connection?.stop();
    _connection = null;
    _connectedAs = null;
  }

  /// Throws [ApiException] 429 within a minute of the last test.
  Future<void> sendTest() async {
    final pairing = _accounts.pairing;
    if (pairing != null) await _device.api(pairing).requestTest();
  }

  Future<void> show(Payload payload) => _notifier.show(
    ShownNotification(
      id: _idOf(payload),
      text: describe(payload, _l10n(), accountLabel: _accounts.label),
      group: payload.keys.firstOrNull ?? 'cladonia',
      link: payload.link,
    ),
  );

  void _follow() {
    final pairing = _accounts.pairing;
    final identity = pairing == null
        ? null
        : '${pairing.origin} ${pairing.credential}';
    if (identity == _connectedAs) return;
    _connectedAs = identity;
    unawaited(_connection?.stop());
    _connection = null;
    if (pairing == null) return;
    _connection = _connectionFor(
      pairing,
      onMessage: _received,
      onDropped: _dropped,
    )..start();
    unawaited(_notifier.requestPermission());
  }

  Future<void> _received(Uint8List message) async {
    final Payload payload;
    try {
      payload = await _device.open(message);
    } on Exception {
      // Not for this device's keys, or not a payload this app can read.
      return;
    }
    await show(payload);
  }

  /// The server closes the connection of a device removed from the website,
  /// so a drop is the moment to ask whether this one still exists.
  void _dropped() {
    final now = DateTime.now();
    final checked = _checkedAt;
    if (checked != null && now.difference(checked).inSeconds < 60) return;
    _checkedAt = now;
    unawaited(_accounts.refresh());
  }
}

PushConnection _connect(
  Pairing pairing, {
  required void Function(Uint8List message) onMessage,
  required void Function() onDropped,
}) => PushConnection(
  url: ServerAddresses.of(pairing.origin).push,
  credential: pairing.credential,
  onMessage: onMessage,
  onDropped: onDropped,
);

/// The same event arriving twice replaces its notification.
int _idOf(Payload payload) =>
    (payload.id ?? '${payload.type.name} ${payload.at}').hashCode & 0x7fffffff;
