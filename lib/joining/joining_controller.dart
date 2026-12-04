import 'dart:async';

import 'package:dostr_signer/dostr_signer.dart';
import 'package:flutter/foundation.dart';

import '../accounts/accounts_controller.dart';
import '../device/device_service.dart';
import '../login/key_login.dart';
import '../protocol/api.dart';
import '../protocol/models.dart';
import '../protocol/payload.dart';

/// Whether the keys this app logged in with have an account, and their ways
/// into one (app.md, section 4.1). A key paired from the website has no
/// login here, and none of this.
class JoiningController extends ChangeNotifier {
  JoiningController({required this._accounts, required this._device}) {
    _accounts.addListener(_followAccounts);
    if (_accounts.loaded) unawaited(_followAccounts());
  }

  final AccountsController _accounts;
  final DeviceService _device;

  final _memberships = <String, Membership>{};
  final _asking = <String>{};
  Set<String> _logins = {};

  Membership? of(String pubkey) => _memberships[pubkey];

  /// The keys of this device known to have no account, in pairing order.
  List<String> get outsiders => [
    for (final key in _accounts.keys)
      if (_memberships[key]?.member == false) key,
  ];

  /// The keys logged in here that the server names as its operators.
  List<String> get operators => [
    for (final key in _accounts.keys)
      if (_memberships[key]?.operator ?? false) key,
  ];

  /// Whether every key of this device is known to have no account, so no
  /// event can reach it.
  bool get allOutsiders =>
      _accounts.keys.isNotEmpty && outsiders.length == _accounts.keys.length;

  @override
  void dispose() {
    _accounts.removeListener(_followAccounts);
    super.dispose();
  }

  /// Asks about each key logged in since, and forgets the keys that left.
  Future<void> _followAccounts() async {
    final logins = await _device.logins();
    _logins = {
      for (final key in _accounts.keys)
        if (logins.containsKey(key)) key,
    };
    final before = _memberships.length;
    _memberships.removeWhere((key, _) => !_logins.contains(key));
    if (_memberships.length != before) notifyListeners();
    for (final key in _logins) {
      if (!_memberships.containsKey(key) && !_asking.contains(key)) {
        unawaited(_quietly(refresh(key)));
      }
    }
  }

  /// Asks the server about [pubkey]. A session that is over opens again with
  /// a private key, which asks nothing, or with [interactive] only, since a
  /// signer may ask the user.
  Future<void> refresh(String pubkey, {bool interactive = false}) async {
    _asking.add(pubkey);
    try {
      _memberships[pubkey] = await _device.withSession(
        pubkey,
        (api) => api.membership(),
        signerOf: interactive ? _accounts.signers.of : _silently,
      );
      notifyListeners();
    } finally {
      _asking.remove(pubkey);
    }
  }

  NostrSigner _silently(KeyLogin login) => switch (login) {
    PrivateKeyLogin() => _accounts.signers.of(login),
    _ => throw const SessionNeeded(),
  };

  Future<void> accept(String pubkey, Invitation invitation) =>
      _act(pubkey, (api) => api.acceptInvitation(invitation.account));

  Future<void> decline(String pubkey, Invitation invitation) =>
      _act(pubkey, (api) => api.declineInvitation(invitation.account));

  Future<void> sendRequest(String pubkey, String message) =>
      _act(pubkey, (api) => api.sendRequest(message));

  Future<void> withdrawRequest(String pubkey) =>
      _act(pubkey, (api) => api.withdrawRequest());

  Future<void> _act(
    String pubkey,
    Future<void> Function(CladoniaApi api) action,
  ) async {
    _memberships[pubkey] = await _device.withSession(pubkey, (api) async {
      await action(api);
      return api.membership();
    }, signerOf: _accounts.signers.of);
    notifyListeners();
  }

  /// A notification of joining: the key's state changed on the server.
  void received(Payload payload) {
    if (!payload.type.isJoining) return;
    for (final key in payload.keys.where(_logins.contains)) {
      unawaited(_quietly(refresh(key)));
    }
  }

  /// Offline, or the session is over: what was known stays.
  Future<void> _quietly(Future<void> refreshing) async {
    try {
      await refreshing;
    } on Exception {
      return;
    }
  }
}
