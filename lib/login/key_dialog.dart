import 'package:dostr_nip49/dostr_nip49.dart';
import 'package:material_ui/material_ui.dart';

import '../accounts/accounts_controller.dart';
import '../l10n/generated/app_localizations.dart';
import 'login_errors.dart';
import 'signers.dart';

/// Logs in with a pasted nsec or ncryptsec. Returns true once paired.
Future<bool> showKeyLogin(
  BuildContext context,
  AccountsController accounts,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (_) => _KeyDialog(accounts: accounts),
    ) ??
    false;

class _KeyDialog extends StatefulWidget {
  const _KeyDialog({required this.accounts});

  final AccountsController accounts;

  @override
  State<_KeyDialog> createState() => _KeyDialogState();
}

class _KeyDialogState extends State<_KeyDialog> {
  final _key = TextEditingController();
  final _password = TextEditingController();
  PastedKey? _pasted;
  bool _working = false;
  String? _keyError;
  String? _passwordError;
  String? _error;

  @override
  void dispose() {
    _key.dispose();
    _password.dispose();
    super.dispose();
  }

  void _onKey(String text) => setState(() {
    _pasted = Signers.parseKey(text);
    _keyError = null;
    _error = null;
  });

  Future<void> _logIn() async {
    final l10n = AppLocalizations.of(context);
    final pasted = Signers.parseKey(_key.text);
    if (pasted == null) {
      setState(() => _keyError = l10n.loginBadKey);
      return;
    }
    setState(() {
      _working = true;
      _passwordError = null;
      _error = null;
    });
    try {
      final login = switch (pasted) {
        PastedNsec(:final login) => login,
        PastedNcryptsec(:final ncryptsec) => await Signers.decrypt(
          ncryptsec,
          _password.text,
        ),
      };
      await widget.accounts.logIn(login);
      if (mounted) Navigator.of(context).pop(true);
    } on Nip49WrongPasswordException {
      if (!mounted) return;
      setState(() {
        _working = false;
        _passwordError = l10n.loginWrongPassword;
      });
    } on Exception catch (error) {
      if (!mounted) return;
      setState(() {
        _working = false;
        _error = describeLoginError(l10n, error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(l10n.loginKey),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _key,
              autofocus: true,
              enabled: !_working,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: l10n.loginKeyLabel,
                errorText: _keyError,
              ),
              onChanged: _onKey,
              onSubmitted: (_) => _logIn(),
            ),
            if (_pasted is PastedNcryptsec) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _password,
                enabled: !_working,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  labelText: l10n.loginPasswordLabel,
                  errorText: _passwordError,
                ),
                onSubmitted: (_) => _logIn(),
              ),
            ],
            const SizedBox(height: 16),
            Text(
              l10n.loginKeyNote,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (_error case final error?) ...[
              const SizedBox(height: 12),
              Semantics(
                liveRegion: true,
                child: Text(
                  error,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _working ? null : () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: theme.colorScheme.tertiary,
            foregroundColor: theme.colorScheme.onTertiary,
          ),
          onPressed: _working ? null : _logIn,
          child: Text(_working ? l10n.loggingIn : l10n.logIn),
        ),
      ],
    );
  }
}
