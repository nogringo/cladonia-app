import 'package:material_ui/material_ui.dart';

import '../accounts/accounts_controller.dart';
import '../l10n/generated/app_localizations.dart';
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

/// Offers to scan a code or to paste a link, only the link without a camera.
Future<void> addAccount(
  BuildContext context,
  AccountsController accounts,
) async {
  if (!canScanQrCodes) {
    await showPairingDialog(context, accounts);
    return;
  }
  final l10n = AppLocalizations.of(context);
  final scan = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Semantics(
              header: true,
              child: Text(
                l10n.addAccount,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.qr_code_scanner),
            title: Text(l10n.scanCode),
            onTap: () => Navigator.of(context).pop(true),
          ),
          ListTile(
            leading: const Icon(Icons.content_paste),
            title: Text(l10n.pasteLink),
            onTap: () => Navigator.of(context).pop(false),
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
  if (scan == null || !context.mounted) return;
  if (scan) {
    await scanToPair(context, accounts);
  } else {
    await showPairingDialog(context, accounts);
  }
}
