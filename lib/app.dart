import 'package:material_ui/material_ui.dart';

import 'l10n/generated/app_localizations.dart';
import 'screens/home_screen.dart';
import 'theme.dart';

class CladoniaApp extends StatelessWidget {
  const CladoniaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      theme: cladoniaTheme(Brightness.light),
      darkTheme: cladoniaTheme(Brightness.dark),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: const HomeScreen(),
    );
  }
}
