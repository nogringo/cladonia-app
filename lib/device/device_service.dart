import 'dart:async';
import 'dart:typed_data';

import 'package:dostr_signer/dostr_signer.dart';
import 'package:http/http.dart' as http;

import '../login/key_login.dart';

import '../protocol/api.dart';
import '../protocol/models.dart';
import '../protocol/nip98.dart';
import '../protocol/pairing_link.dart';
import '../protocol/payload.dart';
import '../protocol/web_push.dart';
import 'device_store.dart';
import 'this_device.dart';

/// A pairing link from another server than the one this device is registered
/// with. The device keeps one server: its keys must go first.
class OtherServerException implements Exception {
  const OtherServerException(this.current);

  final Uri current;

  @override
  String toString() => 'OtherServerException: paired with $current';
}

/// A key's session is missing or over, and opening one would ask its signer.
class SessionNeeded implements Exception {
  const SessionNeeded();
}

/// Keeps this device's registration with Cladonia: pairing keys, following
/// what the server says, and opening the payloads it sends.
class DeviceService {
  DeviceService(this._store, {required this._client, required this._device});

  final DeviceStore _store;
  final http.Client _client;
  final ThisDevice _device;

  Future<Pairing?> pairing() => _store.pairing();

  CladoniaApi api(Pairing pairing) => CladoniaApi(
    pairing.origin,
    client: _client,
    credential: pairing.credential,
  );

  /// Pairs the key of [link] with this device and returns it, in hex.
  Future<String> pair(PairingLink link) async {
    final registration = await _registration(await _store.reception());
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
    // What reached the new key before it was paired was never missed here.
    await advanceHistoryUpTo(DateTime.now());
    return paired.pubkey;
  }

  /// Opens a session for [login]'s key on [origin] with [signer], pairs the
  /// key with this device, and keeps [login] with its session.
  Future<void> logIn(Uri origin, KeyLogin login, NostrSigner signer) async {
    final current = await _store.pairing();
    if (current != null && current.origin != origin) {
      throw OtherServerException(current.origin);
    }
    final anonymous = _api(origin, null);
    final session = await anonymous.openSession(
      await nip98Authorization(signer, anonymous.sessionUrl, 'POST'),
    );
    final api = CladoniaApi(origin, client: _client, session: session);
    try {
      await pair(PairingLink(code: await api.pairingCode(), origin: origin));
    } on Exception {
      await _close(api);
      rethrow;
    }
    await _store.saveLogins({
      ...await _store.logins(),
      login.pubkey: StoredLogin(login, session: session),
    });
  }

  Future<Map<String, StoredLogin>> logins() => _store.logins();

  /// Runs [action] in the session of [pubkey]'s login. A session that is
  /// missing or over is opened again with the signer [signerOf] gives, or,
  /// without [signerOf], throws [SessionNeeded], so that nothing asks the
  /// user.
  Future<T> withSession<T>(
    String pubkey,
    Future<T> Function(CladoniaApi api) action, {
    NostrSigner Function(KeyLogin login)? signerOf,
  }) async {
    final pairing = await _store.pairing();
    final stored = (await _store.logins())[pubkey];
    if (pairing == null || stored == null) throw const SessionNeeded();
    if (stored.session case final session?) {
      try {
        return await action(
          CladoniaApi(pairing.origin, client: _client, session: session),
        );
      } on ApiException catch (error) {
        if (error.statusCode != 401) rethrow;
      }
    }
    if (signerOf == null) throw const SessionNeeded();
    final signer = signerOf(stored.login);
    final anonymous = _api(pairing.origin, null);
    final String session;
    try {
      session = await anonymous.openSession(
        await nip98Authorization(signer, anonymous.sessionUrl, 'POST'),
      );
    } finally {
      unawaited(signer.dispose());
    }
    await _store.saveLogins({
      ...await _store.logins(),
      pubkey: StoredLogin(stored.login, session: session),
    });
    return action(
      CladoniaApi(pairing.origin, client: _client, session: session),
    );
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
    final logins = await _store.logins();
    if (logins.keys.any((key) => !keys.contains(key))) {
      await _store.saveLogins({
        for (final MapEntry(:key, :value) in logins.entries)
          if (keys.contains(key)) key: value,
      });
    }
    final wanted = await _store.reception();
    final olderApp =
        info.payloadVersion != null && info.payloadVersion != payloadVersion;
    if (Reception(info.channel, info.endpoint) != wanted || olderApp) {
      // A 404 or 410 from the endpoint made the server drop it, the last
      // change of channel did not reach it, or another version of the app
      // registered this device.
      try {
        await api(updated).register(await _registration(wanted));
      } on Exception {
        // Tried again at the next refresh.
      }
    }
    return updated;
  }

  Future<Reception> reception() => _store.reception();

  Future<DateTime?> lastArrival() => _store.lastArrival();

  Future<void> saveLastArrival(DateTime at) => _store.saveLastArrival(at);

  Future<DateTime?> seenUpTo() => _store.seenUpTo();

  Future<void> saveSeenUpTo(DateTime at) => _store.saveSeenUpTo(at);

  Future<DateTime?> historyUpTo() => _store.historyUpTo();

  Future<Map<String, Object?>> conversations() => _store.conversations();

  Future<void> saveConversations(Map<String, Object?> conversations) =>
      _store.saveConversations(conversations);

  Future<Map<String, SenderFilter>> senderFilters() => _store.senderFilters();

