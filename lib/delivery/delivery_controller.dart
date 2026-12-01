import 'dart:async';

import 'package:flutter/foundation.dart';

import '../accounts/accounts_controller.dart';
import '../device/device_service.dart';
import '../device/device_store.dart';
import '../history/history_item.dart';
import '../l10n/generated/app_localizations.dart';
import '../messages/direct_messages.dart';
import '../protocol/api.dart';
import '../protocol/models.dart';
import '../protocol/payload.dart';
import '../protocol/server.dart';
import '../settings/mutes.dart';
import 'android_background.dart';
import 'conversations.dart';
import 'notification_text.dart';
import 'notifier.dart';
import 'pictures.dart';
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
    this._catchUpDelay = const Duration(seconds: 3),
    this._onReceived,
    this._pictures,
    this._messages,
  }) : _connectionFor = connectionFor ?? _connect {
    if (_interactive) channel.addListener(_checkRisks);
  }

  final AccountsController _accounts;
  final DeviceService _device;
  final Notifier _notifier;

  /// The texts in the language chosen, read again for each notification.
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

  /// Between a connection and the look at its history, so that what the
  /// server pushed meanwhile is not counted as missed.
  final Duration _catchUpDelay;

  /// Each payload received and each event caught up, for the list of
  /// notifications and, on Android, the app's window.
  final void Function(Payload payload)? _onReceived;

  /// Loads senders' pictures, unless the device turned them off.
  final PictureSource? _pictures;

  /// Decrypts direct messages for the keys this device logged in with.
  final MessageOpener? _messages;

  late final _conversations = Conversations(_device);

  /// One at a time, since each adds to what the previous one showed.
  Future<void> _showing = Future.value();

  /// The channel in use, null while no key is paired.
  final channel = ValueNotifier<Channel?>(null);

  /// When this device last received a notification, through any engine.
  final lastArrival = ValueNotifier<DateTime?>(null);

  /// Kept here so that a screen opens with them instead of showing them
  /// once checked, which pushes its content down.
  final risks = ValueNotifier<DeliveryRisks>((
    batteryOptimized: false,
    noDistributor: false,
  ));
  int _riskCheck = 0;

  PushConnection? _connection;
  String? _connectedAs;
  String? _pairedAs;
  bool _following = false;
  int _choice = 0;
  Timer? _endpointTimer;
  List<String>? _distributorsSeen;
  DateTime? _checkedAt;
  Timer? _catchUpTimer;
  final _shown = <String>{};

  static const _historyPage = 100;
  static const _historyPages = 5;

  PushConnection? get connection => _connection;

  /// Follows the paired keys, and receives through the best channel there is.
  Future<void> start() async {
    _following = true;
    await _reloadArrival();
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
    // Back from the battery settings, or from installing a distributor.
    _checkRisks();
    // UnifiedPush may have started the app without its window meanwhile.
    await _reloadArrival();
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

  /// The computer woke from sleep.
  void woke() => _connection?.reconnect();

  /// The language changed: the actions' titles, and on Android the service's
  /// notice and its engine, take it.
  Future<void> languageChanged() async {
    await _notifier.relabel();
    if (channel.value == Channel.connection) await _startService();
  }

  /// What the Android service's engine received, handed to the window.
  Future<void> forwarded(Payload payload) async {
    await _reloadArrival();
    _onReceived?.call(payload);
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

  /// Throws [ApiException] 429 within a minute of the last test.
  Future<void> sendTest() async {
    final pairing = _accounts.pairing;
    if (pairing != null) await _device.api(pairing).requestTest();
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
        mutes: mutesOfferedFor(conversation.events),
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
    _catchUpTimer?.cancel();
    unawaited(_connection?.stop());
    final connection = _connectionFor(
      pairing,
      onMessage: (message) => unawaited(_received(message)),
      onDropped: _dropped,
    );
    connection.state.addListener(() {
      if (connection.state.value != PushState.connected) return;
      _catchUpTimer?.cancel();
      _catchUpTimer = Timer(_catchUpDelay, () => unawaited(_catchUp()));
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

  Future<void> _received(Uint8List message) async {
    final Payload payload;
    try {
      payload = await _device.open(message);
    } on Exception {
      // Not for this device's keys, or not a payload this app can read.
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

  Future<void> _reloadArrival() async {
    final stored = await _device.lastArrival();
    final known = lastArrival.value;
    if (stored != null && (known == null || stored.isAfter(known))) {
      lastArrival.value = stored;
    }
  }

  /// After a time without a connection, what reached the keys meanwhile shows
  /// as one notification, or as itself when it is alone.
  Future<void> _catchUp() async {
    final pairing = _accounts.pairing;
    if (pairing == null) return;
    final upTo = await _device.historyUpTo();
    final api = _device.api(pairing);
    final missed = <HistoryEntry>[];
    DateTime? newest;
    int? before;
    try {
      pages:
      for (var page = 0; page < _historyPages; page++) {
        final entries = await api.history(before: before, limit: _historyPage);
        for (final entry in entries) {
          newest ??= entry.createdAt;
          if (upTo == null || !entry.createdAt.isAfter(upTo)) break pages;
          missed.add(entry);
        }
        if (entries.length < _historyPage) break;
        before = entries.last.id;
      }
    } on Exception {
      return;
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
        if (!_shown.contains(item.eventId)) item,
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
