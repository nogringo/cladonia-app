import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../accounts/accounts_controller.dart';
import '../device/device_service.dart';
import '../protocol/payload.dart';
import 'history_cache.dart';
import 'history_item.dart';

enum HistoryStatus { loading, ready, failed }

/// The notifications of the last 7 days (docs/protocol.md, section 7),
/// merged with what this device receives, newest first.
class HistoryController extends ChangeNotifier {
  HistoryController({
    required this._accounts,
    required this._device,
    required this._cache,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final AccountsController _accounts;
  final DeviceService _device;
  final HistoryCache _cache;
  final DateTime Function() _now;

  static const pageSize = 50;
  static const kept = Duration(days: 7);
  static const maxItems = 500;

  List<HistoryItem> _items = const [];
  HistoryStatus _status = HistoryStatus.loading;
  bool _hasMore = false;
  bool _loadingMore = false;
  Future<void>? _refreshing;
  Future<void> _saving = Future.value();
  String? _pairedAs;
  List<String> _keys = const [];

  List<HistoryItem> get items => _items;
  HistoryStatus get status => _status;

  /// Older notifications are on the server.
  bool get hasMore => _hasMore;

  /// Shows what the device kept, then follows the paired keys.
  Future<void> start() async {
    List<HistoryItem> cached;
    try {
      cached = await _cache.load();
    } on Exception {
      cached = [];
    }
    _items = _tidy(cached, _keys);
    if (_items.isNotEmpty) _status = HistoryStatus.ready;
    notifyListeners();
    _accounts.addListener(_follow);
    _follow();
  }

  /// Reads the newest page again: new events come in, deleted ones go.
  Future<void> refresh() =>
      _refreshing ??= _refresh().whenComplete(() => _refreshing = null);

  Future<void> loadMore() async {
    final pairing = _accounts.pairing;
    final before = _items
        .map((item) => item.serverId)
        .nonNulls
        .fold<int?>(null, (smallest, id) => min(smallest ?? id, id));
    if (pairing == null || before == null || !_hasMore || _loadingMore) {
      return;
    }
    _loadingMore = true;
    try {
      final entries = await _device
          .api(pairing)
          .history(before: before, limit: pageSize);
      if (!_isCurrent(pairing.credential)) return;
      final byId = {for (final item in _items) item.eventId: item};
      for (final item in itemsOf(entries)) {
        byId.update(
          item.eventId,
          (existing) => existing.merge(item),
          ifAbsent: () => item,
        );
      }
      _hasMore = entries.length == pageSize;
      _set(byId.values.toList());
    } on Exception {
      // Offline: the end of the list offers it again.
    } finally {
      _loadingMore = false;
    }
  }

  /// What this device received, by push or over its connection.
  void received(Payload payload) {
    if (!isEvent(payload) || _accounts.pairing == null) return;
    final item = HistoryItem(payload: payload);
    final byId = {for (final item in _items) item.eventId: item};
    byId.update(
      item.eventId,
      (existing) => existing.merge(item),
      ifAbsent: () => item,
    );
    _status = HistoryStatus.ready;
    _set(byId.values.toList());
  }

  void _follow() {
    if (!_accounts.loaded) return;
    final pairing = _accounts.pairing;
    if (pairing == null) {
      if (_pairedAs == null && _items.isEmpty) {
        _status = HistoryStatus.ready;
        notifyListeners();
        return;
      }
      _pairedAs = null;
      _keys = const [];
      _hasMore = false;
      _status = HistoryStatus.ready;
      _items = const [];
      _saving = _saving.then((_) => _cache.clear()).catchError((_) {});
      notifyListeners();
      return;
    }
    final keys = pairing.keys;
    final identity = '${pairing.origin} ${pairing.credential}';
    if (identity == _pairedAs && listEquals(keys, _keys)) return;
    final added =
        identity != _pairedAs || keys.any((key) => !_keys.contains(key));
    _pairedAs = identity;
    _keys = keys;
    _set(_items);
    if (added) unawaited(refresh());
  }

  Future<void> _refresh() async {
    final pairing = _accounts.pairing;
    if (pairing == null) return;
    final List<HistoryItem> fetched;
    final bool full;
    try {
      final entries = await _device.api(pairing).history(limit: pageSize);
      fetched = itemsOf(entries);
      full = entries.length == pageSize;
    } on Exception {
      if (_items.isEmpty) _status = HistoryStatus.failed;
      notifyListeners();
      return;
    }
    if (!_isCurrent(pairing.credential)) return;
    final ids = {for (final item in fetched) item.eventId};
    final newest = fetched.firstOrNull?.payload.at;
    // Older pages are read again on demand, so that no gap opens between
    // them and the first one. What arrived since the request stays.
    final arrived = [
      for (final item in _items)
        if (item.serverId == null &&
            !ids.contains(item.eventId) &&
            (newest == null || !item.payload.at.isBefore(newest)))
          item,
    ];
    _hasMore = full;
    _status = HistoryStatus.ready;
    _set([...fetched, ...arrived]);
  }

  bool _isCurrent(String credential) =>
      _accounts.pairing?.credential == credential;

  void _set(List<HistoryItem> items) {
    _items = _tidy(items, _keys);
    notifyListeners();
    final snapshot = _items;
    _saving = _saving
        .then((_) => _cache.save(snapshot))
        .catchError((Object _) {});
  }

  /// Newest first, within 7 days, for the keys still paired.
  List<HistoryItem> _tidy(List<HistoryItem> items, List<String> keys) {
    final since = _now().subtract(kept);
    final tidy = <HistoryItem>[];
    for (final item in items) {
      if (item.payload.at.isBefore(since)) continue;
      if (keys.isEmpty) {
        tidy.add(item);
        continue;
      }
      final concerned = item.payload.keys.where(keys.contains).toList();
      if (concerned.isEmpty) continue;
      tidy.add(
        concerned.length == item.payload.keys.length
            ? item
            : HistoryItem(
                payload: item.payload.copyWith(keys: concerned),
                serverId: item.serverId,
              ),
      );
    }
    tidy.sort((a, b) {
      final byTime = b.payload.at.compareTo(a.payload.at);
      return byTime != 0
          ? byTime
          : (b.serverId ?? 0).compareTo(a.serverId ?? 0);
    });
    return tidy.length > maxItems ? tidy.sublist(0, maxItems) : tidy;
  }
}
