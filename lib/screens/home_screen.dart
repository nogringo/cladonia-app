import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../accounts/accounts_controller.dart';
import '../delivery/delivery_controller.dart';
import '../delivery/notification_text.dart';
import '../delivery/notifier.dart';
import '../history/history_controller.dart';
import '../history/history_item.dart';
import '../l10n/generated/app_localizations.dart';
import '../pairing/add_account.dart';
import '../pairing/pairing_dialog.dart';
import '../pairing/qr_scanner.dart';
import '../profiles/profile.dart';
import '../protocol/api.dart';
import '../protocol/models.dart';
import '../protocol/payload.dart';
import '../settings/mutes.dart';
import 'accounts_screen.dart';
import 'avatar.dart';

enum _HomeAction { sendTest }

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.accounts,
    required this.delivery,
    required this.history,
  });

  final AccountsController accounts;
  final DeliveryController delivery;
  final HistoryController history;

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
                  icon: const Icon(Icons.people_outline),
                  tooltip: l10n.accountsTitle,
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => AccountsScreen(accounts: accounts),
                    ),
                  ),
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
            (true, true) => _Notifications(
              accounts: accounts,
              delivery: delivery,
              history: history,
            ),
          },
        );
      },
    );
  }
}

class _Notifications extends StatelessWidget {
  const _Notifications({
    required this.accounts,
    required this.delivery,
    required this.history,
  });

