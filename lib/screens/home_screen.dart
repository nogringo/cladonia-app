import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../accounts/accounts_controller.dart';
import '../admin/admin_controller.dart';
import '../admin/admin_screen.dart';
import '../delivery/relay_lists_controller.dart';
import '../delivery/channel_controller.dart';
import '../delivery/delivery_controller.dart';
import '../delivery/notification_actions.dart';
import '../delivery/notifier.dart';
import '../delivery/notification_text.dart';
import '../desktop/desktop_shell.dart';
import '../history/history_controller.dart';
import '../history/history_item.dart';
import '../history/list_days.dart';
import '../history/seen_mark.dart';
import '../joining/joining_controller.dart';
import '../joining/joining_screen.dart';
import '../l10n/generated/app_localizations.dart';
import '../messages/moderation.dart';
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
import 'delivery_warnings.dart';
import 'relay_lists_cards.dart';
import 'emoji_text.dart';
import 'settings_screen.dart';
import 'when.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.accounts,
    required this.delivery,
    required this.channels,
    required this.history,
    required this.seen,
    required this.joining,
    required this.admin,
    required this.lists,
    required this.opener,
    required this.moderation,
    required this.pictures,
    required this.language,
    this.loginItem,
  });

  final AccountsController accounts;
  final DeliveryController delivery;
  final ChannelController channels;
  final HistoryController history;
  final SeenMark seen;
  final JoiningController joining;
  final AdminController admin;
  final RelayListsController lists;
  final EventOpener opener;
  final Moderation moderation;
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
                _AccountsButton(
                  accounts: accounts,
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
                  icon: const Icon(Icons.settings_outlined),
                  tooltip: l10n.settingsTitle,
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => SettingsScreen(
                        delivery: delivery,
                        channels: channels,
                        loginItem: loginItem,
                        opener: opener,
                        pictures: pictures,
                        language: language,
                        accounts: accounts,
                        lists: lists,
                        admin: admin,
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
              seen: seen,
              joining: joining,
              admin: admin,
              lists: lists,
              opener: opener,
              moderation: moderation,
            ),
          },
        );
      },
    );
  }
}

/// The accounts' own pictures, so that it is clear whose notifications these
/// are.
class _AccountsButton extends StatelessWidget {
  const _AccountsButton({required this.accounts, required this.onPressed});

  final AccountsController accounts;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;
    final keys = accounts.keys;
    Widget face(String key, {required double radius}) {
      final profile = accounts.profileOf(key);
      return PersonAvatar(
        name: profile?.name,
        picture: profile?.picture,
        radius: radius,
      );
    }

    Widget ringed(String key) => Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(color: surface, shape: BoxShape.circle),
      child: face(key, radius: 12),
    );
    return IconButton(
      tooltip: AppLocalizations.of(context).accountsTitle,
      onPressed: onPressed,
      icon: keys.length == 1
          ? face(keys.first, radius: 14)
          : SizedBox(
              width: 46,
              height: 28,
              child: Stack(
                children: [
                  PositionedDirectional(start: 0, child: ringed(keys[1])),
                  PositionedDirectional(end: 0, child: ringed(keys[0])),
                ],
              ),
            ),
    );
  }
}

class _Notifications extends StatefulWidget {
  const _Notifications({
    required this.accounts,
    required this.channels,
    required this.history,
    required this.seen,
    required this.joining,
    required this.admin,
    required this.lists,
    required this.opener,
    required this.moderation,
  });

  final AccountsController accounts;
  final ChannelController channels;
  final HistoryController history;
  final SeenMark seen;
  final JoiningController joining;
  final AdminController admin;
  final RelayListsController lists;
  final EventOpener opener;
  final Moderation moderation;

  @override
  State<_Notifications> createState() => _NotificationsState();
}

class _NotificationsState extends State<_Notifications> {
  /// The account whose notifications show, all of them while null.
  String? _account;

  /// The rows whose events are listed one by one.
  final _open = <String>{};

