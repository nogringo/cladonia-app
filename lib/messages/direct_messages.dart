import 'dart:async';
import 'dart:convert';

import 'package:dostr_bip340/dostr_bip340.dart';
import 'package:dostr_nip01/dostr_nip01.dart';
import 'package:dostr_signer/dostr_signer.dart';

import '../device/device_service.dart';
import '../login/key_login.dart';
import '../profiles/profile.dart';
import '../profiles/profile_source.dart';
import '../protocol/api.dart';
import '../protocol/payload.dart';
import 'mail_preview.dart';
import 'sender_filters.dart';

abstract interface class MessageOpener {
  /// [payload] with the sender and the text of its direct message, or that
  /// same [payload] when this device cannot decrypt it. Null when it must not
  /// show: the device's own copy, an old message written again, a wrap that
  /// decrypts to no message at all, or a sender the key's filter leaves out.
  /// Without [event], the event is read from the service.
  Future<Payload?> open(Payload payload, {Map<String, Object?>? event});
}

/// Decrypts direct messages with the logins this device holds. The service
/// never decrypts anything (docs/protocol.md, section 5).
class DirectMessages implements MessageOpener {
  DirectMessages({
    required this._device,
    required this._signerOf,
    required this._profiles,
    this._verifier = const Bip340EventVerifier(),
    this._timeout = const Duration(seconds: 5),
  }) : _filters = SenderFilters(_device);

  final DeviceService _device;
  final SenderFilters _filters;
  final NostrSigner Function(KeyLogin login) _signerOf;
  final ProfileSource Function(Uri origin) _profiles;
  final EventVerifier _verifier;

  /// For each decryption, which a remote signer or a signer app may never
  /// answer.
  final Duration _timeout;

  static const _giftWrap = 1059;
  static const _seal = 13;
  static const _legacy = 4;

  static const _file = 15;
  static const _mail = 1301;
  static const _reaction = 7;

  /// NIP-17 chat and file messages and reactions, NIP-04 messages and Nostr
  /// Mail emails.
  static const _shown = {14, _file, _legacy, _mail, _reaction};

  /// The server's own limit for other events (docs/protocol.md, section 1).
  static const maxAge = Duration(hours: 1);
  static const _lookupWait = Duration(seconds: 3);
  static const _maxContent = 1000;

  @override
  Future<Payload?> open(Payload payload, {Map<String, Object?>? event}) async {
    final id = payload.id;
    if (payload.type != PayloadType.dm || id == null) return payload;
    try {
      return await _read(payload, id, event);
    } on Exception {
      return payload;
    }
  }

  Future<Payload?> _read(
    Payload payload,
    String id,
    Map<String, Object?>? given,
  ) async {
    final pairing = await _device.pairing();
    final logins = await _device.logins();
    final login = [for (final key in payload.keys) ?logins[key]?.login]
        .firstOrNull;
    if (pairing == null || login == null) return payload;
    final api = _device.api(pairing);
    final signer = _signerOf(login);
    final _Message? message;
    final bool wrapped;
    try {
      final event = Nip01Event.fromJson(given ?? await api.message(id));
      if (event.id != id || !event.hasValidId) return payload;
      wrapped = event.kind == _giftWrap;
      message = switch (event.kind) {
        _giftWrap => await _unwrap(event, signer),
        _legacy => await _nip04(event, signer),
        _ => throw const FormatException('not a direct message'),
      };
    } finally {
      unawaited(signer.dispose());
    }
    if (message == null ||
        message.sender == login.pubkey ||
        !_shown.contains(message.kind) ||
        message.createdAt.isBefore(payload.at.subtract(maxAge)) ||
        !await _lets(api, login.pubkey, message)) {
      return null;
    }
    if (message.kind == _mail) {
      return _email(payload, message, pairing.origin, wrapped: wrapped);
    }
    if (message.kind == _reaction && !await _reactionsOn(api, login.pubkey)) {
      return null;
    }
    final profile = payload.author == null
        ? await _profileOf(pairing.origin, message.sender)
        : null;
    final content = message.kind == _file ? null : _cut(message.content);
    return payload.copyWith(
      type: message.kind == _reaction ? PayloadType.dmReaction : null,
      author: message.sender,
      name: profile?.name,
      picture: profile?.picture,
      content: content,
      emojis: message.emojisNamedIn(content),
      participants: message.participants,
      wrapped: wrapped,
      legacy: !wrapped,
    );
  }

  /// The server lets every gift wrap through, since it cannot see who wrote
  /// it (docs/protocol.md, section 4). Email from strangers is the rule, so
  /// only mutes apply to it.
  Future<bool> _lets(CladoniaApi api, String pubkey, _Message message) async {
    final filter = await _filters.of(api, pubkey);
    return filter == null ||
        filter.lets(message.sender, bySenders: message.kind != _mail);
  }