  final AccountsController accounts;
  final DeliveryController delivery;
  final HistoryController history;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: history,
      builder: (context, _) {
        final items = history.items;
        final warning = _BackgroundWarning(delivery: delivery);
        return RefreshIndicator(
          onRefresh: history.refresh,
          child: ListView(
            padding: const EdgeInsets.symmetric(vertical: 8),
            children: [
              warning,
              if (items.isEmpty)
                switch (history.status) {
                  HistoryStatus.loading => const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  HistoryStatus.failed => _HistoryMessage.failed(history),
                  HistoryStatus.ready => const _HistoryMessage.empty(),
                },
              for (final item in items)
                _NotificationTile(item: item, accounts: accounts),
              if (items.isNotEmpty && history.hasMore)
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Center(
                    child: TextButton(
                      onPressed: history.loadMore,
                      child: Text(AppLocalizations.of(context).showOlder),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _HistoryMessage extends StatelessWidget {
  const _HistoryMessage.empty() : history = null;

  const _HistoryMessage.failed(HistoryController this.history);

  /// Set when the list could not be read, to try again.
  final HistoryController? history;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final history = this.history;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 48, 24, 24),
      child: Column(
        children: [
          if (history == null)
            Semantics(
              header: true,
              child: Text(
                l10n.historyEmptyTitle,
                style: theme.textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
            ),
          const SizedBox(height: 8),
          Text(
            history == null ? l10n.historyEmptyBody : l10n.historyFailed,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
          if (history != null) ...[
            const SizedBox(height: 16),
            OutlinedButton(onPressed: history.refresh, child: Text(l10n.retry)),
          ],
        ],
      ),
    );
  }
}

class _NotificationTile extends StatefulWidget {
  const _NotificationTile({required this.item, required this.accounts});

  final HistoryItem item;
  final AccountsController accounts;

  @override
  State<_NotificationTile> createState() => _NotificationTileState();
}

class _NotificationTileState extends State<_NotificationTile> {
  /// Where the menu opens: at the finger or the pointer, or in the middle
  /// when a screen reader asks for it.
  Offset? _pressedAt;

  Payload get _payload => widget.item.payload;

  String get _who {
    final author = _payload.author;
    return _payload.name ?? (author == null ? '' : shortNpub(author));
  }

  Future<void> _menu(List<MuteKind> mutes) async {
    final l10n = AppLocalizations.of(context);
    final box = context.findRenderObject()! as RenderBox;
    final overlay =
        Overlay.of(context).context.findRenderObject()! as RenderBox;
    final at = _pressedAt ?? box.localToGlobal(box.size.center(Offset.zero));
    final kind = await showMenu<MuteKind>(
      context: context,
      position: RelativeRect.fromRect(
        at & Size.zero,
        Offset.zero & overlay.size,
      ),
      items: [
        for (final kind in mutes)
          PopupMenuItem(
            value: kind,
            child: Text(switch (kind) {
              MuteKind.account => l10n.muteAccountMenu(_who),
              MuteKind.thread => l10n.muteThreadMenu,
            }),
          ),
      ],
    );
    if (kind != null && mounted) await _mute(kind);
  }

  Future<void> _mute(MuteKind kind) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final payload = _payload;
    try {
      await widget.accounts.mute(payload, kind);
    } on Exception catch (error) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            error is ApiException && error.statusCode == 409
                ? l10n.muteErrorTooMany
                : l10n.muteErrorNetwork,
          ),
        ),
      );
      return;
    }
    // The list still shows what was muted, so the mute is confirmed here.
    messenger.showSnackBar(
      SnackBar(
        content: Text(switch (kind) {
          MuteKind.account => l10n.mutedAccount(_who),
          MuteKind.thread => l10n.mutedThread,
        }),
        // The settings of the account can undo it later, too.
        persist: false,
        action: SnackBarAction(
          label: l10n.undo,
          onPressed: () => unawaited(_unmute(messenger, l10n, payload, kind)),
        ),
      ),
    );
  }

  Future<void> _unmute(
    ScaffoldMessengerState messenger,
    AppLocalizations l10n,
    Payload payload,
    MuteKind kind,
  ) async {
    try {
      await widget.accounts.unmute(payload, kind);
    } on Exception {
      messenger.showSnackBar(SnackBar(content: Text(l10n.unmuteFailed)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final accounts = widget.accounts;
    final payload = _payload;
    final text = describe(payload, l10n, accountLabel: accounts.label);
    final body = text.body;
    final link = payload.link;
    final mutes = mutesOffered(payload);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    // With one account, it goes without saying.
    final account = accounts.keys.length > 1 ? text.subtitle : null;
    final tile = ListTile(
      leading: PersonAvatar(
        name: payload.name,
        picture: payload.picture,
        icon: _iconOf(payload.type),
      ),
      title: Text(text.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: body == null && account == null
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (body != null)
                  Text(body, maxLines: 2, overflow: TextOverflow.ellipsis),
                if (account != null)
                  Text(
                    account,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: muted,
                  ),
              ],
            ),
      trailing: Text(_timeOf(context, payload.at), style: muted),
      onTap: link == null ? null : () => unawaited(openEventLink(link)),
      onLongPress: mutes.isEmpty ? null : () => unawaited(_menu(mutes)),
    );
    if (mutes.isEmpty) return tile;
    return GestureDetector(
      onSecondaryTapUp: (details) {
        _pressedAt = details.globalPosition;
        unawaited(_menu(mutes));
      },
      child: Listener(
        onPointerDown: (event) => _pressedAt = event.position,
        child: tile,
      ),
    );
  }
}

IconData _iconOf(PayloadType type) => switch (type) {
  PayloadType.reply => Icons.reply,
  PayloadType.mention => Icons.alternate_email,
  PayloadType.reaction => Icons.favorite_border,
  PayloadType.repost => Icons.repeat,
  PayloadType.zap => Icons.bolt,
  PayloadType.dm => Icons.mail_outline,
  _ => Icons.notifications_none,
};

/// The time today, the day and time within the week.
String _timeOf(BuildContext context, DateTime at) {
  final locale = Localizations.localeOf(context).toLanguageTag();
  final local = at.toLocal();
  final now = DateTime.now();
  final today = DateUtils.isSameDay(local, now);
  return (today ? DateFormat.Hm(locale) : DateFormat.E(locale).add_Hm()).format(
    local,
  );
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
                      onPressed: () => scanToPair(context, accounts),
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
