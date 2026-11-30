// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Cladonia';

  @override
  String get noAccountTitle => 'No account yet';

  @override
  String get noAccountBody =>
      'On cladonia.net, open Devices in your account and show a pairing code. Scan it with this app, or open its link on this device.';
}
