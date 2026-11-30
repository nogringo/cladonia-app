import 'package:material_ui/material_ui.dart';

import 'generated/app_localizations.dart';

/// The texts in the system's language, for what shows outside the app's
/// widgets, such as notifications.
AppLocalizations systemLocalizations() => lookupAppLocalizations(
  basicLocaleListResolution(
    WidgetsBinding.instance.platformDispatcher.locales,
    AppLocalizations.supportedLocales,
  ),
);
