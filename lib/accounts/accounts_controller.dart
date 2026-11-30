import 'dart:async';

import 'package:flutter/foundation.dart';

import '../device/device_service.dart';
import '../device/device_store.dart';
import '../device/this_device.dart';
import '../profiles/profile.dart';
import '../profiles/profile_source.dart';
import '../protocol/pairing_link.dart';

/// The keys paired with this device, and their profiles.
class AccountsController extends ChangeNotifier {
  AccountsController({
    required this._device,
    required this._store,
    required this._profileSource,
    required this._thisDevice,
  });

  final DeviceService _device;
  final DeviceStore _store;
  final ProfileSource Function(Uri origin) _profileSource;
  final ThisDevice _thisDevice;

  Pairing? _pairing;
  Map<String, Profile> _profiles = {};
  bool _loaded = false;

  bool get loaded => _loaded;

  Pairing? get pairing => _pairing;

  /// The server this device is registered with.
  Uri? get origin => _pairing?.origin;

  /// In hex, in the order they were paired.
  List<String> get keys => _pairing?.keys ?? const [];

  Profile? profileOf(String pubkey) => _profiles[pubkey];

  /// The profile's name, or the short npub without one.
  String label(String pubkey) => _profiles[pubkey]?.name ?? shortNpub(pubkey);

  /// Shows what this device kept, then catches up with the server.
  Future<void> load() async {
    _pairing = await _store.pairing();
    _profiles = await _store.profiles();
    _loaded = true;
    notifyListeners();
    unawaited(refresh());
  }

  Future<void> pair(PairingLink link) async {
    await _device.pair(
      link,
      platform: _thisDevice.platform,
      name: _thisDevice.name,
      channel: _thisDevice.channel,
    );
    _pairing = await _device.pairing();
    notifyListeners();
    unawaited(_refreshProfiles());
  }

  Future<void> remove(String pubkey) async {
    _pairing = await _device.removeKey(pubkey);
    _profiles = {..._profiles}..remove(pubkey);
    await _store.saveProfiles(_profiles);
    notifyListeners();
  }

  /// Follows the server: keys removed elsewhere go, and so does a device the
  /// server forgot.
  Future<void> refresh() async {
    try {
      _pairing = await _device.refresh();
      notifyListeners();
    } on Exception {
      // Offline or the server is down: what this device kept still shows.
    }
    await _refreshProfiles();
  }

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
