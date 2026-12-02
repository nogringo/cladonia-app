import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../accounts/accounts_controller.dart';
import '../delivery/channel_controller.dart';
import '../delivery/delivery_controller.dart';
import '../delivery/notification_text.dart';
import '../desktop/mac_shell.dart';
import '../history/history_controller.dart';
import '../history/history_item.dart';
import '../joining/joining_controller.dart';
import '../joining/joining_screen.dart';
import '../l10n/generated/app_localizations.dart';
import '../opening/event_opener.dart';
import '../pairing/add_account.dart';
import '../profiles/profile.dart';
import '../protocol/api.dart';
import '../protocol/models.dart';
import '../protocol/payload.dart';
import '../settings/mutes.dart';
import '../settings/language_setting.dart';
import '../settings/pictures_setting.dart';
import 'accounts_screen.dart';
import 'avatar.dart';
import 'delivery_screen.dart';
import 'delivery_warnings.dart';
import 'settings_screen.dart';
import 'when.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.accounts,
    required this.delivery,
    required this.channels,
    required this.history,
    required this.joining,
    required this.opener,
    required this.pictures,
    required this.language,
    this.loginItem,
  });

  final AccountsController accounts;
  final DeliveryController delivery;
  final ChannelController channels;
  final HistoryController history;
  final JoiningController joining;
  final EventOpener opener;
  final PicturesSetting pictures;
  final LanguageSetting language;

  /// Set on a computer.
  final LoginItemSetting? loginItem;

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
                      builder: (_) => AccountsScreen(
                        accounts: accounts,
                        joining: joining,
                        opener: opener,
                      ),
                    ),
                  ),
                ),
              if (hasKeys)
                IconButton(
                  icon: const Icon(Icons.notifications_active_outlined),
                  tooltip: l10n.deliveryTitle,
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => DeliveryScreen(
                        delivery: delivery,
                        channels: channels,
                        loginItem: loginItem,
                      ),
                    ),
                  ),
                ),
              if (hasKeys)
                IconButton(
                  icon: const Icon(Icons.settings_outlined),
                  tooltip: l10n.settingsTitle,
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => SettingsScreen(
                        opener: opener,
                        pictures: pictures,
                        language: language,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          body: switch ((accounts.loaded, hasKeys)) {
            (false, _) => const SizedBox.shrink(),
            (true, false) => _NoAccount(accounts: accounts),
            (true, true) => _Notifications(
              accounts: accounts,
              channels: channels,
              history: history,
              joining: joining,
              opener: opener,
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
    required this.channels,
    required this.history,
    required this.joining,
    required this.opener,
  });

  final AccountsController accounts;
  final ChannelController channels;
  final HistoryController history;
  final JoiningController joining;
  final EventOpener opener;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([history, opener, joining]),
      builder: (context, _) {
        final items = history.items;
        final warning = DeliveryWarnings(channels: channels);
        return RefreshIndicator(
          onRefresh: history.refresh,
          child: ListView(
            padding: EdgeInsets.only(
              top: 8,
              bottom: 8 + MediaQuery.paddingOf(context).bottom,
            ),
            children: [
              warning,
              JoiningCards(joining: joining, accounts: accounts),
              if (items.isEmpty && !joining.allOutsiders)
                switch (history.status) {
                  HistoryStatus.loading => const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  HistoryStatus.failed => _HistoryMessage.failed(history),
                  HistoryStatus.ready => const _HistoryMessage.empty(),
                },
              for (final item in items)
                _NotificationTile(
                  item: item,
                  accounts: accounts,
                  opener: opener,
                ),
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
  const _NotificationTile({
    required this.item,
    required this.accounts,
    required this.opener,
  });

  final HistoryItem item;
  final AccountsController accounts;
  final EventOpener opener;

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
    // A long subject would fill both lines, and emails that share it would
    // look the same.
    final body = switch (payload) {
      Payload(type: PayloadType.mail, :final subject?, :final content?) => [
        _line(subject),
        _line(content),
      ],
      _ => [
        if (text.body case final body?)
          Text(body, maxLines: 2, overflow: TextOverflow.ellipsis),
      ],
    };
    final opener = widget.opener;
    final opens = switch (payload.type) {
      PayloadType.dm || PayloadType.dmReaction => opener.opensMessages,
      PayloadType.mail => true,
      _ => payload.link != null,
    };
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
      subtitle: body.isEmpty && account == null
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ...body,
                if (account != null)
                  Text(
                    account,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: muted,
                  ),
              ],
            ),
      trailing: Text(formatWhen(context, payload.at), style: muted),
      onTap: opens ? () => unawaited(opener.open(payload)) : null,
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

Text _line(String text) =>
    Text(text, maxLines: 1, overflow: TextOverflow.ellipsis);

IconData _iconOf(PayloadType type) => switch (type) {
  PayloadType.reply => Icons.reply,
  PayloadType.mention => Icons.alternate_email,
  PayloadType.reaction || PayloadType.dmReaction => Icons.favorite_border,
  PayloadType.repost => Icons.repeat,
  PayloadType.zap => Icons.bolt,
  PayloadType.dm || PayloadType.mail => Icons.mail_outline,
  _ => Icons.notifications_none,
};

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
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: theme.colorScheme.tertiary,
                  foregroundColor: theme.colorScheme.onTertiary,
                ),
                icon: const Icon(Icons.login),
                label: Text(l10n.logIn),
                onPressed: () => addAccount(context, accounts),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
