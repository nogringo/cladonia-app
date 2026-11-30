// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for French (`fr`).
class AppLocalizationsFr extends AppLocalizations {
  AppLocalizationsFr([String locale = 'fr']) : super(locale);

  @override
  String get appTitle => 'Cladonia';

  @override
  String get noAccountTitle => 'Aucun compte pour l\'instant';

  @override
  String get noAccountBody =>
      'Sur cladonia.net, ouvrez Appareils dans votre compte et affichez un code d\'appairage. Scannez-le avec cette application, ou ouvrez son lien sur cet appareil.';
}