  @override
  Widget build(BuildContext context) {
    final history = widget.history;
    final joining = widget.joining;
    return ListenableBuilder(
      listenable: Listenable.merge([
        history,
        widget.opener,
        joining,
        widget.seen,
      ]),
      builder: (context, _) {
        final keys = widget.accounts.keys;
        final account = keys.contains(_account) ? _account : null;
        final items = history.items;
        final shown = account == null
            ? items
            : [
                for (final item in items)
                  if (item.payload.keys.contains(account)) item,
              ];
        final showAccount = keys.length > 1 && account == null;
        return RefreshIndicator(
          onRefresh: history.refresh,
          child: ListView(
            padding: EdgeInsets.only(
              top: 8,
              bottom: 8 + MediaQuery.paddingOf(context).bottom,
            ),
            children: [
              DeliveryWarnings(channels: widget.channels),
              JoiningCards(joining: joining, accounts: widget.accounts),
              RelayListsCards(lists: widget.lists, accounts: widget.accounts),
              AdminCard(
                admin: widget.admin,
                accounts: widget.accounts,
                opener: widget.opener,
              ),
              if (keys.length > 1)
                _AccountFilter(
                  accounts: widget.accounts,
                  selected: account,
                  onSelected: (key) => setState(() => _account = key),
                ),
              if (shown.isEmpty && !joining.allOutsiders)
                switch ((items.isEmpty, history.status)) {
                  (true, HistoryStatus.loading) => const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  (true, HistoryStatus.failed) => _HistoryMessage.failed(
                    history,
                  ),
                  // An account filter may leave nothing of the pages read.
                  (false, _) when history.hasMore => const SizedBox.shrink(),
                  _ => const _HistoryMessage.empty(),
                },
              for (final day in daysOf(shown)) ...[
                _DayHeader(key: ValueKey('day ${day.date}'), date: day.date),
                for (final row in day.rows)
                  ..._rowOf(row, showAccount: showAccount),
              ],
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

  List<Widget> _rowOf(ListRow row, {required bool showAccount}) {
    Widget tile(HistoryItem item, {bool indented = false}) => _NotificationTile(
      key: ValueKey(item.eventId),
      item: item,
      accounts: widget.accounts,
      history: widget.history,
      opener: widget.opener,
      moderation: widget.moderation,
      isNew: widget.seen.isNew(item.payload.at),
      showAccount: showAccount && !indented,
      indented: indented,
    );
    if (row.items.length == 1) return [tile(row.newest)];
    final open = _open.contains(row.key);
    return [
      _GroupTile(
        key: ValueKey('row ${row.key}'),
        items: row.items,
        accounts: widget.accounts,
        isNew: widget.seen.isNew(row.newest.payload.at),
        showAccount: showAccount,
        open: open,
        onToggle: () =>
            setState(() => open ? _open.remove(row.key) : _open.add(row.key)),
      ),
      if (open)
        for (final item in row.items) tile(item, indented: true),
    ];
  }
}

class _AccountFilter extends StatelessWidget {
  const _AccountFilter({
    required this.accounts,
    required this.selected,
    required this.onSelected,
  });

  final AccountsController accounts;
  final String? selected;
  final ValueChanged<String?> onSelected;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      child: Row(
        spacing: 8,
        children: [
          ChoiceChip(
            label: Text(AppLocalizations.of(context).allAccounts),
            selected: selected == null,
            showCheckmark: false,
            onSelected: (_) => onSelected(null),
          ),
          for (final key in accounts.keys)
            ChoiceChip(
              avatar: PersonAvatar(
                name: accounts.profileOf(key)?.name,
                picture: accounts.profileOf(key)?.picture,
                radius: 12,
              ),
              label: Text(accounts.label(key)),
              selected: selected == key,
              showCheckmark: false,
              onSelected: (_) => onSelected(key),
            ),
        ],
      ),
    );
  }
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({super.key, required this.date});

  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Semantics(
        header: true,
        child: Text(
          formatDay(context, date),
          style: theme.textTheme.titleSmall?.copyWith(
            color: theme.colorScheme.primary,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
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

/// What a row offers on a long press, or a right click: mutes, the deletion
/// of a private message, and taking a reply or a mention out of the inbox.
mixin _RowMenu<T extends StatefulWidget> on State<T> {
  /// Where the menu opens: at the finger or the pointer, or in the middle
  /// when a screen reader asks for it.
  Offset? _pressedAt;

  AccountsController get _accounts;

  /// Set where a row can be deleted or removed.
  Moderation? get _moderation => null;
  HistoryController? get _history => null;

  Future<void> _menu(Payload payload, List<NotificationAction> actions) async {
    final l10n = AppLocalizations.of(context);
    final box = context.findRenderObject()! as RenderBox;
    final overlay =
        Overlay.of(context).context.findRenderObject()! as RenderBox;
    final at = _pressedAt ?? box.localToGlobal(box.size.center(Offset.zero));
    final action = await showMenu<NotificationAction>(
      context: context,
      position: RelativeRect.fromRect(
        at & Size.zero,
        Offset.zero & overlay.size,
      ),
      items: [
        for (final action in actions)
          PopupMenuItem(
            value: action,
            child: Text(switch (action) {
              NotificationAction.muteAccount => l10n.muteAccountMenu(
                _whoOf(payload),
              ),
              NotificationAction.muteThread => l10n.muteThreadMenu,
              NotificationAction.delete => l10n.deleteMessageMenu,
              NotificationAction.remove => l10n.removeMenu,
              NotificationAction.reportSpam => l10n.reportSpamMenu,
            }),
          ),
      ],
    );
    if (action == null || !mounted) return;
    switch (action) {
      case NotificationAction.muteAccount || NotificationAction.muteThread:
        await _mute(payload, action.muteKind!);
      case NotificationAction.delete:
        await _delete(payload);
      case NotificationAction.remove:
        await _remove(payload);
      case NotificationAction.reportSpam:
        await _reportSpam(payload);
    }
  }

  Future<bool> _confirm({
    required String title,
    required String body,
    required String confirm,
  }) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(AppLocalizations.of(context).cancel),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(confirm),
            ),
          ],
        ),
      ) ==
      true;

  Future<void> _delete(Payload payload) async {
    final moderation = _moderation;
    final history = _history;
    final id = payload.id;
    if (moderation == null || id == null) return;
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await _confirm(
      title: l10n.deleteMessageTitle,
      body: l10n.deleteMessageBody,
      confirm: l10n.deleteMessageConfirm,
    );
    if (!confirmed) return;
    try {
      await moderation.delete(payload);
    } on Exception catch (error) {
      messenger.showSnackBar(
        SnackBar(content: Text(deleteFailure(error, l10n))),
      );
      return;
    }
    history?.hide(id);
    _offerUndo(messenger, l10n, payload, moderation, history);
  }

  /// Without a confirmation: the trash keeps it, and the undo brings it back.
  Future<void> _remove(Payload payload) async {
    final moderation = _moderation;
    final history = _history;
    final id = payload.id;
    if (moderation == null || id == null) return;
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await moderation.remove(payload);
    } on Exception catch (error) {
      messenger.showSnackBar(
        SnackBar(content: Text(inboxFailure(error, l10n))),
      );
      return;
    }
    history?.hide(id);
    _offerUndo(messenger, l10n, payload, moderation, history);
  }

  Future<void> _reportSpam(Payload payload) async {
    final moderation = _moderation;
    final id = payload.id;
    if (moderation == null || id == null) return;
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await _confirm(
      title: l10n.reportSpamTitle,
      body: l10n.reportSpamBody(_whoOf(payload)),
      confirm: l10n.reportSpamConfirm,
    );
    if (!confirmed) return;
    try {
      await moderation.reportSpam(payload);
    } on Exception catch (error) {
      messenger.showSnackBar(
        SnackBar(content: Text(inboxFailure(error, l10n))),
      );
      return;
    }
    _history?.hide(id);
  }

  /// The row is gone by the time the undo is pressed, so nothing of it is
  /// needed then.
  void _offerUndo(
    ScaffoldMessengerState messenger,
    AppLocalizations l10n,
    Payload payload,
    Moderation moderation,
    HistoryController? history,
  ) {
    messenger.showSnackBar(
      SnackBar(
        content: Text(l10n.movedToTrash),
        persist: false,
        action: SnackBarAction(
          label: l10n.undo,
          onPressed: () => unawaited(
            _restore(messenger, l10n, payload, moderation, history),
          ),
        ),
      ),
    );
  }

  Future<void> _mute(Payload payload, MuteKind kind) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _accounts.mute(payload, kind);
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
          MuteKind.account => l10n.mutedAccount(_whoOf(payload)),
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
      await _accounts.unmute(payload, kind);
    } on Exception {
      messenger.showSnackBar(SnackBar(content: Text(l10n.unmuteFailed)));
    }
  }

  Widget _withMenu(
    ListTile tile,
    Payload payload,
    List<NotificationAction> actions,
  ) {
    if (actions.isEmpty) return tile;
    return GestureDetector(
      onSecondaryTapUp: (details) {
        _pressedAt = details.globalPosition;
        unawaited(_menu(payload, actions));
      },
      child: Listener(
        onPointerDown: (event) => _pressedAt = event.position,
        child: tile,
      ),
    );
  }
}

Future<void> _restore(
  ScaffoldMessengerState messenger,
  AppLocalizations l10n,
  Payload payload,
  Moderation moderation,
  HistoryController? history,
) async {
  try {
    await moderation.restore(payload);
  } on Exception catch (error) {
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          error is ApiException && error.statusCode == 409
              ? l10n.restoreErrorFull
              : l10n.restoreFailed,
        ),
      ),
    );
    return;
  }
  history?.unhide(payload.id!);
}

