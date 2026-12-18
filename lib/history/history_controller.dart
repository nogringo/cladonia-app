import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../accounts/accounts_controller.dart';
import '../device/device_service.dart';
import '../messages/direct_messages.dart';
import '../protocol/models.dart';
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
    this._messages,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final AccountsController _accounts;
  final DeviceService _device;
  final HistoryCache _cache;

  /// Decrypts direct messages for the keys this device logged in with.
  final MessageOpener? _messages;
  final DateTime Function() _now;

  static const pageSize = 50;
  static const kept = Duration(days: 7);
  static const maxItems = 500;

  /// In a row, before the signer is left alone until the next refresh.
  static const _maxFailures = 3;

  /// Every item, the hidden ones included, so that they stay hidden.
  List<HistoryItem> _all = const [];
  List<HistoryItem> _items = const [];
  HistoryStatus _status = HistoryStatus.loading;
  bool _hasMore = false;
  bool _loadingMore = false;

  /// The smallest id the server gave, where the next page starts.
  int? _oldest;
  Future<void>? _refreshing;
  Future<void> _saving = Future.value();
  String? _pairedAs;
  List<String> _keys = const [];

  /// The events of direct messages the history gave, until they are read.
  final _events = <String, Map<String, Object?>>{};

  /// Direct messages that could not be read since the last refresh.
  final _unread = <String>{};
  bool _reading = false;

  List<HistoryItem> get items => _items;

  /// When the newest event of the list arrived, the hidden ones included.
  DateTime? get newest => _all.firstOrNull?.payload.at;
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
    _use(_tidy(_withoutDeleted(cached, await _deleted()), _keys));
    if (_items.isNotEmpty) _status = HistoryStatus.ready;
    notifyListeners();
    _accounts.addListener(_follow);
    _follow();
  }

  /// Reads the newest page again: new events come in, deleted ones go.
  Future<void> refresh() =>
      _refreshing ??= _refresh().whenComplete(() => _refreshing = null);

  /// Reads the page before the last one, and the ones before it while
  /// nothing shows: a page may hold only what this device hides.
  Future<void> loadMore() async {
    if (_loadingMore) return;
    _loadingMore = true;
    try {
      while (await _older() && _items.isEmpty && _hasMore) {}
    } finally {
      _loadingMore = false;
    }
    if (_items.isEmpty && _hasMore && _status == HistoryStatus.loading) {
      _status = HistoryStatus.failed;
      notifyListeners();
    }
  }

  /// Whether the page before the last one was read.
  Future<bool> _older() async {
    final pairing = _accounts.pairing;
    final before = _oldest;
    if (pairing == null || before == null || !_hasMore) return false;
    try {
      final entries = await _device
          .api(pairing)
          .history(before: before, limit: pageSize);
      if (!_isCurrent(pairing.credential)) return false;
      _remember(entries);
      final byId = {for (final item in _all) item.eventId: item};
      for (final item in itemsOf(entries)) {
        byId.update(
          item.eventId,
          (existing) => existing.merge(item),
          ifAbsent: () => item,
        );
      }
      _hasMore = entries.length == pageSize;
      _oldest = _smallestId(entries) ?? before;
      _status = HistoryStatus.ready;
      _set(byId.values.toList());
      return true;
    } on Exception {
      // Offline: the end of the list offers it again.
      return false;
    }
  }

  static int? _smallestId(List<HistoryEntry> entries) => entries.fold<int?>(
    null,
    (smallest, entry) => min(smallest ?? entry.id, entry.id),
  );

  /// An event deleted or removed from this device leaves the list at once.
  void hide(String id) {
    if (!_all.any((item) => item.eventId == id && !item.hidden)) return;
    _set(_withoutDeleted(_all, {id}));
  }

  /// An event whose removal was undone comes back.
  void unhide(String id) {
    if (!_all.any((item) => item.eventId == id && item.hidden)) return;
    _set([
      for (final item in _all)
        if (item.eventId == id)
          HistoryItem(payload: item.payload, serverId: item.serverId)
        else
          item,
    ]);
  }

  /// Any engine may have deleted or removed events, such as from a
  /// notification.
  Future<Set<String>> _deleted() async {
    try {
      return await _device.deletedMessages();
    } on Exception {
      return const {};
    }
  }

  static List<HistoryItem> _withoutDeleted(
    List<HistoryItem> items,
    Set<String> deleted,
  ) => [
    for (final item in items)
      if (deleted.contains(item.eventId) && !item.hidden)
        HistoryItem(
          payload: item.payload,
          serverId: item.serverId,
          hidden: true,
        )
      else
        item,
  ];

  /// What this device received, by push or over its connection, already
  /// decrypted when it is a direct message the notification could read.
  void received(Payload payload) {
    if (!isEvent(payload) || _accounts.pairing == null) return;
    final item = HistoryItem(payload: payload);
    final byId = {for (final item in _all) item.eventId: item};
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
      if (_pairedAs == null && _all.isEmpty) {
        _status = HistoryStatus.ready;
        notifyListeners();
        return;
      }
      _pairedAs = null;
      _keys = const [];
      _hasMore = false;
      _oldest = null;
      _status = HistoryStatus.ready;
      _use(const []);
      _events.clear();
      _saving = _saving.then((_) => _cache.clear()).catchError((_) {});
      notifyListeners();
      return;
    }
    final keys = pairing.keys;
    final identity = '${pairing.origin} ${pairing.credential}';
    if (identity == _pairedAs && listEquals(keys, _keys)) return;
    final added =
        identity != _pairedAs || keys.any((key) => !_keys.contains(key));
    if (identity != _pairedAs) {
      _hasMore = false;
      _oldest = null;
    }
    _pairedAs = identity;
    _keys = keys;
    _set(_all);
    if (added) unawaited(refresh());
  }

  Future<void> _refresh() async {
    final pairing = _accounts.pairing;
    if (pairing == null) return;
    final api = _device.api(pairing);
    final entries = <HistoryEntry>[];
    var fetched = const <HistoryItem>[];
    var deleted = const <String>{};
    var full = true;
    // The list starts at the first page that shows something, since a page
    // may hold only what this device hides.
    while (full && _tidy(fetched, _keys).every((item) => item.hidden)) {
      final List<HistoryEntry> page;
      try {
        page = await api.history(before: _smallestId(entries), limit: pageSize);
      } on Exception {
        if (_items.isEmpty) _status = HistoryStatus.failed;
        notifyListeners();
        return;
      }
      if (entries.isEmpty) deleted = await _deleted();
      if (!_isCurrent(pairing.credential)) return;
      entries.addAll(page);
      full = page.length == pageSize;
      final known = {for (final item in _all) item.eventId: item};
      fetched = _withoutDeleted([
        for (final item in itemsOf(entries))
          if (known[item.eventId] case final old? when old.read)
            old.merge(item)
          else
            item,
      ], deleted);
    }
    final ids = {for (final item in fetched) item.eventId};
    final newest = fetched.firstOrNull?.payload.at;
    // Older pages are read again on demand, so that no gap opens between
    // them and the first one. What arrived since the request stays.
    final arrived = [
      for (final item in _all)
        if (item.serverId == null &&
            !ids.contains(item.eventId) &&
            (newest == null || !item.payload.at.isBefore(newest)))
          item,
    ];
    _remember(entries);
    _unread.clear();
    _hasMore = full;
    _oldest = _smallestId(entries);
    _status = HistoryStatus.ready;
    _set(_withoutDeleted([...fetched, ...arrived], deleted));
  }

  void _remember(List<HistoryEntry> entries) {
    for (final entry in entries) {
      if ((entry.payload.id, entry.event) case (final id?, final event?)) {
        _events[id] = event;
      }
    }
  }

  /// Decrypts the direct messages of the keys this device logged in with,
  /// one at a time. What it read is kept, so it is never asked again.
  Future<void> _read() async {
    final messages = _messages;
    if (messages == null || _reading) return;
    _reading = true;
    final pairedAs = _pairedAs;
    try {
      final logins = (await _device.logins()).keys.toSet();
      var failures = 0;
      while (failures < _maxFailures) {
        final next = _all
            .where(
              (item) =>
                  item.payload.type == PayloadType.dm &&
                  !item.read &&
                  !_unread.contains(item.eventId) &&
                  item.payload.keys.any(logins.contains),
            )
            .firstOrNull;
        if (next == null) break;
        final payload = next.payload;
        final opened = await messages.open(
          payload,
          event: _events[next.eventId],
        );
        if (_pairedAs != pairedAs) return;
        if (opened != null && opened.participants == null) {
          _unread.add(next.eventId);
          failures++;
          continue;
        }
        failures = 0;
        _events.remove(next.eventId);
        _set([
          for (final item in _all)
            if (item.eventId != next.eventId)
              item
            else
              HistoryItem(
                payload: (opened ?? item.payload).copyWith(
                  keys: item.payload.keys,
                ),
                serverId: item.serverId,
                hidden: opened == null,
              ),
        ]);
      }
    } on Exception {
      // The logins could not be read: tried again at the next change.
    } finally {
      _reading = false;
    }
  }

  bool _isCurrent(String credential) =>
      _accounts.pairing?.credential == credential;

  void _use(List<HistoryItem> all) {
    _all = all;
    _items = List.unmodifiable([
      for (final item in all)
        if (!item.hidden) item,
    ]);
  }

  void _set(List<HistoryItem> items) {
    _use(_tidy(items, _keys));
    // The list is not known to be empty until the older pages are read.
    final unsettled = _items.isEmpty && _hasMore;
    if (unsettled) _status = HistoryStatus.loading;
    notifyListeners();
    final snapshot = _all;
    _saving = _saving
        .then((_) => _cache.save(snapshot))
        .catchError((Object _) {});
    unawaited(_read());
    if (unsettled) unawaited(loadMore());
  }

  /// Newest first, within 7 days, for the keys still paired. The hidden ones
  /// do not count in [maxItems], or enough of them would push out what shows.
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
                hidden: item.hidden,
              ),
      );
    }
    tidy.sort((a, b) {
      final byTime = b.payload.at.compareTo(a.payload.at);
      return byTime != 0
          ? byTime
          : (b.serverId ?? 0).compareTo(a.serverId ?? 0);
    });
    var shown = 0;
    return [
      for (final item in tidy)
        if (item.hidden || shown++ < maxItems) item,
    ];
  }
}
