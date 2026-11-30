import 'dart:convert';

import 'package:flutter/services.dart';

import '../l10n/generated/app_localizations.dart';
import '../protocol/payload.dart';

/// What keeps notifications coming on Android when no UnifiedPush
/// distributor is installed: the connection runs in a foreground service,
/// with an engine of its own (`connectionMain`), restarted after a reboot.
abstract interface class AndroidBackground {
  /// Also makes a running service read the paired keys and the language
  /// again.
  Future<void> startConnection();
  Future<void> stopConnection();

  /// True while Android may stop the app in the background.
  Future<bool> batteryOptimized();

  /// Asks the user to let the app run in the background.
  Future<void> allowInBackground();

  /// The name an installed app shows, such as a distributor's.
  Future<String?> appName(String package);
}

class AndroidBackgroundChannel implements AndroidBackground {
  AndroidBackgroundChannel(this._l10n);

  final AppLocalizations Function() _l10n;

  static const _channel = MethodChannel('cladonia/background');

  /// [onReceived] gets what the service's engine shows while the app's
  /// window is open.
  void listen({required void Function(Payload payload) onReceived}) =>
      _channel.setMethodCallHandler((call) async {
        if (call.method != 'received') return;
        try {
          onReceived(Payload.fromJson(jsonDecode(call.arguments as String)));
        } on FormatException {
          // From another version of the app, during an update.
        }
      });

  @override
  Future<void> startConnection() {
    final l10n = _l10n();
    return _channel.invokeMethod('startConnection', {
      'channel': l10n.connectionChannel,
      'title': l10n.connectionNoticeTitle,
      'text': l10n.connectionNoticeText,
    });
  }

  @override
  Future<void> stopConnection() => _channel.invokeMethod('stopConnection');

  @override
  Future<bool> batteryOptimized() async =>
      await _channel.invokeMethod<bool>('batteryOptimized') ?? false;

  @override
  Future<void> allowInBackground() =>
      _channel.invokeMethod('allowInBackground');

  @override
  Future<String?> appName(String package) =>
      _channel.invokeMethod<String>('appName', package);
}

/// The side of the foreground service that runs in its own engine.
class ConnectionServiceChannel {
  static const _channel = MethodChannel('cladonia/connection');

  /// [onReload] runs when the app paired or removed a key, or changed
  /// language.
  void listen({required Future<void> Function() onReload}) =>
      _channel.setMethodCallHandler((call) async {
        if (call.method == 'reload') await onReload();
      });

  /// Hands what this engine received to the app's window, if it is open.
  void forward(Payload payload) =>
      _channel.invokeMethod('received', jsonEncode(payload.toJson())).ignore();

  /// Ends the service, once no key is paired anymore.
  Future<void> stop() => _channel.invokeMethod('stop');
}
