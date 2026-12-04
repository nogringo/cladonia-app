import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';

import '../protocol/models.dart';

/// How this device names itself in the device lists of its keys.
class ThisDevice {
  const ThisDevice({required this.platform, required this.name});

  static Future<ThisDevice> describe() async {
    final info = DeviceInfoPlugin();
    final (platform, name) = switch (defaultTargetPlatform) {
      TargetPlatform.android => (
        DevicePlatform.android,
        (await info.androidInfo).model,
      ),
      TargetPlatform.macOS => (
        DevicePlatform.macos,
        (await info.macOsInfo).computerName,
      ),
      TargetPlatform.windows => (
        DevicePlatform.windows,
        (await info.windowsInfo).computerName,
      ),
      // device_info_plus names the distribution, not the computer.
      TargetPlatform.linux => (DevicePlatform.linux, Platform.localHostname),
      final other => throw UnsupportedError('$other is not supported yet'),
    };
    final trimmed = name.trim();
    return ThisDevice(
      platform: platform,
      name: trimmed.isEmpty
          ? platform.label
          : String.fromCharCodes(trimmed.runes.take(64)),
    );
  }

  final DevicePlatform platform;

  /// 1 to 64 characters, as the server requires.
  final String name;
}

extension on DevicePlatform {
  String get label => switch (this) {
    DevicePlatform.android => 'Android',
    DevicePlatform.ios => 'iPhone',
    DevicePlatform.macos => 'Mac',
    DevicePlatform.windows => 'Windows',
    DevicePlatform.linux => 'Linux',
  };
}
