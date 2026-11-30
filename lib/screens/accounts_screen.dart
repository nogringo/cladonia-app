import 'package:material_ui/material_ui.dart';

import '../accounts/accounts_controller.dart';
import '../joining/joining_controller.dart';
import '../joining/joining_screen.dart';
import '../l10n/generated/app_localizations.dart';
import '../opening/event_opener.dart';
import '../pairing/add_account.dart';
import '../profiles/profile.dart';
import '../protocol/api.dart';
import '../settings/account_settings_screen.dart';
import '../theme.dart';
import 'avatar.dart';

/// The keys paired with this device.
class AccountsScreen extends StatelessWidget {
  const AccountsScreen({
    super.key,
    required this.accounts,
    required this.joining,
    required this.opener,
  });

  final AccountsController accounts;
  final JoiningController joining;
  final EventOpener opener;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([accounts, joining]),
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          title: Text(l10n.accountsTitle),
          actions: [
            IconButton(
              icon: const Icon(Icons.person_add_alt_1),
              tooltip: l10n.addAccount,
              onPressed: () => addAccount(context, accounts),
            ),
          ],
        ),
        body: ListView(
          padding: EdgeInsets.only(
            top: 8,
            bottom: 8 + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            for (final pubkey in accounts.keys)
              _AccountTile(
                accounts: accounts,
                joining: joining,
                opener: opener,
                pubkey: pubkey,
                profile: accounts.profileOf(pubkey),
              ),
          ],
        ),
      ),
    );
  }
}

enum _AccountAction { remove }

class _AccountTile extends StatelessWidget {
  const _AccountTile({
    required this.accounts,
    required this.joining,
    required this.opener,
    required this.pubkey,
    required this.profile,
  });

  final AccountsController accounts;
  final JoiningController joining;
  final EventOpener opener;
  final String pubkey;
  final Profile? profile;

  Future<bool> _confirm(
    BuildContext context,
    String question,
    String action,
  ) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(question),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(action),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  Future<void> _remove(BuildContext context, String label) async {
    final l10n = AppLocalizations.of(context);
    final question = l10n.removeAccountQuestion(label);
    if (!await _confirm(context, question, l10n.remove) || !context.mounted) {
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      await accounts.remove(pubkey);
    } on Exception catch (error) {
      final host = accounts.origin?.host;
      // A server gone for good would otherwise keep its last account here.
      final canLeave =
          isUnreachable(error) && accounts.keys.length == 1 && host != null;
      if (!canLeave || !context.mounted) {
        messenger.showSnackBar(SnackBar(content: Text(l10n.removeError)));
        return;
      }
      final anyway = l10n.removeUnreachable(host, label);
      if (!await _confirm(context, anyway, l10n.removeAnyway)) return;
      await accounts.forgetServer();
    }
    // Without an account, the home screen explains pairing.
    if (accounts.keys.isEmpty) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final name = profile?.name;
    final npub = shortNpub(pubkey);
    final label = name ?? npub;
    final outsider = joining.of(pubkey)?.member == false;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return ListTile(
      leading: PersonAvatar(name: name, picture: profile?.picture),
      title: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: name == null ? const TextStyle(fontFamily: mono) : null,
      ),
      subtitle: outsider
          ? Text(l10n.accountNotMember, style: muted)
          : name == null
          ? null
          : Text(npub, style: muted?.copyWith(fontFamily: mono)),
      onTap: outsider
          ? () => openJoining(context, joining, accounts, pubkey)
          : () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => AccountSettingsScreen(
                  accounts: accounts,
                  opener: opener,
                  pubkey: pubkey,
                ),
              ),
            ),
      trailing: PopupMenuButton<_AccountAction>(
        tooltip: l10n.accountMenu(label),
        onSelected: (action) => switch (action) {
          _AccountAction.remove => _remove(context, label),
        },
        itemBuilder: (_) => [
          PopupMenuItem(
            value: _AccountAction.remove,
            child: Text(l10n.removeAccount),
          ),
        ],
      ),
    );
  }
}
