import 'dart:convert';
import 'dart:typed_data';

/// Unpadded base64url, as the server writes keys, secrets and credentials.
String encodeBase64Url(List<int> bytes) =>
    base64Url.encode(bytes).replaceAll('=', '');

Uint8List decodeBase64Url(String value) =>
    base64Url.decode(base64Url.normalize(value.trim()));
