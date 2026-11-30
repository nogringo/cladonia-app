import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:material_ui/material_ui.dart';

import '../accounts/accounts_controller.dart';
import '../l10n/generated/app_localizations.dart';
import 'pairing_dialog.dart';

/// Opens the pairing dialog for each `cladonia://` link the system hands the
/// app, the one that launched it included.
class IncomingLinks extends StatefulWidget {
  const IncomingLinks({
    super.key,
    required this.accounts,
    required this.navigatorKey,
    required this.messengerKey,
    required this.child,
    this.links,
    this.onLink,
  });

  final AccountsController accounts;
  final GlobalKey<NavigatorState> navigatorKey;
  final GlobalKey<ScaffoldMessengerState> messengerKey;
  final Widget child;

  /// The system's links; tests pass their own.
  final Stream<Uri>? links;

  /// Runs for each link, before its dialog shows.
  final VoidCallback? onLink;

  @override
  State<IncomingLinks> createState() => _IncomingLinksState();
}

class _IncomingLinksState extends State<IncomingLinks> {
  StreamSubscription<Uri>? _subscription;
  bool _showing = false;

  @override
  void initState() {
    super.initState();
    _subscription = (widget.links ?? AppLinks().uriLinkStream).listen(_open);
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  Future<void> _open(Uri uri) async {
    widget.onLink?.call();
    final context = widget.navigatorKey.currentContext;
    if (context == null || _showing) return;
    final link = parsePairingLink(uri.toString());
    if (link == null) {
      widget.messengerKey.currentState?.showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context).notAPairingLink)),
      );
      return;
    }
    _showing = true;
    try {
      await showPairingDialog(context, widget.accounts, link: link);
    } finally {
      _showing = false;
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