  /// The server cannot tell a reaction from a message inside a gift wrap, so
  /// the key's Reactions setting is read here. Off when it cannot be read, as
  /// by default.
  Future<bool> _reactionsOn(CladoniaApi api, String pubkey) async {
    try {
      return (await api.settings(pubkey).timeout(_lookupWait)).reactions;
    } on Exception {
      return false;
    }
  }

  /// Mail from outside Nostr is signed by a bridge, which names the sender in
  /// `mail-from` (Nostr Mail core).
  Future<Payload> _email(
    Payload payload,
    _Message message,
    Uri origin, {
    required bool wrapped,
  }) async {
    final preview = MailPreview.parse(message.content);
    final mailFrom = message.tag('mail-from');
    final profile = mailFrom == null
        ? await _profileOf(origin, message.sender)
        : null;
    final address = mailFrom == null ? null : preview.address ?? mailFrom;
    final text = preview.text;
    return payload.copyWith(
      type: PayloadType.mail,
      author: message.sender,
      name: mailFrom == null ? profile?.name : preview.name ?? address,
      picture: profile?.picture,
      subject: preview.subject,
      content: text == null ? null : _cut(text),
      address: address,
      participants: message.participants,
      wrapped: wrapped,
    );
  }

  /// Null for a wrap that holds no message, such as a mail client's label,
  /// wrapped without a seal.
  Future<_Message?> _unwrap(Nip01Event wrap, NostrSigner signer) async {
    final seal = _eventIn(await _decrypt(signer, wrap.content, wrap.pubkey));
    if (seal == null || seal.kind != _seal || !await _verifier.verify(seal)) {
      return null;
    }
    final rumor = _eventIn(await _decrypt(signer, seal.content, seal.pubkey));
    // A rumor is signed by no one: only the seal tells who wrote it (NIP-17).
    if (rumor == null || rumor.pubkey != seal.pubkey) return null;
    return _Message.of(rumor, rumor.content);
  }

  static Nip01Event? _eventIn(String plaintext) {
    try {
      return Nip01Event.tryFromJson(jsonDecode(plaintext));
    } on FormatException {
      return null;
    }
  }

  Future<_Message> _nip04(Nip01Event event, NostrSigner signer) async {
    final content = await signer
        // ignore: deprecated_member_use
        .decryptNip04(ciphertext: event.content, senderPubkey: event.pubkey)
        .timeout(_timeout);
    return _Message.of(event, content);
  }

  Future<String> _decrypt(NostrSigner signer, String content, String from) =>
      signer
          .decryptNip44(ciphertext: content, senderPubkey: from)
          .timeout(_timeout);

  Future<Profile?> _profileOf(Uri origin, String pubkey) async {
    try {
      final profiles = await _profiles(origin)
          .fetch([pubkey])
          .timeout(_lookupWait);
      return profiles[pubkey];
    } on Exception {
      return null;
    }
  }

  static String _cut(String content) {
    final runes = content.trim().runes;
    return runes.length <= _maxContent
        ? String.fromCharCodes(runes)
        : '${String.fromCharCodes(runes.take(_maxContent))}...';
  }
}

class _Message {
  _Message.of(Nip01Event event, this.content)
    : sender = event.pubkey,
      kind = event.kind,
      createdAt = DateTime.fromMillisecondsSinceEpoch(
        event.createdAt * 1000,
        isUtc: true,
      ),
      tags = event.tags,
      participants = List.unmodifiable(
        {
          event.pubkey,
          for (final tag in event.tags)
            if (tag case ['p', final key, ...]) key,
        }.toList()..sort(),
      );

  final String sender;
  final int kind;
  final DateTime createdAt;
  final String content;
  final List<List<String>> tags;
  final List<String> participants;

  /// The custom emojis (NIP-30) that [text] names, by shortcode, as the
  /// server gives them for public events.
  Map<String, String>? emojisNamedIn(String? text) {
    if (text == null) return null;
    final emojis = {
      for (final tag in tags)
        if (tag case ['emoji', final code, final url, ...]
            when _shortcode.hasMatch(code) &&
                text.contains(':$code:') &&
                _isHttps(url))
          code: url,
    };
    return emojis.isEmpty ? null : emojis;
  }

  static final _shortcode = RegExp(r'^[A-Za-z0-9_-]+$');

  static bool _isHttps(String url) => switch (Uri.tryParse(url)) {
    Uri(scheme: 'https', :final host) => host.isNotEmpty,
    _ => false,
  };

  String? tag(String name) => [
    for (final tag in tags)
      if (tag case [final key, final value, ...] when key == name) value,
  ].firstOrNull;
}
