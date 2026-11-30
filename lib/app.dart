import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'accounts/accounts_controller.dart';
import 'delivery/delivery_controller.dart';
import 'history/history_controller.dart';
import 'l10n/generated/app_localizations.dart';
import 'pairing/incoming_links.dart';
import 'screens/home_screen.dart';
import 'theme.dart';

class CladoniaApp extends StatefulWidget {
  const CladoniaApp({
    super.key,
    required this.accounts,
    required this.delivery,
    required this.history,
    this.links,
  });

  final AccountsController accounts;
  final DeliveryController delivery;
  final HistoryController history;

  /// The `cladonia://` links the system hands the app; tests pass their own.
  final Stream<Uri>? links;

  @override
  State<CladoniaApp> createState() => _CladoniaAppState();
}

class _CladoniaAppState extends State<CladoniaApp> {
  final _navigator = GlobalKey<NavigatorState>();
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () {
        unawaited(widget.delivery.resumed());
        unawaited(widget.history.refresh());
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigator,
      scaffoldMessengerKey: _messenger,
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      theme: cladoniaTheme(Brightness.light),
      darkTheme: cladoniaTheme(Brightness.dark),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => IncomingLinks(
        accounts: widget.accounts,
        navigatorKey: _navigator,
        messengerKey: _messenger,
        links: widget.links,
        child: child!,
      ),
      home: HomeScreen(
        accounts: widget.accounts,
        delivery: widget.delivery,
        history: widget.history,
      ),
    );
  }
}
