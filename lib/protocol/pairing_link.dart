/// What the website shows to pair a device: `cladonia://pair?code=...&api=...`.
class PairingLink {
  const PairingLink({required this.code, required this.origin});

  /// Returns null when [uri] is not a pairing link. The server must use HTTPS,
  /// unless [allowHttp] (for a local server in development).
  static PairingLink? parse(Uri uri, {bool allowHttp = false}) {
    if (uri.scheme != 'cladonia' || uri.host != 'pair') return null;
    final code = uri.queryParameters['code']?.trim();
    final api = Uri.tryParse(uri.queryParameters['api'] ?? '');
    if (code == null || !_code.hasMatch(code) || api == null) return null;
    final secure = api.scheme == 'https' || (allowHttp && api.scheme == 'http');
    if (!secure ||
        api.host.isEmpty ||
        api.userInfo.isNotEmpty ||
        api.hasQuery ||
        api.hasFragment ||
        !(api.path.isEmpty || api.path == '/')) {
      return null;
    }
    return PairingLink(
      code: code,
      origin: Uri(
        scheme: api.scheme,
        host: api.host,
        port: api.hasPort ? api.port : null,
      ),
    );
  }

  /// Single use, valid 10 minutes.
  final String code;

  /// The website, whose API lives under `/api`.
  final Uri origin;
}

final _code = RegExp(r'^[A-Za-z0-9_-]{16,128}$');