String _whoOf(Payload payload) {
  final author = payload.author;
  return payload.name ?? (author == null ? '' : shortNpub(author));
}

class _NotificationTile extends StatefulWidget {
  const _NotificationTile({
    super.key,
    required this.item,
    required this.accounts,
    required this.history,
    required this.opener,
    required this.moderation,
    required this.isNew,
    required this.showAccount,
    this.indented = false,
  });

  final HistoryItem item;
  final AccountsController accounts;
  final HistoryController history;
  final EventOpener opener;
  final Moderation moderation;

  /// Arrived since the user last left the app.
  final bool isNew;

  /// With several accounts, which of them it concerns.
  final bool showAccount;

  /// Listed under the row that gathers it.
  final bool indented;

  @override
  State<_NotificationTile> createState() => _NotificationTileState();
}

class _NotificationTileState extends State<_NotificationTile> with _RowMenu {
  @override
  AccountsController get _accounts => widget.accounts;

  @override
  Moderation get _moderation => widget.moderation;

  @override
  HistoryController get _history => widget.history;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final payload = widget.item.payload;
    final text = describe(payload, l10n, accountLabel: _accounts.label);
    // A long subject would fill both lines, and emails that share it would
    // look the same.
    final body = switch (payload) {
      Payload(type: PayloadType.mail, :final subject?, :final content?) => [
        _line(subject),
        _line(content),
      ],
      Payload(type: PayloadType.article, :final title?) => [
        _line(title),
        if (articleText(payload) case final text?) _line(text),
      ],
      _ => [
        if (text.body case final body?)
          EmojiText(body, emojis: text.emojis, maxLines: 2),
      ],
    };
    final opener = widget.opener;
    final opens = switch (payload.type) {
      PayloadType.dm || PayloadType.dmReaction => opener.opensMessages,
      PayloadType.mail => true,
      _ => payload.link != null,
    };
    final actions = [
      for (final kind in mutesOffered(payload)) NotificationAction.mute(kind),
      if (canDelete(payload)) NotificationAction.delete,
      if (canRemove(payload)) NotificationAction.remove,
      if (canReportSpam(payload) && _accounts.signsFor(payload))
        NotificationAction.reportSpam,
    ];
    final tile = ListTile(
      contentPadding: widget.indented
          ? const EdgeInsetsDirectional.only(start: 40, end: 24)
          : null,
      leading: _avatarOf(payload),
      title: _TitleRow(title: text.title, at: payload.at, isNew: widget.isNew),
      subtitle: _subtitleOf(
        body,
        widget.showAccount ? _AccountTag(payload.keys, _accounts) : null,
      ),
      onTap: opens ? () => unawaited(opener.open(payload)) : null,
      onLongPress: actions.isEmpty
          ? null
          : () => unawaited(_menu(payload, actions)),
    );
    return _withMenu(tile, payload, actions);
  }
}

