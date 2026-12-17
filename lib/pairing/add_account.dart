import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../accounts/accounts_controller.dart';
import '../l10n/generated/app_localizations.dart';
import '../login/key_dialog.dart';
import '../login/remote_signer_dialog.dart';
import '../login/signer_app_login.dart';
import 'pairing_dialog.dart';
import 'qr_scanner.dart';

Future<void> scanToPair(
  BuildContext context,
  AccountsController accounts,
) async {
  final text = await scanQrCode(context);
  if (text == null || !context.mounted) return;
  final link = parsePairingLink(text);
  if (link == null) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(AppLocalizations.of(context).notAPairingLink)),
    );
    return;
  }
  await showPairingDialog(context, accounts, link: link);
}

enum _Way { signerApp, remoteSigner, privateKey, scan, paste }

/// Offers the ways to log in, then those to pair from the website.
Future<void> addAccount(
  BuildContext context,
  AccountsController accounts,
) async {
  final signerApp = await accounts.signers.hasSignerApp();
  if (!context.mounted) return;
  final way = await switch (defaultTargetPlatform) {
    TargetPlatform.macOS ||
    TargetPlatform.windows ||
    TargetPlatform.linux => showDialog<_Way>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(AppLocalizations.of(context).addAccount),
        children: _ways(context, signerApp: signerApp),
      ),
    ),
    _ => showModalBottomSheet<_Way>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Semantics(
                  header: true,
                  child: Text(
                    AppLocalizations.of(context).addAccount,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ),
              ..._ways(context, signerApp: signerApp),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    ),
  };
  if (way == null || !context.mounted) return;
  switch (way) {
    case _Way.signerApp:
      await logInWithSignerApp(context, accounts);
    case _Way.remoteSigner:
      final canOpenSigner = await accounts.signers.opensNostrConnect();
      if (!context.mounted) return;
      await showRemoteSignerLogin(
        context,
        accounts,
        canOpenSigner: canOpenSigner,
      );
    case _Way.privateKey:
      await showKeyLogin(context, accounts);
    case _Way.scan:
      await scanToPair(context, accounts);
    case _Way.paste:
      await showPairingDialog(context, accounts);
  }
}

List<Widget> _ways(BuildContext context, {required bool signerApp}) {
  final l10n = AppLocalizations.of(context);
  final theme = Theme.of(context);
  Widget option(_Way way, IconData icon, String title, [String? help]) =>
      ListTile(
        leading: Icon(icon),
        title: Text(title),
        subtitle: help == null ? null : Text(help),
        onTap: () => Navigator.of(context).pop(way),
      );
  return [
    if (signerApp)
      option(
        _Way.signerApp,
        Icons.security,
        l10n.loginSignerApp,
        l10n.loginSignerAppHelp,
      ),
    option(
      _Way.remoteSigner,
      Icons.phonelink_lock,
      l10n.loginRemote,
      l10n.loginRemoteHelp,
    ),
    option(_Way.privateKey, Icons.key, l10n.loginKey, l10n.loginKeyLabel),
    Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Semantics(
        header: true,
        child: Text(
          l10n.pairFromWebsite,
          style: theme.textTheme.titleSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    ),
    if (canScanQrCodes) option(_Way.scan, Icons.qr_code_scanner, l10n.scanCode),
    option(_Way.paste, Icons.content_paste, l10n.pasteLink),
  ];
}
