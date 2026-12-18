import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'accounts/accounts_controller.dart';
import 'admin/admin_controller.dart';
import 'admin/admin_screen.dart';
import 'delivery/relay_lists_controller.dart';
import 'delivery/channel_controller.dart';
import 'delivery/delivery_controller.dart';
import 'desktop/desktop_shell.dart';
import 'desktop/title_bar.dart';
import 'history/history_controller.dart';
import 'history/seen_mark.dart';
import 'joining/joining_controller.dart';
import 'l10n/generated/app_localizations.dart';
import 'messages/moderation.dart';
import 'opening/event_opener.dart';
import 'pairing/incoming_links.dart';
import 'settings/language_setting.dart';
import 'settings/pictures_setting.dart';
import 'screens/home_screen.dart';
import 'theme.dart';

class CladoniaApp extends StatefulWidget {
  const CladoniaApp({
    super.key,
    required this.accounts,
    required this.delivery,
    required this.channels,
    required this.history,
    required this.seen,
    required this.joining,
    required this.admin,
    required this.lists,
    required this.adminTaps,
    required this.opener,
    required this.moderation,
    required this.pictures,
    required this.language,
    this.loginItem,
    this.titleBar,
    this.onLink,
    this.links,
  });

  final AccountsController accounts;
  final DeliveryController delivery;
  final ChannelController channels;
  final HistoryController history;
  final SeenMark seen;
  final JoiningController joining;
  final AdminController admin;
  final RelayListsController lists;
  final AdminTaps adminTaps;
  final EventOpener opener;
  final Moderation moderation;
  final PicturesSetting pictures;
  final LanguageSetting language;

  /// Set on a computer.
  final LoginItemSetting? loginItem;

  /// The height of the Mac title bar, which the window draws over the app.
  final ValueListenable<double>? titleBar;

  /// Runs for each `cladonia://` link, such as to show a window closed to the
  /// menu bar.
  final VoidCallback? onLink;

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
      onInactive: () => unawaited(
        widget.seen.leave(widget.history.items.firstOrNull?.payload.at),
      ),
      onResume: () {
        widget.seen.back();
        _inFront();
        unawaited(widget.channels.resumed());
        unawaited(widget.delivery.loadArrival());
        unawaited(widget.admin.refresh());
        unawaited(widget.opener.refreshSystemApp());
      },
    );
    // Opened in front, from a notification or the launcher, rather than at
    // login behind a closed window.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        _inFront();
      }
      _openAdminTap();
    });
    widget.adminTaps.addListener(_openAdminTap);
  }

  @override
  void dispose() {
    widget.adminTaps.removeListener(_openAdminTap);
    _lifecycle.dispose();
    super.dispose();
  }

  /// The list shows what the notifications said: they go from this screen,
  /// and from the keys' other devices once the list is read again.
  void _inFront() {
    unawaited(widget.delivery.clearShown());
    unawaited(
      widget.history.refresh().whenComplete(
        () => widget.delivery.sawEverything(listed: widget.history.newest),
      ),
    );
  }

  /// Before the first frame, the tap waits for it.
  void _openAdminTap() {
    final navigator = _navigator.currentState;
    if (navigator == null) return;
    if (widget.adminTaps.next() case final pubkey?) {
      unawaited(
        navigator.push(
          accessRequestsRoute(
            admin: widget.admin,
            accounts: widget.accounts,
            opener: widget.opener,
            pubkey: pubkey,
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: widget.language,
      builder: (context, language, _) => MaterialApp(
        navigatorKey: _navigator,
        scaffoldMessengerKey: _messenger,
        onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
        theme: cladoniaTheme(Brightness.light),
        darkTheme: cladoniaTheme(Brightness.dark),
        locale: language,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) {
          final app = AnnotatedRegion(
            value: _navigationBarStyle(Theme.of(context).brightness),
            child: ShowPictures(
              setting: widget.pictures,
              child: IncomingLinks(
                accounts: widget.accounts,
                navigatorKey: _navigator,
                messengerKey: _messenger,
                links: widget.links,
                onLink: widget.onLink,
                child: child!,
              ),
            ),
          );
          return switch (widget.titleBar) {
            final height? => TitleBarInset(height: height, child: app),
            null => app,
          };
        },
        home: HomeScreen(
          accounts: widget.accounts,
          delivery: widget.delivery,
          channels: widget.channels,
          history: widget.history,
          seen: widget.seen,
          joining: widget.joining,
          admin: widget.admin,
          lists: widget.lists,
          opener: widget.opener,
          moderation: widget.moderation,
          pictures: widget.pictures,
          language: widget.language,
          loginItem: widget.loginItem,
        ),
      ),
    );
  }
}

/// Without it, Android lays a translucent bar behind its 3-button navigation.
SystemUiOverlayStyle _navigationBarStyle(Brightness brightness) =>
    SystemUiOverlayStyle(
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarContrastEnforced: false,
      systemNavigationBarIconBrightness: brightness == Brightness.light
          ? Brightness.dark
          : Brightness.light,
    );
