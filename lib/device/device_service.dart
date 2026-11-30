import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../protocol/api.dart';
import '../protocol/models.dart';
import '../protocol/pairing_link.dart';
import '../protocol/payload.dart';
import '../protocol/web_push.dart';
import 'device_store.dart';

/// A pairing link from another server than the one this device is registered
/// with. The device keeps one server: its keys must go first.
class OtherServerException implements Exception {
  const OtherServerException(this.current);

  final Uri current;

  @override
  String toString() => 'OtherServerException: paired with $current';
}

/// Keeps this device's registration with Cladonia: pairing keys, following
/// what the server says, and opening the payloads it sends.
class DeviceService {
  DeviceService(this._store, {required this._client});

  final DeviceStore _store;
  final http.Client _client;

  Future<Pairing?> pairing() => _store.pairing();

  CladoniaApi api(Pairing pairing) => CladoniaApi(
    pairing.origin,
    client: _client,
    credential: pairing.credential,
  );

  /// Pairs the key of [link] with this device and returns it, in hex.
  Future<String> pair(
    PairingLink link, {
    required DevicePlatform platform,
    required String name,
    required Channel channel,
    String? endpoint,
  }) async {
    final registration = Registration(
      platform: platform,
      name: name,
      channel: channel,
      endpoint: endpoint,
      keys: await _store.keys(),
    );
    var current = await _store.pairing();
    if (current != null && current.origin != link.origin) {
      throw OtherServerException(current.origin);
    }
    Paired paired;
    try {
      paired = await _api(
        link.origin,
        current?.credential,
      ).pair(link.code, registration);
    } on ApiException catch (error) {
      // The server forgot this device (unseen for 30 days, or removed), and
      // refused the credential before using the code.
      if (error.statusCode != 401 || current == null) rethrow;
      await _store.clearPairing();
      current = null;
      paired = await _api(link.origin, null).pair(link.code, registration);
    }
    final credential = paired.credential ?? current?.credential;
    if (credential == null) {
      throw const FormatException('the server gave no credential');
    }
    await _store.savePairing(
      Pairing(
        origin: link.origin,
        deviceId: paired.deviceId,
        credential: credential,
        keys: List.unmodifiable({...?current?.keys, paired.pubkey}),
      ),
    );
    return paired.pubkey;
  }

  /// Follows the server: keys removed from the website go, and a device the
  /// server forgot is no longer paired.
  Future<Pairing?> refresh() async {
    final current = await _store.pairing();
    if (current == null) return null;
    final DeviceInfo info;
    try {
      info = await api(current).device();
    } on ApiException catch (error) {
      if (error.statusCode != 401) rethrow;
      await _store.clearPairing();
      return null;
    }
    final keys = [
      ...current.keys.where(info.keys.contains),
      ...info.keys.where((key) => !current.keys.contains(key)),
    ];
    final updated = current.withKeys(keys);
    await _store.savePairing(updated);
    return updated;
  }

  /// Removes [pubkey] from this device. The server removes a device with no
  /// key left, so the pairing goes with the last one.
  Future<Pairing?> removeKey(String pubkey) async {
    final current = await _store.pairing();
    if (current == null) return null;
    try {
      await api(current).removeKey(pubkey);
    } on ApiException catch (error) {
      // 404: already removed, from the website or from another device.
      if (error.statusCode != 404) rethrow;
    }
    final keys = current.keys.where((key) => key != pubkey).toList();
    if (keys.isEmpty) {
      await _store.clearPairing();
      return null;
    }
    final updated = current.withKeys(keys);
    await _store.savePairing(updated);
    return updated;
  }

  /// Decrypts a message from UnifiedPush or the connection.
  Future<Payload> open(Uint8List message) async =>
      Payload.decode(decryptPayload(message, await _store.keys()));

  CladoniaApi _api(Uri origin, String? credential) =>
      CladoniaApi(origin, client: _client, credential: credential);
}
