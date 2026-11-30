import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../accounts/accounts_controller.dart';
import '../l10n/generated/app_localizations.dart';
import 'login_errors.dart';

/// Logs in through a NIP-55 signer app, in a dialog that shows the progress
/// once the signer app hands back. Returns true once paired.
Future<bool> logInWithSignerApp(
  BuildContext context,
  AccountsController accounts,
) async =>
    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _SignerAppDialog(accounts: accounts),
    ) ??
    false;

class _SignerAppDialog extends StatefulWidget {
  const _SignerAppDialog({required this.accounts});

  final AccountsController accounts;

  @override
  State<_SignerAppDialog> createState() => _SignerAppDialogState();
}

class _SignerAppDialogState extends State<_SignerAppDialog> {
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_logIn());
  }

  Future<void> _logIn() async {
    try {
      final login = await widget.accounts.signers.signerApp();
      await widget.accounts.logIn(login);
      if (mounted) Navigator.of(context).pop(true);
    } on Exception catch (error) {
      if (!mounted) return;
      setState(
        () => _error = describeLoginError(AppLocalizations.of(context), error),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final error = _error;
    return AlertDialog(
      title: Text(l10n.loginSignerApp),
      content: Semantics(
        liveRegion: true,
        child: error == null
            ? Row(
                children: [
                  const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 16),
                  Text(l10n.loggingIn),
                ],
              )
            : Text(error, style: TextStyle(color: theme.colorScheme.error)),
      ),
      actions: [
        if (error != null)
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.close),
          ),
      ],
    );
  }
}
