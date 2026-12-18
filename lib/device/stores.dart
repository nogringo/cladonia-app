import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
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
  KeychainStore({String service = _service})
    : _storage = FlutterSecureStorage(
        mOptions: MacOsOptions(
          accountName: service,
          usesDataProtectionKeychain: false,
        ),
      );

  // The legacy Keychain is shared between apps, unlike the container: this
  // follows the bundle identifiers of macos/Runner/Configs/AppInfo.xcconfig.
  static const _service = kReleaseMode
      ? 'net.cladonia.app'
      : 'net.cladonia.app.dev';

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
