import 'package:dostr_nip46/dostr_nip46.dart';

/// How this app signs for one of its keys, kept with its session in the
/// Keychain.
sealed class KeyLogin {
  const KeyLogin();

  factory KeyLogin.fromJson(Map<String, Object?> json) => switch (json) {
    {'method': 'key', 'pubkey': String pubkey, 'private_key': String key} =>
      PrivateKeyLogin(pubkey: pubkey, privateKey: key),
    {
      'method': 'remote',
      'pubkey': String pubkey,
      'connection': Map<String, Object?> connection,
    } =>
      RemoteSignerLogin(
        pubkey: pubkey,
        connection: BunkerConnection.fromJson(connection),
      ),
    {'method': 'app', 'pubkey': String pubkey} => SignerAppLogin(
      pubkey: pubkey,
      package: json['package'] as String?,
    ),
    _ => throw const FormatException('invalid login'),
  };

  /// In hex.
  String get pubkey;

  Map<String, Object?> toJson();
}

/// An nsec, or an ncryptsec decrypted once.
class PrivateKeyLogin extends KeyLogin {
  const PrivateKeyLogin({required this.pubkey, required this.privateKey});

  @override
  final String pubkey;
  final String privateKey;

  @override
  Map<String, Object?> toJson() => {
    'method': 'key',
    'pubkey': pubkey,
    'private_key': privateKey,
  };
}

/// A NIP-46 remote signer.
class RemoteSignerLogin extends KeyLogin {
  const RemoteSignerLogin({required this.pubkey, required this.connection});

  @override
  final String pubkey;
  final BunkerConnection connection;

  @override
  Map<String, Object?> toJson() => {
    'method': 'remote',
    'pubkey': pubkey,
    'connection': connection.toJson(),
  };
}

/// A NIP-55 signer app on Android.
class SignerAppLogin extends KeyLogin {
  const SignerAppLogin({required this.pubkey, this.package});

  @override
  final String pubkey;
  final String? package;

  @override
  Map<String, Object?> toJson() => {
    'method': 'app',
    'pubkey': pubkey,
    'package': ?package,
  };
}

/// A login and the token of the session it opened.
class StoredLogin {
  const StoredLogin(this.login, {this.session});

  factory StoredLogin.fromJson(Map<String, Object?> json) => StoredLogin(
    KeyLogin.fromJson(switch (json['login']) {
      Map<String, Object?> login => login,
      _ => throw const FormatException('invalid stored login'),
    }),
    session: json['session'] as String?,
  );

  final KeyLogin login;
  final String? session;

  Map<String, Object?> toJson() => {
    'login': login.toJson(),
    'session': ?session,
  };
}
