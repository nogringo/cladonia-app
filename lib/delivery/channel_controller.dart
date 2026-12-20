import 'dart:async';

import 'package:flutter/foundation.dart';

import '../accounts/accounts_controller.dart';
import '../device/device_service.dart';
import '../device/device_store.dart';
import '../protocol/api.dart';
import '../protocol/models.dart';
import '../protocol/server.dart';
import 'android_background.dart';
import 'push_connection.dart';
import 'unified_push.dart';

typedef ConnectionFactory = PushConnection Function(
  Pairing pairing, {
  required void Function(Uint8List message) onMessage,
  required void Function() onDropped,
});

/// What puts delivery at risk on Android while the app keeps its own
/// connection: battery optimization can cut it, and a distributor would
/// replace it.
typedef DeliveryRisks = ({bool batteryOptimized, bool noDistributor});

/// The way payloads reach the paired keys: a UnifiedPush distributor when
/// one is installed, a connection to the notification service otherwise.
class ChannelController {
  ChannelController({
    required this._accounts,
    required this._device,
    required this._onMessage,
    ConnectionFactory? connectionFor,
    this._distributor,
    this.background,
    this._interactive = true,
    this._endpointWait = const Duration(seconds: 30),
    this._catchUpDelay = const Duration(seconds: 3),
    this._onCatchUp,
    this._onPaired,
  }) : _connectionFor = connectionFor ?? _connect {
    if (_interactive) channel.addListener(_checkRisks);
  }

  final AccountsController _accounts;
  final DeviceService _device;
  final ConnectionFactory _connectionFor;
  final Distributor? _distributor;

  /// On Android, where the connection runs in a foreground service rather
  /// than here.
  final AndroidBackground? background;

  /// False in the engines that run without the app's window, where nothing
  /// shows the channel.
  final bool _interactive;

  /// How long a distributor has to give an endpoint before the connection
  /// takes over.
  final Duration _endpointWait;

  /// Between a connection and the look at its history, so that what the
  /// server pushed meanwhile is not counted as missed.
  final Duration _catchUpDelay;

  /// Each message that arrives, still encrypted for this device.
  final Future<void> Function(Uint8List message) _onMessage;

  /// Runs once a connection has held for [_catchUpDelay], to look for what
  /// reached the keys without it.
  final Future<void> Function()? _onCatchUp;

  /// Runs at start while a key is paired, and at each new pairing.
  final void Function()? _onPaired;

  /// The channel in use, null while no key is paired.
  final channel = ValueNotifier<Channel?>(null);

  /// Kept here so that a screen opens with them instead of showing them
  /// once checked, which pushes its content down.
  final risks = ValueNotifier<DeliveryRisks>((
    batteryOptimized: false,
    noDistributor: false,
  ));
  int _riskCheck = 0;

  /// Why the connection is in use although a distributor is installed.
  final distributorFailure = ValueNotifier<DistributorFailure?>(null);

  PushConnection? _connection;
  String? _connectedAs;
  String? _pairedAs;
  bool _following = false;
  int _choice = 0;
  Timer? _endpointTimer;
  List<String>? _distributorsSeen;
  DateTime? _checkedAt;
  Timer? _catchUpTimer;

  PushConnection? get connection => _connection;

  /// Follows the paired keys, and receives through the best channel there is.
  Future<void> start() async {
    _following = true;
    await _listen();
    if (_interactive) await _assumeLastChannel();
    _accounts.addListener(_follow);
    _follow();
  }

  /// The channel this device used last, until the choice confirms it, so that
  /// the app's first frame already shows it and its risks.
  Future<void> _assumeLastChannel() async {
    if (await _device.pairing() == null) return;
    channel.value = (await _device.reception()).channel;
    await _updateRisks();
  }

  /// For the engine UnifiedPush starts while the app is closed: receives what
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
    // Back from the battery settings, or from installing a distributor.
    _checkRisks();
    if (!_following || channel.value != Channel.connection) return;
    final distributor = _distributor;
    if (distributor != null) {
      final installed = await _installed(distributor);
      if (installed.isNotEmpty) {
        final changed = !listEquals(installed, _distributorsSeen);
        // Back from the distributor, where the user may have fixed a failure.
        if (changed || distributorFailure.value != null) await _choose();
        if (changed) return;
      }
    }
    await _startService();
  }

  /// The computer woke from sleep.
  void woke() => _connection?.reconnect();

  /// The language changed: on Android, the service's notice and its engine
  /// take it.
  Future<void> languageChanged() async {
    if (channel.value == Channel.connection) await _startService();
  }

  /// The UnifiedPush distributor in use, by the name it shows.
  Future<String?> distributorName() async {
    try {
      final package = await _distributor?.current();
      if (package == null) return null;
      return await background?.appName(package) ?? package;
    } on Exception {
      return null;
    }
  }

  /// False on Android while no UnifiedPush distributor is installed.
  Future<bool> hasDistributor() async {
    final distributor = _distributor;
    return distributor == null || (await _installed(distributor)).isNotEmpty;
  }

  void _checkRisks() => unawaited(_updateRisks());

  Future<void> _updateRisks() async {
    final check = ++_riskCheck;
    final background = this.background;
    var batteryOptimized = false;
    var noDistributor = false;
    if (background != null && channel.value == Channel.connection) {
      try {
        batteryOptimized = await background.batteryOptimized();
      } on Exception {
        // Unknown: no warning.
      }
      noDistributor = !await hasDistributor();
    }
    if (check != _riskCheck) return;
    risks.value = (
      batteryOptimized: batteryOptimized,
      noDistributor: noDistributor,
    );
  }

  void _received(Uint8List message) => unawaited(_onMessage(message));

  Future<void> _listen() async => _distributor?.listen(
    onEndpoint: (endpoint) => unawaited(_endpoint(endpoint)),
    onMessage: _received,
    onLost: (failure) => unawaited(_lost(failure)),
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
    _onPaired?.call();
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
            () => unawaited(
              _useConnection(choice, DistributorFailure.noEndpoint),
            ),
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
        if (_following) {
          await _useConnection(_choice, DistributorFailure.endpointRefused);
        }
        return;
      }
    } on Exception {
      // Offline: the server learns it at its next refresh.
    }
    if (_following && _accounts.pairing != null) await _useUnifiedPush();
  }

  /// Without the app's window, the service cannot start: the app falls back
  /// to the connection when it next opens.
  Future<void> _lost(DistributorFailure failure) async {
    _endpointTimer?.cancel();
    if (_following && _accounts.pairing != null) {
      await _useConnection(_choice, failure);
    }
  }

  Future<void> _useUnifiedPush() async {
    distributorFailure.value = null;
    channel.value = Channel.unifiedpush;
    await _closeConnection();
    await _stopService();
  }

  Future<void> _useConnection(int choice, [DistributorFailure? failure]) async {
    final pairing = _accounts.pairing;
    if (choice != _choice || pairing == null) return;
    distributorFailure.value = failure;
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
    distributorFailure.value = null;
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
    _catchUpTimer?.cancel();
    unawaited(_connection?.stop());
    final connection = _connectionFor(
      pairing,
      onMessage: _received,
      onDropped: _dropped,
    );
    connection.state.addListener(() {
      if (connection.state.value != PushState.connected) return;
      final catchUp = _onCatchUp;
      if (catchUp == null) return;
      _catchUpTimer?.cancel();
      _catchUpTimer = Timer(_catchUpDelay, () => unawaited(catchUp()));
    });
    _connection = connection..start();
  }

  Future<void> _closeConnection() async {
    _connectedAs = null;
    _catchUpTimer?.cancel();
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