/// The reactions, reposts or zaps one note received in a day, listed one by
/// one on a tap.
class _GroupTile extends StatefulWidget {
  const _GroupTile({
    super.key,
    required this.items,
    required this.accounts,
    required this.isNew,
    required this.showAccount,
    required this.open,
    required this.onToggle,
  });

  /// Newest first.
  final List<HistoryItem> items;
  final AccountsController accounts;
  final bool isNew;
  final bool showAccount;
  final bool open;
  final VoidCallback onToggle;

  @override
  State<_GroupTile> createState() => _GroupTileState();
}

class _GroupTileState extends State<_GroupTile> with _RowMenu {
  @override
  AccountsController get _accounts => widget.accounts;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final events = [for (final item in widget.items) item.payload];
    final newest = events.first;
    final text = describeGroup(events, l10n, accountLabel: _accounts.label);
    final actions = [
      for (final kind in mutesOfferedFor(events)) NotificationAction.mute(kind),
    ];
    final tile = ListTile(
      leading: _avatarOf(newest),
      title: _TitleRow(title: text.title, at: newest.at, isNew: widget.isNew),
      // Under the time rather than beside it, so that times line up.
      subtitle: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child:
                _subtitleOf(
                  [
                    if (text.body case final body?)
                      EmojiText(body, emojis: text.emojis, maxLines: 2),
                  ],
                  widget.showAccount
                      ? _AccountTag(newest.keys, _accounts)
                      : null,
                ) ??
                const SizedBox.shrink(),
          ),
          Icon(
            widget.open ? Icons.expand_less : Icons.expand_more,
            semanticLabel: widget.open
                ? l10n.groupHide
                : l10n.groupShow(events.length),
          ),
        ],
      ),
      onTap: widget.onToggle,
      onLongPress: actions.isEmpty
          ? null
          : () => unawaited(_menu(newest, actions)),
    );
    return _withMenu(tile, newest, actions);
  }
}

