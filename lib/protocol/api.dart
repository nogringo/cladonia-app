import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'models.dart';

class ApiException implements Exception {
  const ApiException(this.statusCode, this.message);

  final int statusCode;

  /// The server's reason, in English.
  final String message;

  @override
  String toString() => 'ApiException($statusCode): $message';
}

/// Whether [error] means the server could not be reached, rather than that
/// it refused the request.
bool isUnreachable(Exception error) => switch (error) {
  ApiException(statusCode: 502 || 503 || 504) => true,
  SocketException() || http.ClientException() || TimeoutException() => true,
  _ => false,
};

/// The routes of a device (docs/protocol.md, sections 2 to 4 and 7), which
/// need the device credential but pairing, and those of a key's session
/// (section 9), which need its [session].
class CladoniaApi {
  CladoniaApi(
    this.origin, {
    required this._client,
    this.credential,
    this.session,
  });

  final Uri origin;
  final String? credential;

  /// The token of a session cookie.
  final String? session;
  final http.Client _client;

  static const sessionCookie = 'cladonia_session';

  static const timeout = Duration(seconds: 15);

  /// Pairs the key of [code] with this device: a new one without a
  /// credential, the registered one with it.
  Future<Paired> pair(String code, Registration registration) async =>
      Paired.fromJson(
        _object(
          await _send(
            'POST',
            '/device/pair',
            body: {'code': code, ...registration.toJson()},
          ),
        ),
      );

  /// Where [openSession]'s authorization must point.
  Uri get sessionUrl => origin.replace(path: '/api/session');

  /// Opens a session for the key that signed [authorization], a NIP-98
  /// header for `POST` on [sessionUrl], and returns its token.
  Future<String> openSession(String authorization) async {
    final response = await _request(
      'POST',
      '/session',
      headers: {'authorization': authorization},
    );
    final token = _cookie.firstMatch(response.headers['set-cookie'] ?? '');
    if (token == null) {
      throw const FormatException('the server opened no session');
    }
    return token.group(1)!;
  }

  Future<void> closeSession() => _send('DELETE', '/session');

  /// A pairing code for the session's key, to use at once with [pair].
  Future<String> pairingCode() async =>
      switch (_object(await _send('POST', '/devices/pairing'))) {
        {'code': String code} => code,
        _ => throw const FormatException('the server gave no pairing code'),
      };

  /// Whether the session's key has an account, and its ways into one.
  Future<Membership> membership() async =>
      Membership.fromJson(_object(await _send('GET', '/account')));

  /// Opens the key's account, sponsored by [account].
  Future<void> acceptInvitation(int account) =>
      _send('POST', '/invitations/$account/accept');

  Future<void> declineInvitation(int account) =>
      _send('DELETE', '/invitations/$account');

  Future<void> sendRequest(String message) =>
      _send('POST', '/request', body: {'message': message});

  Future<void> withdrawRequest() => _send('DELETE', '/request');

  /// How many days a refused key waits before it can ask again.
  Future<int> requestAgainAfterDays() async =>
      switch (_object(await _send('GET', '/plan'))) {
        {'request_again_after_days': int days} => days,
        _ => throw const FormatException('the server gave no plan'),
      };

  /// For an operator's session: the access requests to answer, and the last
  /// ones answered.
  Future<OperatorRequests> operatorRequests() async =>
      OperatorRequests.fromJson(_object(await _send('GET', '/admin/requests')));

  /// Opens an account for the request's key. Throws [ApiException] 404 when
  /// the request no longer waits.
  Future<void> acceptRequest(int id) =>
      _send('POST', '/admin/requests/$id/accept');

  Future<void> refuseRequest(int id) =>
      _send('POST', '/admin/requests/$id/refuse');

  Future<DeviceInfo> device() async =>
      DeviceInfo.fromJson(_object(await _send('GET', '/device')));

  /// Replaces the registration, such as after the distributor gave a new
  /// endpoint.
  Future<void> register(Registration registration) =>
      _send('PUT', '/device', body: registration.toJson());

  /// Removes this device and all its pairings.
  Future<void> deleteDevice() => _send('DELETE', '/device');

  /// Throws [ApiException] 429 within a minute of the last test.
  Future<void> requestTest() => _send('POST', '/device/test');

  /// The user saw the events of [ids], and everything that arrived up to
  /// [upTo], on this device: the keys' other devices take them off their
  /// screen (docs/protocol.md, section 12).
  Future<void> seen({List<String> ids = const [], DateTime? upTo}) => _send(
    'POST',
    '/device/seen',
    body: {
      if (ids.isNotEmpty) 'ids': ids,
      if (upTo != null) 'up_to': upTo.millisecondsSinceEpoch ~/ 1000,
    },
  );

  /// Newest first; [before] is the smallest id of the previous page.
  Future<List<HistoryEntry>> history({int? before, int? limit}) async {
    final json = _object(
      await _send(
        'GET',
        '/device/notifications',
        query: {'before': ?before?.toString(), 'limit': ?limit?.toString()},
      ),
    );
    return [
      for (final entry in _list(json, 'notifications'))
        ?_tryParse(() => HistoryEntry.fromJson(_object(entry))),
    ];
  }

