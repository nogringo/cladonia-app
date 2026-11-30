import 'dart:async';

import 'package:flutter/foundation.dart';

import '../accounts/accounts_controller.dart';
import '../device/device_service.dart';
import '../device/device_store.dart';
import '../l10n/generated/app_localizations.dart';
import '../protocol/api.dart';
import '../protocol/models.dart';
import '../protocol/payload.dart';
import '../protocol/server.dart';
import 'android_background.dart';
import 'notification_text.dart';
import 'notifier.dart';
import 'push_connection.dart';
import 'unified_push.dart';

typedef ConnectionFactory = PushConnection Function(
  Pairing pairing, {
  required void Function(Uint8List message) onMessage,
  required void Function() onDropped,
});

/// Shows what reaches the paired keys: through UnifiedPush when a
/// distributor is installed, through a connection to the notification
/// service otherwise.
class DeliveryController {
  DeliveryController({
    required this._accounts,
    required this._device,
    required this._notifier,
    required this._l10n,
    ConnectionFactory? connectionFor,
    this._distributor,
    this.background,
    this._interactive = true,
    this._endpointWait = const Duration(seconds: 30),
  }) : _connectionFor = connectionFor ?? _connect;

  final AccountsController _accounts;
  final DeviceService _device;
  final Notifier _notifier;

  /// The texts in the system's language, read again for each notification.
  final AppLocalizations Function() _l10n;
  final ConnectionFactory _connectionFor;
  final Distributor? _distributor;

  /// On Android, where the connection runs in a foreground service rather
  /// than here.
  final AndroidBackground? background;

  /// False in the engines that run without the app's window, which cannot
  /// ask for a permission.
  final bool _interactive;

  /// How long a distributor has to give an endpoint before the connection
  /// takes over.
  final Duration _endpointWait;

  /// The channel in use, null while no key is paired.
  final channel = ValueNotifier<Channel?>(null);

  PushConnection? _connection;
  String? _connectedAs;
  String? _pairedAs;
  bool _following = false;
  int _choice = 0;
  Timer? _endpointTimer;
  List<String>? _distributorsSeen;
  DateTime? _checkedAt;

  PushConnection? get connection => _connection;

  /// Follows the paired keys, and receives through the best channel there is.
  Future<void> start() async {
    _following = true;
    await _listen();
    _accounts.addListener(_follow);
    _follow();
  }

  /// For the engine UnifiedPush starts while the app is closed: shows what
  /// arrives and keeps the server's endpoint up to date, nothing more.
  Future<void> listen() => _listen();

  Future<void> stop() async {
    _following = false;
    _accounts.removeListener(_follow);
    _endpointTimer?.cancel();
    await _closeConnection();
  }

  /// The app is back on screen: a distributor installed meanwhile replaces
  /// the connection, and a service that could not start gets another try.
  Future<void> resumed() async {
    if (!_following || channel.value != Channel.connection) return;
    final distributor = _distributor;
    if (distributor != null) {
      final installed = await _installed(distributor);
      if (installed.isNotEmpty && !listEquals(installed, _distributorsSeen)) {
        await _choose();
        return;
      }
    }
    await _startService();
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

  Future<void> _listen() async => _distributor?.listen(
    onEndpoint: (endpoint) => unawaited(_endpoint(endpoint)),
    onMessage: (message) => unawaited(_received(message)),
    onLost: () => unawaited(_lost()),
  );

  void _follow() {
    final pairing = _accounts.pairing;
    final identity = pairing == null
        ? null
        : '${pairing.origin} ${pairing.credential}';
    if (identity == _pairedAs) {
      // A key was added or removed, or a profile changed.
      if (pairing != null && channel.value == Channel.connection) {
        unawaited(_startService());
      }
      return;
    }
    _pairedAs = identity;
    if (pairing == null) {
      unawaited(_unpaired());
      return;
    }
    if (_interactive) unawaited(_notifier.requestPermission());
    unawaited(_choose());
  }

  Future<void> _choose() async {
    final choice = ++_choice;
    _endpointTimer?.cancel();
    final distributor = _distributor;
    if (distributor != null) {
      _distributorsSeen = await _installed(distributor);
      final bool chosen;
      try {
        chosen = await distributor.choose();
      } on Exception {
        return _useConnection(choice);
      }
      if (chosen) {
        if (choice != _choice) return;
        final current = await _device.reception();
        if (current.channel == Channel.unifiedpush &&
            current.endpoint != null) {
          await _useUnifiedPush();
        } else {
          _endpointTimer = Timer(
            _endpointWait,
            () => unawaited(_useConnection(choice)),
          );
        }
        await distributor.register();
        return;
      }
    }
    await _useConnection(choice);
  }

  Future<void> _endpoint(String endpoint) async {
    _endpointTimer?.cancel();
    try {
      await _device.useReception(Reception(Channel.unifiedpush, endpoint));
    } on ApiException catch (error) {
      // The server posts only to public HTTPS endpoints.
      if (error.statusCode == 400) {
        if (_following) await _useConnection(_choice);
        return;
      }
    } on Exception {
      // Offline: the server learns it at its next refresh.
    }
    if (_following && _accounts.pairing != null) await _useUnifiedPush();
  }

  /// Without the app's window, the service cannot start: the app falls back
  /// to the connection when it next opens.
  Future<void> _lost() async {
    _endpointTimer?.cancel();
    if (_following && _accounts.pairing != null) await _useConnection(_choice);
  }

  Future<void> _useUnifiedPush() async {
    channel.value = Channel.unifiedpush;
    await _closeConnection();
    await _stopService();
  }

  Future<void> _useConnection(int choice) async {
    final pairing = _accounts.pairing;
    if (choice != _choice || pairing == null) return;
    channel.value = Channel.connection;
    if (background == null) {
      _openConnection(pairing);
    } else {
      await _startService();
    }
    try {
      await _device.useReception(Reception.connection);
    } on Exception {
      // Offline: the server learns it at its next refresh.
    }
  }

  Future<void> _unpaired() async {
    _choice++;
    _endpointTimer?.cancel();
    channel.value = null;
    await _closeConnection();
    await _stopService();
    final reception = await _device.reception();
    if (reception.channel == Channel.unifiedpush) {
      try {
        await _distributor?.unregister();
      } on Exception {
        // The distributor is gone already.
      }
    }
    await _device.useReception(Reception.connection);
  }

  void _openConnection(Pairing pairing) {
    final identity = '${pairing.origin} ${pairing.credential}';
    if (identity == _connectedAs) return;
    _connectedAs = identity;
    unawaited(_connection?.stop());
    _connection = _connectionFor(
      pairing,
      onMessage: (message) => unawaited(_received(message)),
      onDropped: _dropped,
    )..start();
  }

  Future<void> _closeConnection() async {
    _connectedAs = null;
    final connection = _connection;
    _connection = null;
    await connection?.stop();
  }

  Future<void> _startService() async {
    try {
      await background?.startConnection();
    } on Exception {
      // Android refuses to start it while the app is in the background.
    }
  }

  Future<void> _stopService() async {
    try {
      await background?.stopConnection();
    } on Exception {
      // Not running.
    }
  }

  Future<List<String>> _installed(Distributor distributor) async {
    try {
      return await distributor.installed();
    } on Exception {
      return const [];
    }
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