/// The title, then the time, bold with a dot while it is new.
class _TitleRow extends StatelessWidget {
  const _TitleRow({required this.title, required this.at, required this.isNew});

  final String title;
  final DateTime at;
  final bool isNew;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final bold = isNew ? const TextStyle(fontWeight: FontWeight.w700) : null;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Expanded(
          child: Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: bold,
          ),
        ),
        const SizedBox(width: 12),
        Text.rich(
          TextSpan(
            children: [
              if (isNew)
                WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6),
                    child: Semantics(
                      label: AppLocalizations.of(context).newNotification,
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: scheme.primary,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ),
                ),
              TextSpan(text: formatTime(context, at)),
            ],
          ),
          style: theme.textTheme.bodySmall
              ?.copyWith(
                color: isNew ? scheme.primary : scheme.onSurfaceVariant,
              )
              .merge(bold),
        ),
      ],
    );
  }
}

/// Which of the accounts a notification concerns, set apart from its text.
class _AccountTag extends StatelessWidget {
  const _AccountTag(this.keys, this.accounts);

  final List<String> keys;
  final AccountsController accounts;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(color: theme.colorScheme.outlineVariant),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(3, 2, 8, 2),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final key in keys.take(2))
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 4),
                    child: PersonAvatar(
                      name: accounts.profileOf(key)?.name,
                      picture: accounts.profileOf(key)?.picture,
                      radius: 9,
                    ),
                  ),
                Flexible(
                  child: Text(
                    keys.map(accounts.label).join(', '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Widget? _subtitleOf(List<Widget> body, Widget? account) {
  if (body.isEmpty && account == null) return null;
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [...body, ?account],
  );
}

/// The sender's picture with what they did on its corner, or what it is
/// alone when no one is named.
Widget _avatarOf(Payload payload) {
  final icon = _iconOf(payload.type);
  final named = payload.name != null || payload.author != null;
  return PersonAvatar(
    name: payload.name,
    picture: payload.picture,
    icon: named ? Icons.person : icon,
    badge: named ? TypeBadge(icon) : null,
  );
}

Text _line(String text) =>
    Text(text, maxLines: 1, overflow: TextOverflow.ellipsis);

IconData _iconOf(PayloadType type) => switch (type) {
  PayloadType.reply => Icons.reply,
  PayloadType.mention => Icons.alternate_email,
  PayloadType.reaction || PayloadType.dmReaction => Icons.favorite_border,
  PayloadType.repost => Icons.repeat,
  PayloadType.zap => Icons.bolt,
  PayloadType.dm => Icons.chat_bubble_outline,
  PayloadType.mail => Icons.mail_outline,
  PayloadType.article => Icons.article_outlined,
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
