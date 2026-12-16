import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Whether the system opens the app when the user logs in.
abstract interface class LoginItem {
  /// Null where the system cannot, before macOS 13.
  Future<bool?> enabled();

  /// Returns whether it is on: macOS may first ask the user to approve it in
  /// System Settings, which it opens.
  Future<bool> setEnabled(bool enabled);
}

/// The last known state of a [LoginItem], so that a screen opens with it
/// rather than showing its switch once asked. Null where the system cannot.
class LoginItemSetting extends ValueNotifier<bool?> {
  LoginItemSetting(this._item) : super(null);

  final LoginItem _item;

  /// Also after a visit to System Settings or the menu bar, where it can
  /// change.
  Future<void> load() async => value = await _item.enabled();

  Future<void> set(bool enabled) async {
    value = enabled;
    value = await _item.setEnabled(enabled);
  }
}

/// The app beyond its window on a computer (app.md, section 4.8): an icon in
/// the menu bar or the system tray with the unread count and a menu, the
/// launch at login, and a window that closes to that icon while notifications
/// keep coming.
class DesktopShell implements LoginItem {
  static const _channel = MethodChannel('cladonia/desktop');

  /// [onWake] runs when the computer wakes from sleep, [onTitleBar] when the
  /// Mac title bar changes height, as it does in full screen.
  void listen({
    required void Function() onWake,
    required void Function(double height) onTitleBar,
  }) => _channel.setMethodCallHandler((call) async {
    switch (call.method) {
      case 'woke':
        onWake();
      case 'titleBar':
        onTitleBar((call.arguments as num).toDouble());
    }
  });

  /// The height of the Mac title bar, which the window draws over the app.
  Future<double> titleBarHeight() async =>
      (await _channel.invokeMethod<num>('titleBar'))?.toDouble() ?? 0;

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

  /// [label] is what the tooltip and screen readers say of the icon.
  Future<void> showUnread(int count, String label) =>
      _channel.invokeMethod('unread', {'count': count, 'label': label});

  Future<void> showWindow() => _channel.invokeMethod('showWindow');

  @override
  Future<bool?> enabled() => _channel.invokeMethod<bool>('loginItem');

  @override
  Future<bool> setEnabled(bool enabled) async =>
      await _channel.invokeMethod<bool>('setLoginItem', enabled) ?? false;
}
