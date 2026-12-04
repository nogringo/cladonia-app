import 'dart:async';

import 'package:dostr_signer/dostr_signer.dart';
import 'package:flutter/foundation.dart';

import '../accounts/accounts_controller.dart';
import '../device/device_service.dart';
import '../joining/joining_controller.dart';
import '../login/key_login.dart';
import '../protocol/api.dart';
import '../protocol/models.dart';
import '../protocol/payload.dart';

/// The access requests an operator answers (docs/protocol.md, section 10),
/// through the session of an operator key logged in here. A key paired from
/// the website has no session here, and answers on the website.
class AdminController extends ChangeNotifier {
  AdminController({
    required this._accounts,
    required this._device,
    required this._joining,
  }) {
    _joining.addListener(notifyListeners);
  }

  final AccountsController _accounts;
  final DeviceService _device;
  final JoiningController _joining;

  OperatorRequests? _requests;
  int? _againAfterDays;

  /// The operator key this device answers with, once the server said so.
  String? get operator => _joining.operators.firstOrNull;

  /// Null until loaded.
  OperatorRequests? get requests => _requests;

  /// How many days a refused key waits before it can ask again, once known.
  int? get againAfterDays => _againAfterDays;

  /// The requests that wait, as last seen.
  int get pending {
    if (_requests case final requests?) return requests.pending.length;
    final key = operator;
    return key == null ? 0 : _joining.of(key)?.pendingRequests ?? 0;
  }

  @override
  void dispose() {
    _joining.removeListener(notifyListeners);
    super.dispose();
  }

  /// A session that is over opens again with a private key, which asks
  /// nothing, or with [interactive] only, since a signer may ask the user.
  Future<void> load(String pubkey, {bool interactive = false}) async {
    _requests = await _device.withSession(pubkey, (api) async {
      if (_againAfterDays == null) {
        try {
          _againAfterDays = await api.requestAgainAfterDays();
        } on Exception {
          // The refusal question goes without the delay.
        }
      }
      return api.operatorRequests();
    }, signerOf: interactive ? _accounts.signers.of : _silently);
    notifyListeners();
  }

  NostrSigner _silently(KeyLogin login) => switch (login) {
    PrivateKeyLogin() => _accounts.signers.of(login),
    _ => throw const SessionNeeded(),
  };

  Future<void> accept(String pubkey, RequestRow request) =>
      _answer(pubkey, (api) => api.acceptRequest(request.id));

  Future<void> refuse(String pubkey, RequestRow request) =>
      _answer(pubkey, (api) => api.refuseRequest(request.id));

  /// Loads again after a failure too: another operator, or the key itself,
  /// may have ended the request first.
  Future<void> _answer(
    String pubkey,
    Future<void> Function(CladoniaApi api) action,
  ) async {
    try {
      await _device.withSession(pubkey, action, signerOf: _accounts.signers.of);
    } finally {
      await _quietly(load(pubkey));
    }
  }

  /// A new request reached one of the operator's keys.
  void received(Payload payload) {
    if (payload.type != PayloadType.request) return;
    unawaited(refresh());
  }

  /// Withdrawn requests and answers given on the website send nothing.
  Future<void> refresh() async {
    if (operator case final key?) await _quietly(load(key));
  }

  /// Offline, or the session is over: what was known stays.
  Future<void> _quietly(Future<void> loading) async {
    try {
      await loading;
    } on Exception {
      return;
    }
  }
}

/// Taps on access request notifications. When one of their keys has a login
/// here, the app shows its own screen, once its window is ready.
class AdminTaps extends ChangeNotifier {
  AdminTaps(this._device);

  final DeviceService _device;
  String? _pending;

  /// Whether the app shows [payload] itself, rather than the website.
  Future<bool> take(Payload payload) async {
    if (payload.type != PayloadType.request) return false;
    final logins = await _device.logins();
    final key = payload.keys.where(logins.containsKey).firstOrNull;
    if (key == null) return false;
    _pending = key;
    notifyListeners();
    return true;
  }

  /// The key whose screen a tap asked for, once.
  String? next() {
    final key = _pending;
    _pending = null;
    return key;
  }
}
