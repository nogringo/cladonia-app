import 'dart:io';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

abstract interface class KeyValueStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// The Keychain on macOS, the Keystore on Android.
class KeychainStore implements KeyValueStore {
  // The legacy Keychain needs no keychain-access-groups entitlement, which
  // would need a provisioning profile for a Developer ID build.
  KeychainStore({String service = 'net.cladonia.app'})
    : _storage = FlutterSecureStorage(
        mOptions: MacOsOptions(
          accountName: service,
          usesDataProtectionKeychain: false,
        ),
      );

  /// The plugin's default service, shared with every app that keeps it,
  /// where builds before December 2026 kept all their entries. The same
  /// store as [KeychainStore.new] off macOS.
  KeychainStore.legacy() : this(service: AppleOptions.defaultAccountName);

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// One file per entry, for what is not secret.
class FileStore implements KeyValueStore {
  FileStore(this._directory);

  static Future<Directory> appDirectory() async =>
      Directory('${(await getApplicationSupportDirectory()).path}/state');

  final Future<Directory> Function() _directory;
  final _random = Random();

  Future<File> _file(String key) async =>
      File('${(await _directory()).path}/$key');

  @override
  Future<String?> read(String key) async {
    try {
      return await (await _file(key)).readAsString();
    } on PathNotFoundException {
      return null;
    }
  }

  @override
  Future<void> write(String key, String value) async {
    final file = await _file(key);
    await file.parent.create(recursive: true);
    // Several engines may write the same entry at once.
    final next = File('${file.path}.${_random.nextInt(1 << 32)}');
    await next.writeAsString(value);
    await next.rename(file.path);
  }

  @override
  Future<void> delete(String key) async {
    try {
      await (await _file(key)).delete();
    } on PathNotFoundException {
      return;
    }
  }
}

/// Moves each entry out of [_from] the first time it is read.
class MovingStore implements KeyValueStore {
  MovingStore(this._to, this._from);

  final KeyValueStore _to;
  final KeyValueStore _from;

  @override
  Future<String?> read(String key) async {
    if (await _to.read(key) case final value?) return value;
    final value = await _from.read(key);
    if (value != null) {
      await _to.write(key, value);
      await _from.delete(key);
    }
    return value;
  }

  @override
  Future<void> write(String key, String value) => _to.write(key, value);

  /// From both, so that an entry never read since cannot come back.
  @override
  Future<void> delete(String key) async {
    await _to.delete(key);
    await _from.delete(key);
  }
}
