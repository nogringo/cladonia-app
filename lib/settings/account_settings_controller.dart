import 'dart:async';

import 'package:flutter/foundation.dart';

import '../profiles/profile.dart';
import '../protocol/api.dart';
import '../protocol/models.dart';

enum SettingsStatus { loading, ready, failed }

/// The settings and the mutes of one key, which the server keeps for all its
/// devices (docs/protocol.md, section 4).
class AccountSettingsController extends ChangeNotifier {
  AccountSettingsController({
    required this.pubkey,
    required this._api,
    required this._fetchProfiles,
  });

  final String pubkey;
  final CladoniaApi _api;
  final Future<Map<String, Profile>> Function(List<String> pubkeys)
  _fetchProfiles;

  SettingsStatus _status = SettingsStatus.loading;
  KeySettings? _stored;
  KeySettings? _settings;
  List<Mute> _mutes = const [];
  Map<String, Profile> _profiles = const {};
  Future<void> _saving = Future.value();
  bool _disposed = false;

  SettingsStatus get status => _status;

  /// What shows, which may not be stored yet.
  KeySettings? get settings => _settings;

  /// The mutes made from the app, newest first.
  List<Mute> get mutes => _mutes;

  /// The profiles of the muted accounts, as far as they were found.
  Profile? profileOf(String pubkey) => _profiles[pubkey];

  Future<void> load() async {
    _status = SettingsStatus.loading;
    _notify();
    late KeySettings settings;
    late List<Mute> mutes;
    try {
      await Future.wait([
        _api.settings(pubkey).then((value) => settings = value),
        _api.mutes(pubkey).then((value) => mutes = value),
      ]);
    } on Exception {
      _status = SettingsStatus.failed;
      _notify();
      return;
    }
    _stored = _settings = settings;
    _mutes = _newestFirst(mutes);
    _status = SettingsStatus.ready;
    _notify();
    final accounts = [
      for (final mute in _mutes)
        if (mute.kind == MuteKind.account) mute.target,
    ];
    if (accounts.isEmpty) return;
    _profiles = await _fetchProfiles(accounts);
    _notify();
  }

  /// Shows [next] at once and stores it. When the server refuses it or cannot
  /// be reached, the stored settings show again and the error is rethrown.
  Future<void> update(KeySettings next) async {
    _settings = next;
    _notify();
    final saved = _saving.then((_) => _api.saveSettings(pubkey, next));
    _saving = saved.then((_) {}, onError: (_) {});
    try {
      _stored = await saved;
    } on Exception {
      if (identical(_settings, next)) {
        _settings = _stored;
        _notify();
      }
      rethrow;
    }
    if (identical(_settings, next)) {
      _settings = _stored;
      _notify();
    }
  }

  /// Takes [mute] off the list at once; it comes back, and the error is
  /// rethrown, when the server cannot be reached.
  Future<void> unmute(Mute mute) async {
    _mutes = [
      for (final other in _mutes)
        if (!identical(other, mute)) other,
    ];
    _notify();
    try {
      await _api.unmute(pubkey, mute.kind, mute.target);
    } on Exception {
      _mutes = _newestFirst([..._mutes, mute]);
      _notify();
      rethrow;
    }
  }

  /// The screen may close while a request is under way.
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

List<Mute> _newestFirst(List<Mute> mutes) => [...mutes]
  ..sort(
    (a, b) => (b.createdAt?.millisecondsSinceEpoch ?? 0).compareTo(
      a.createdAt?.millisecondsSinceEpoch ?? 0,
    ),
  );