  /// A direct message of the history, still encrypted, as NIP-01 JSON.
  Future<Map<String, Object?>> message(String id) async =>
      _object(_object(await _send('GET', '/device/messages/$id'))['event']);

  /// Removes [pubkey] from this device.
  Future<void> removeKey(String pubkey) =>
      _send('DELETE', '/device/keys/$pubkey');

  Future<KeySettings> settings(String pubkey) async => KeySettings.fromJson(
    _object(await _send('GET', '/device/keys/$pubkey/settings')),
  );

  Future<KeySettings> saveSettings(String pubkey, KeySettings settings) async =>
      KeySettings.fromJson(
        _object(
          await _send(
            'PUT',
            '/device/keys/$pubkey/settings',
            body: settings.toJson(),
          ),
        ),
      );

  /// The sender filter of [pubkey], or null when it is still the one
  /// [etag] names.
  Future<SenderFilter?> senderFilter(String pubkey, {String? etag}) async {
    final response = await _request(
      'GET',
      '/device/keys/$pubkey/senders',
      headers: {'if-none-match': ?etag},
    );
    if (response.statusCode == 304) return null;
    return SenderFilter.fromJson(
      _object(jsonDecode(utf8.decode(response.bodyBytes))),
      etag: response.headers['etag'],
    );
  }

  Future<List<Mute>> mutes(String pubkey) async {
    final json = _object(await _send('GET', '/device/keys/$pubkey/mutes'));
    return [
      for (final mute in _list(json, 'mutes')) Mute.fromJson(_object(mute)),
    ];
  }

  Future<void> mute(String pubkey, MuteKind kind, String target) => _send(
    'POST',
    '/device/keys/$pubkey/mutes',
    body: {'kind': kind.name, 'target': target},
  );

  Future<void> unmute(String pubkey, MuteKind kind, String target) =>
      _send('DELETE', '/device/keys/$pubkey/mutes/${kind.name}/$target');

  /// Moves events out of the inbox of [pubkey] into its trash, where they
  /// wait before they go for good (protocol.md, section 10).
  Future<void> trash(String pubkey, List<String> ids) =>
      _send('POST', '/device/keys/$pubkey/inbox/remove', body: {'ids': ids});

  /// Takes events back out of the trash of [pubkey], all of them or none:
  /// 409 when its inbox has no room for them.
  Future<void> restore(String pubkey, List<String> ids) =>
      _send('POST', '/device/keys/$pubkey/inbox/restore', body: {'ids': ids});

  /// The devices of one of this device's keys.
  Future<List<DeviceSummary>> devices(String pubkey) async {
    final json = _object(await _send('GET', '/device/keys/$pubkey/devices'));
    return [
      for (final device in _list(json, 'devices'))
        DeviceSummary.fromJson(_object(device)),
    ];
  }

  Future<void> removeDevice(String pubkey, int id) =>
      _send('DELETE', '/device/keys/$pubkey/devices/$id');

  Future<Object?> _send(
    String method,
    String path, {
    Object? body,
    Map<String, String>? query,
  }) async {
    final response = await _request(method, path, body: body, query: query);
    final text = utf8.decode(response.bodyBytes, allowMalformed: true);
    return text.isEmpty ? null : jsonDecode(text);
  }

  Future<http.Response> _request(
    String method,
    String path, {
    Object? body,
    Map<String, String>? query,
    Map<String, String>? headers,
  }) async {
    final uri = origin.replace(
      path: '/api$path',
      queryParameters: query == null || query.isEmpty ? null : query,
    );
    final request = http.Request(method, uri)
      ..headers['accept'] = 'application/json';
    if (credential case final credential?) {
      request.headers['authorization'] = 'Bearer $credential';
    }
    if (session case final session?) {
      request.headers['cookie'] = '$sessionCookie=$session';
    }
    if (headers != null) request.headers.addAll(headers);
    if (body != null) {
      request.headers['content-type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    final response = await http.Response.fromStream(
      await _client.send(request).timeout(timeout),
    ).timeout(timeout);
    if (response.statusCode >= 400) {
      final text = utf8.decode(response.bodyBytes, allowMalformed: true);
      throw ApiException(response.statusCode, _reason(text, response));
    }
    return response;
  }
}

final _cookie = RegExp(
  '(?:^|[,;\\s])${CladoniaApi.sessionCookie}=([A-Za-z0-9_-]+)',
);

String _reason(String text, http.Response response) {
  try {
    if (jsonDecode(text) case {'error': String error}) return error;
  } on FormatException {
    // Not JSON, such as a proxy's error page.
  }
  return response.reasonPhrase ?? 'HTTP ${response.statusCode}';
}

Map<String, Object?> _object(Object? json) => switch (json) {
  Map<String, Object?> object => object,
  _ => throw const FormatException('expected a JSON object'),
};

List<Object?> _list(Map<String, Object?> json, String key) =>
    switch (json[key]) {
      List<Object?> list => list,
      _ => throw FormatException('expected a list in $key'),
    };

/// An entry from a later server version is skipped rather than failing the
/// whole page.
T? _tryParse<T>(T Function() parse) {
  try {
    return parse();
  } on FormatException {
    return null;
  }
}
