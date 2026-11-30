import 'package:flutter/services.dart';

/// Whether the system opens the app when the user logs in.
abstract interface class LoginItem {
  /// Null where the system cannot, before macOS 13.
  Future<bool?> enabled();

  /// Returns whether it is on: macOS may first ask the user to approve it in
  /// System Settings, which it opens.
  Future<bool> setEnabled(bool enabled);
}

/// The app beyond its window on a Mac (app.md, section 4.8): an icon in the
/// menu bar with the unread count and a menu, the login item, and a window
/// that closes to the menu bar while notifications keep coming.
class MacShell implements LoginItem {
  static const _channel = MethodChannel('cladonia/desktop');

  /// [onWake] runs when the Mac wakes from sleep.
  void listen({required void Function() onWake}) =>
      _channel.setMethodCallHandler((call) async {
        if (call.method == 'woke') onWake();
      });

  /// The menu's items, in the user's language.
  Future<void> setTexts({
    required String open,
    required String openAtLogin,
    required String quit,
  }) => _channel.invokeMethod('texts', {
    'open': open,
    'openAtLogin': openAtLogin,
    'quit': quit,
  });

  /// [label] is what VoiceOver and the tooltip say of the icon.
  Future<void> showUnread(int count, String label) =>
      _channel.invokeMethod('unread', {'count': count, 'label': label});

  Future<void> showWindow() => _channel.invokeMethod('showWindow');

  @override
  Future<bool?> enabled() => _channel.invokeMethod<bool>('loginItem');

  @override
  Future<bool> setEnabled(bool enabled) async =>
      await _channel.invokeMethod<bool>('setLoginItem', enabled) ?? false;
}
