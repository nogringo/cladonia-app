import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../device/device_service.dart';
import '../l10n/generated/app_localizations.dart';

/// The language the app shows, null to follow the system's. Each engine keeps
/// its own, read from the device's store.
class LanguageSetting extends ValueNotifier<Locale?> {
  LanguageSetting(this._device) : super(null);

  final DeviceService _device;

  Future<void> load() async {
    final code = await _device.language();
    value = AppLocalizations.supportedLocales
        .where((locale) => locale.languageCode == code)
        .firstOrNull;
  }

  Future<void> set(Locale? language) async {
    // Saved first: the change makes the other engines read it.
    await _device.saveLanguage(language?.languageCode);
    value = language;
  }

  /// For what shows outside the app's widgets, such as notifications.
  AppLocalizations texts() => lookupAppLocalizations(
    value ??
        basicLocaleListResolution(
          PlatformDispatcher.instance.locales,
          AppLocalizations.supportedLocales,
        ),
  );
}
