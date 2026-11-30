import 'dart:convert';

import 'package:dostr_nip01/dostr_nip01.dart';
import 'package:dostr_signer/dostr_signer.dart';

/// The kind of a NIP-98 HTTP authorization.
const httpAuthKind = 27235;

/// The `Authorization` header that proves [signer]'s key to the server for
/// one [method] on [url] (NIP-98).
Future<String> nip98Authorization(
  NostrSigner signer,
  Uri url,
  String method, {
  DateTime? now,
}) async {
  final event = await signer.sign(
    Nip01Event(
      pubkey: signer.publicKey,
      kind: httpAuthKind,
      tags: [
        ['u', url.toString()],
        ['method', method],
      ],
      content: '',
      createdAt: now == null ? null : now.millisecondsSinceEpoch ~/ 1000,
    ),
  );
  return 'Nostr ${base64.encode(utf8.encode(jsonEncode(event)))}';
}
