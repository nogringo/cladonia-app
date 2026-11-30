import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../accounts/accounts_controller.dart';
import '../delivery/delivery_controller.dart';
import '../l10n/generated/app_localizations.dart';
import '../pairing/pairing_dialog.dart';
import '../pairing/qr_scanner.dart';
import '../profiles/profile.dart';
import '../protocol/api.dart';
import '../protocol/models.dart';
import '../theme.dart';

enum _HomeAction { sendTest }

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.accounts, required this.delivery});

  final AccountsController accounts;
  final DeliveryController delivery;

  Future<void> _sendTest(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await delivery.sendTest();
    } on ApiException catch (error) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            error.statusCode == 429 ? l10n.testTooSoon : l10n.testFailed,
          ),
        ),
      );
    } on Exception {
      messenger.showSnackBar(SnackBar(content: Text(l10n.testFailed)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: accounts,
      builder: (context, _) {
        final hasKeys = accounts.keys.isNotEmpty;
        return Scaffold(
          appBar: AppBar(
            title: Text(l10n.appTitle),
            actions: [
              if (hasKeys)
                IconButton(
                  icon: const Icon(Icons.person_add_alt_1),
                  tooltip: l10n.addAccount,
                  onPressed: () => _chooseHowToAdd(context, accounts),
                ),
              if (hasKeys)
                PopupMenuButton<_HomeAction>(
                  onSelected: (action) => switch (action) {
                    _HomeAction.sendTest => _sendTest(context),
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: _HomeAction.sendTest,
                      child: Text(l10n.sendTest),
                    ),
                  ],
                ),
            ],
          ),
          body: switch ((accounts.loaded, hasKeys)) {
            (false, _) => const SizedBox.shrink(),
            (true, false) => _NoAccount(accounts: accounts),
            (true, true) => _AccountList(
              accounts: accounts,
              delivery: delivery,
            ),
          },
        );
      },
    );
  }
}

Future<void> _scan(BuildContext context, AccountsController accounts) async {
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

Future<void> _chooseHowToAdd(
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
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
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
        ],
      ),
    ),
  );
  if (scan == null || !context.mounted) return;
  if (scan) {
    await _scan(context, accounts);
  } else {
    await showPairingDialog(context, accounts);
  }
}

class _NoAccount extends StatelessWidget {
  const _NoAccount({required this.accounts});

  final AccountsController accounts;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                header: true,
                child: Text(
                  l10n.noAccountTitle,
                  style: theme.textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                l10n.noAccountBody,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 12,
                runSpacing: 12,
                children: [
                  if (canScanQrCodes)
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: theme.colorScheme.tertiary,
                        foregroundColor: theme.colorScheme.onTertiary,
                      ),
                      icon: const Icon(Icons.qr_code_scanner),
                      label: Text(l10n.scanCode),
                      onPressed: () => _scan(context, accounts),
                    ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.content_paste),
                    label: Text(l10n.pasteLink),
                    onPressed: () => showPairingDialog(context, accounts),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AccountList extends StatelessWidget {
  const _AccountList({required this.accounts, required this.delivery});

  final AccountsController accounts;
  final DeliveryController delivery;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        _BackgroundWarning(delivery: delivery),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Semantics(
            header: true,
            child: Text(
              l10n.accountsTitle,
              style: theme.textTheme.titleMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
        for (final pubkey in accounts.keys)
          _AccountTile(
            accounts: accounts,
            pubkey: pubkey,
            profile: accounts.profileOf(pubkey),
          ),
      ],
    );
  }
}

/// Shown on Android while the app keeps its own connection and battery
/// optimization may stop it.
class _BackgroundWarning extends StatefulWidget {
  const _BackgroundWarning({required this.delivery});

  final DeliveryController delivery;

  @override
  State<_BackgroundWarning> createState() => _BackgroundWarningState();
}

class _BackgroundWarningState extends State<_BackgroundWarning> {
  late final AppLifecycleListener _lifecycle;
  bool _atRisk = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _check);
    widget.delivery.channel.addListener(_check);
    _check();
  }

  @override
  void dispose() {
    widget.delivery.channel.removeListener(_check);
    _lifecycle.dispose();
    super.dispose();
  }

  void _check() => unawaited(_update());

  Future<void> _update() async {
    final background = widget.delivery.background;
    var atRisk = false;
    if (background != null &&
        widget.delivery.channel.value == Channel.connection) {
      try {
        atRisk = await background.batteryOptimized();
      } on Exception {
        // Unknown: no warning.
      }
    }
    if (mounted && atRisk != _atRisk) setState(() => _atRisk = atRisk);
  }

  @override
  Widget build(BuildContext context) {
    final background = widget.delivery.background;
    if (!_atRisk || background == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Card.filled(
        color: theme.colorScheme.secondaryContainer,
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 8, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.battery_alert, color: theme.colorScheme.error),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        l10n.backgroundWarningTitle,
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Text(
                  l10n.backgroundWarningBody,
                  style: theme.textTheme.bodyMedium,
                ),
              ),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton(
                  onPressed: () => unawaited(background.allowInBackground()),
                  child: Text(l10n.allowInBackground),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

enum _AccountAction { remove }

class _AccountTile extends StatelessWidget {
  const _AccountTile({
    required this.accounts,
    required this.pubkey,
    required this.profile,
  });

  final AccountsController accounts;
  final String pubkey;
  final Profile? profile;

  Future<void> _remove(BuildContext context, String label) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(l10n.removeAccountQuestion(label)),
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
            child: Text(l10n.remove),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await accounts.remove(pubkey);
    } on Exception {
      messenger.showSnackBar(SnackBar(content: Text(l10n.removeError)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final name = profile?.name;
    final npub = shortNpub(pubkey);
    final label = name ?? npub;
    return ListTile(
      leading: _Avatar(name: name, picture: profile?.picture),
      title: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: name == null ? const TextStyle(fontFamily: mono) : null,
      ),
      subtitle: name == null
          ? null
          : Text(
              npub,
              style: theme.textTheme.bodySmall?.copyWith(
                fontFamily: mono,
                color: theme.colorScheme.onSurfaceVariant,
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

class _Avatar extends StatelessWidget {
  const _Avatar({required this.name, required this.picture});

  final String? name;
  final String? picture;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final picture = this.picture;
    final initial = name?.characters.first.toUpperCase();
    return ExcludeSemantics(
      child: CircleAvatar(
        backgroundColor: scheme.secondaryContainer,
        foregroundColor: scheme.onSecondaryContainer,
        foregroundImage: picture == null ? null : NetworkImage(picture),
        onForegroundImageError: picture == null ? null : (_, _) {},
        child: initial == null ? const Icon(Icons.person) : Text(initial),
      ),
    );
  }
}
