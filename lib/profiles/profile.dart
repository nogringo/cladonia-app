import 'dart:convert';

import 'package:dostr_nip19/dostr_nip19.dart';

/// The name and picture of a key's kind 0, as the website reads them.
class Profile {
  const Profile({this.name, this.picture});

  /// `display_name` first (NIP-24), then `name`. Null when [content] is not a
  /// kind 0's JSON.
  static Profile? parse(String content) {
    final Object? json;
    try {
      json = jsonDecode(content);
    } on FormatException {
      return null;
    }
    if (json is! Map<String, Object?>) return null;
    return Profile(
      name: _text(json['display_name']) ?? _text(json['name']),
      picture: _https(json['picture']),
    );
  }

  factory Profile.fromJson(Map<String, Object?> json) => Profile(
    name: json['name'] as String?,
    picture: json['picture'] as String?,
  );

  final String? name;

  /// An https URL.
  final String? picture;

  Map<String, Object?> toJson() => {'name': name, 'picture': picture};
}

String? _text(Object? value) {
  if (value is! String) return null;
  final flat = value.replaceAll(RegExp(r'\s+'), ' ').trim();
  return flat.isEmpty ? null : flat;
}

String? _https(Object? value) {
  if (value is! String) return null;
  final url = Uri.tryParse(value.trim());
  return url != null && url.scheme == 'https' && url.host.isNotEmpty
      ? url.toString()
      : null;
}

String npubOf(String pubkey) => Npub(pubkey).encode();

/// `npub1kg4sdvz...quw5te`: enough to tell keys apart in a list.
String shortNpub(String pubkey) {
  final npub = npubOf(pubkey);
  return '${npub.substring(0, 12)}...${npub.substring(npub.length - 6)}';
}
