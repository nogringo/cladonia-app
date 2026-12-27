import 'dart:async';

import 'package:flutter/foundation.dart';

import '../device/device_service.dart';
import '../device/device_store.dart';
import '../login/key_login.dart';
import '../login/signers.dart';
import '../profiles/profile.dart';
import '../profiles/profile_source.dart';
import '../protocol/api.dart';
import '../protocol/models.dart';
import '../protocol/pairing_link.dart';
import '../protocol/payload.dart';
import '../protocol/server.dart';
import '../settings/mutes.dart';

/// The keys paired with this device, and their profiles.
class AccountsController extends ChangeNotifier {
  AccountsController({
    required this._device,
    required this._store,
    required this._profileSource,
    required this.signers,
  });

  /// Where logins come from.
  final Signers signers;

  final DeviceService _device;
  final DeviceStore _store;
  final ProfileSource Function(Uri origin) _profileSource;

  Pairing? _pairing;
  Map<String, Profile> _profiles = {};
  Map<String, KeyLogin> _logins = {};
  bool _loaded = false;

  bool get loaded => _loaded;

  Pairing? get pairing => _pairing;

  /// Whether this device can sign for one of [payload]'s keys.
  bool signsFor(Payload payload) => payload.keys.any(_logins.containsKey);

  /// Whether signing for [payload]'s keys asks another app or device, where
  /// the user may have to approve.
  bool asksSigner(Payload payload) =>
      switch (payload.keys.map((key) => _logins[key]).nonNulls.firstOrNull) {
        null || PrivateKeyLogin() => false,
        RemoteSignerLogin() || SignerAppLogin() => true,
      };

  /// The server this device is registered with.
  Uri? get origin => _pairing?.origin;

  /// Where a login goes.
  Uri get loginOrigin => origin ?? defaultOrigin;

  /// In hex, in the order they were paired.
  List<String> get keys => _pairing?.keys ?? const [];

  Profile? profileOf(String pubkey) => _profiles[pubkey];

  /// The profile's name, or the short npub without one.
  String label(String pubkey) => _profiles[pubkey]?.name ?? shortNpub(pubkey);

  /// The routes of this device, null while no key is paired.
  CladoniaApi? get api => switch (_pairing) {
    final pairing? => _device.api(pairing),
    null => null,
  };

  /// The profiles of other keys, such as the muted ones; empty when the
  /// relays cannot be reached.
  Future<Map<String, Profile>> fetchProfiles(List<String> pubkeys) async {
    final origin = this.origin;
    if (origin == null || pubkeys.isEmpty) return {};
    try {
      return await _profileSource(origin).fetch(pubkeys);
    } on Exception {
      return {};
    }
  }

  /// Mutes the author or the thread of [payload], for the keys it concerns.
  Future<void> mute(Payload payload, MuteKind kind) async {
    if (muteTarget(payload, kind) case final target?) {
      await _device.mute(payload.keys, kind, target);
    }
  }

  Future<void> unmute(Payload payload, MuteKind kind) async {
    if (muteTarget(payload, kind) case final target?) {
      await _device.unmute(payload.keys, kind, target);
    }
  }

  /// Shows what this device kept, then catches up with the server unless
  /// [refresh] is false.
  Future<void> load({bool refresh = true}) async {
    _pairing = await _store.pairing();
    _profiles = await _store.profiles();
    await _readLogins();
    _loaded = true;
    notifyListeners();
    if (refresh) unawaited(this.refresh());
  }

  Future<void> pair(PairingLink link) async {
    await _device.pair(link);
    _pairing = await _device.pairing();
    notifyListeners();
    unawaited(_refreshProfiles());
  }

  /// Logs in with [login] and pairs its key, then disposes its signer.
  Future<void> logIn(SignerLogin login) async {
    try {
      await _device.logIn(loginOrigin, login.login, login.signer);
    } finally {
      unawaited(login.signer.dispose());
    }
    _pairing = await _device.pairing();
    await _readLogins();
    notifyListeners();
    unawaited(_refreshProfiles());
  }

  Future<void> remove(String pubkey) async {
    _pairing = await _device.removeKey(pubkey);
    await _readLogins();
    _profiles = {..._profiles}..remove(pubkey);
    await _store.saveProfiles(_profiles);
    notifyListeners();
  }

  /// Leaves a server that cannot be reached, with every key.
  Future<void> forgetServer() async {
    await _device.forgetPairing();
    _pairing = null;
    _logins = {};
    _profiles = {};
    await _store.saveProfiles(_profiles);
    notifyListeners();
  }

  /// Follows the server: keys removed elsewhere go, and so does a device the
  /// server forgot.
  Future<void> refresh() async {
    try {
      _pairing = await _device.refresh();
      await _readLogins();
      notifyListeners();
    } on Exception {
      // Offline or the server is down: what this device kept still shows.
    }
    await _refreshProfiles();
  }

  Future<void> _readLogins() async => _logins = {
    for (final MapEntry(:key, :value) in (await _device.logins()).entries)
      key: value.login,
  };

  Future<void> _refreshProfiles() async {
    final pairing = _pairing;
    if (pairing == null) return;
    final Map<String, Profile> fetched;
    try {
      fetched = await _profileSource(pairing.origin).fetch(pairing.keys);
    } on Exception {
      return;
    }
    _profiles = {
      for (final key in pairing.keys) key: ?(fetched[key] ?? _profiles[key]),
    };
    await _store.saveProfiles(_profiles);
    notifyListeners();
  }
}