  Future<void> saveSenderFilter(String pubkey, SenderFilter filter) async =>
      _store.saveSenderFilters({
        ...await _store.senderFilters(),
        pubkey: filter,
      });

  Future<Set<String>> deletedMessages() async =>
      (await _store.deletedMessages()).toSet();

  /// The list keeps out what was deleted, by any engine, until the server's
  /// history no longer names it.
  Future<void> markDeleted(String id) async {
    final ids = [...await _otherDeletions(id), id];
    await _store.saveDeletedMessages(
      ids.length > _keptDeletions
          ? ids.sublist(ids.length - _keptDeletions)
          : ids,
    );
  }

  Future<void> unmarkDeleted(String id) async =>
      _store.saveDeletedMessages(await _otherDeletions(id));

  Future<List<String>> _otherDeletions(String id) async => [
    for (final other in await _store.deletedMessages())
      if (other != id) other,
  ];

  static const _keptDeletions = 500;

  Future<bool> showPictures() => _store.showPictures();

  Future<void> saveShowPictures(bool show) => _store.saveShowPictures(show);

  Future<String?> language() => _store.language();

  Future<void> saveLanguage(String? language) => _store.saveLanguage(language);

  Future<void> advanceHistoryUpTo(DateTime at) async {
    final current = await _store.historyUpTo();
    if (current == null || at.isAfter(current)) {
      await _store.saveHistoryUpTo(at);
    }
  }

  /// Keeps how this device receives its notifications, and tells the server.
  /// A [Reception] the server refuses is not kept: an [ApiException] 400
  /// means a UnifiedPush endpoint that is not a public HTTPS URL. When the
  /// server cannot be reached, it learns it at the next [refresh].
  Future<void> useReception(Reception reception) async {
    final previous = await _store.reception();
    if (reception == previous) return;
    await _store.saveReception(reception);
    final pairing = await _store.pairing();
    if (pairing == null) return;
    try {
      await api(pairing).register(await _registration(reception));
    } on ApiException catch (error) {
      if (error.statusCode == 400) await _store.saveReception(previous);
      rethrow;
    }
  }

  /// Removes [pubkey] from this device. The server removes a device with no
  /// key left, so the pairing goes with the last one.
  Future<Pairing?> removeKey(String pubkey) async {
    final current = await _store.pairing();
    if (current == null) return null;
    try {
      await api(current).removeKey(pubkey);
    } on ApiException catch (error) {
      switch (error.statusCode) {
        // Already removed, from the website or from another device.
        case 404:
          break;
        // The server forgot this device, and every key with it.
        case 401:
          await _store.clearPairing();
          return null;
        default:
          rethrow;
      }
    }
    final logins = await _store.logins();
    if (logins.remove(pubkey)?.session case final session?) {
      await _close(
        CladoniaApi(current.origin, client: _client, session: session),
      );
    }
    await _store.saveLogins(logins);
    final keys = current.keys.where((key) => key != pubkey).toList();
    if (keys.isEmpty) {
      await _store.clearPairing();
      return null;
    }
    final updated = current.withKeys(keys);
    await _store.savePairing(updated);
    return updated;
  }

  /// Leaves a server that cannot be reached, without telling it. It removes
  /// a device it has not heard from for 30 days.
  Future<void> forgetPairing() => _store.clearPairing();

  /// Tells the server what the user saw here, for the keys' other devices:
  /// the events of [ids], and everything that arrived up to [upTo].
  Future<void> reportSeen({List<String> ids = const [], DateTime? upTo}) async {
    final pairing = await _store.pairing();
    if (pairing == null) return;
    await api(pairing).seen(ids: ids, upTo: upTo);
  }

  /// Mutes [target] for each of [keys] this device still holds.
  Future<void> mute(Iterable<String> keys, MuteKind kind, String target) =>
      _forEachKey(keys, (api, key) => api.mute(key, kind, target));

  Future<void> unmute(Iterable<String> keys, MuteKind kind, String target) =>
      _forEachKey(keys, (api, key) => api.unmute(key, kind, target));

  /// Moves [id] out of the inbox of each of [keys] this device still holds,
  /// into its trash.
  Future<void> trash(Iterable<String> keys, String id) =>
      _forEachKey(keys, (api, key) => api.trash(key, [id]));

  Future<void> restore(Iterable<String> keys, String id) =>
      _forEachKey(keys, (api, key) => api.restore(key, [id]));

  Future<void> _forEachKey(
    Iterable<String> keys,
    Future<void> Function(CladoniaApi api, String key) action,
  ) async {
    final pairing = await _store.pairing();
    if (pairing == null) return;
    final api = this.api(pairing);
    for (final key in keys.where(pairing.keys.contains)) {
      try {
        await action(api, key);
      } on ApiException catch (error) {
        // Removed from the website, and not yet from this device.
        if (error.statusCode != 404) rethrow;
      }
    }
  }

  /// Decrypts a message from UnifiedPush or the connection.
  Future<Payload> open(Uint8List message) async =>
      Payload.decode(decryptPayload(message, await _store.keys()));

  /// A session left behind expires within 30 days anyway.
  Future<void> _close(CladoniaApi api) async {
    try {
      await api.closeSession();
    } on Exception {
      return;
    }
  }

  CladoniaApi _api(Uri origin, String? credential) =>
      CladoniaApi(origin, client: _client, credential: credential);

  Future<Registration> _registration(Reception reception) async => Registration(
    platform: _device.platform,
    name: _device.name,
    channel: reception.channel,
    endpoint: reception.endpoint,
    keys: await _store.keys(),
  );
}
