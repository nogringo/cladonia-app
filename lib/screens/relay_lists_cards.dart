import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../accounts/accounts_controller.dart';
import '../delivery/relay_lists.dart';
import '../delivery/relay_lists_controller.dart';
import '../l10n/generated/app_localizations.dart';
import '../messages/moderation.dart';
import 'notice_card.dart';

/// A card on the home screen for each key whose relay lists do not name the
/// server, so that little reaches it there (app.md, section 4.6).
class RelayListsCards extends StatelessWidget {
  const RelayListsCards({
    super.key,
    required this.lists,
    required this.accounts,
  });

  final RelayListsController lists;
  final AccountsController accounts;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: lists,
      builder: (context, _) => Column(
        children: [
          for (final key in lists.incomplete)
            NoticeCard(
              icon: Icon(Icons.hub_outlined, color: theme.colorScheme.error),
              title: l10n.listsCardTitle(accounts.label(key)),
              body: l10n.listsCardBody,
              action: l10n.listsCardAction,
              onAction: () => unawaited(
                showDialog<void>(
                  context: context,
                  builder: (_) => _AddDialog(lists: lists, pubkey: key),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Shows the lists as they will be, then has them signed and published.
class _AddDialog extends StatefulWidget {
  const _AddDialog({required this.lists, required this.pubkey});

  final RelayListsController lists;
  final String pubkey;

  @override
  State<_AddDialog> createState() => _AddDialogState();
}

class _AddDialogState extends State<_AddDialog> {
  bool _working = false;
  PublishFailure? _failure;

  Future<void> _publish() async {
    setState(() {
      _working = true;
      _failure = null;
    });
    try {
      await widget.lists.add(widget.pubkey);
      if (mounted) Navigator.of(context).pop();
    } on PublishException catch (error) {
      if (mounted) {
        setState(() {
          _working = false;
          _failure = error.failure;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final drafts = widget.lists.of(widget.pubkey);
    return AlertDialog(
      title: Text(l10n.listsDialogTitle),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.listsDialogBody),
            for (final draft in drafts) _Draft(draft: draft),
            if (_failure case final failure?) ...[
              const SizedBox(height: 16),
              Semantics(
                liveRegion: true,
                child: Text(
                  switch (failure) {
                    PublishFailure.noLogin => l10n.listsFailedLogin,
                    PublishFailure.signer => l10n.listsFailedSigner,
                    PublishFailure.relay => l10n.listsFailedRelay,
                  },
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _working ? null : () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        FilledButton(
          onPressed: _working || drafts.isEmpty
              ? null
              : () => unawaited(_publish()),
          child: Text(_working ? l10n.listsWorking : l10n.listsConfirm),
        ),
      ],
    );
  }
}

class _Draft extends StatelessWidget {
  const _Draft({required this.draft});

  final ListDraft draft;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final added = draft.added;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(switch (draft.kind) {
            RelayListKind.relays => l10n.listsRelayList,
            RelayListKind.dm => l10n.listsDmList,
          }, style: theme.textTheme.titleSmall),
          const SizedBox(height: 4),
          for (final relay in listedRelays(draft.list))
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    relay.url,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontFamily: 'Atkinson Hyperlegible Mono',
                    ),
                  ),
                  Text(
                    [
                      if (draft.kind == RelayListKind.relays)
                        switch (relay.marker) {
                          'read' => l10n.listsMarkRead,
                          'write' => l10n.listsMarkWrite,
                          _ => l10n.listsMarkBoth,
                        },
                      if (added.contains(relay.url)) l10n.listsAdded,
                    ].join(', '),
                    style: muted,
                  ),
                ],
              ),
            ),
          if (draft.current == null) ...[
            const SizedBox(height: 8),
            Text(l10n.listsNoneWarning, style: muted),
          ],
        ],
      ),
    );
  }
}
