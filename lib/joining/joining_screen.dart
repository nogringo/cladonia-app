import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../accounts/accounts_controller.dart';
import '../l10n/generated/app_localizations.dart';
import '../login/login_errors.dart';
import '../profiles/profile.dart';
import '../protocol/api.dart';
import '../protocol/models.dart';
import '../screens/avatar.dart';
import '../screens/notice_card.dart';
import '../screens/when.dart';
import '../theme.dart';
import 'joining_controller.dart';

/// A card on the home screen for each key without an account.
class JoiningCards extends StatelessWidget {
  const JoiningCards({
    super.key,
    required this.joining,
    required this.accounts,
  });

  final JoiningController joining;
  final AccountsController accounts;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: joining,
      builder: (context, _) => Column(
        children: [
          for (final key in joining.outsiders)
            if (_status(l10n, joining.of(key)!) case (
              :final body,
              :final action,
            ))
              NoticeCard(
                icon: Icon(
                  Icons.person_add_outlined,
                  color: theme.colorScheme.primary,
                ),
                title: l10n.joinCardTitle(accounts.label(key)),
                body: body,
                action: action,
                onAction: () => openJoining(context, joining, accounts, key),
              ),
        ],
      ),
    );
  }

  static ({String body, String action}) _status(
    AppLocalizations l10n,
    Membership membership,
  ) {
    if (membership.invitations.isNotEmpty) {
      return (
        body: l10n.joinCardInvited(membership.invitations.length),
        action: l10n.joinCardAction,
      );
    }
    final request = membership.request;
    return switch (request?.state) {
      RequestState.pending => (
        body: l10n.joinCardPending,
        action: l10n.joinCardAction,
      ),
      RequestState.refused when !request!.allowsAnother(DateTime.now()) => (
        body: l10n.joinCardRefused,
        action: l10n.joinCardAction,
      ),
      _ => (body: l10n.joinCardNone, action: l10n.joinCardRequest),
    };
  }
}

Future<void> openJoining(
  BuildContext context,
  JoiningController joining,
  AccountsController accounts,
  String pubkey,
) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) =>
        JoiningScreen(joining: joining, accounts: accounts, pubkey: pubkey),
  ),
);

/// Where a key without an account accepts an invitation or asks for one.
class JoiningScreen extends StatefulWidget {
  const JoiningScreen({
    super.key,
    required this.joining,
    required this.accounts,
    required this.pubkey,
  });

  final JoiningController joining;
  final AccountsController accounts;
  final String pubkey;

  @override
  State<JoiningScreen> createState() => _JoiningScreenState();
}

class _JoiningScreenState extends State<JoiningScreen> {
  final _message = TextEditingController();
  Map<String, Profile> _sponsors = {};
  bool _loading = true;
  bool _busy = false;
  String? _messageError;
  String? _error;

  JoiningController get _joining => widget.joining;

  @override
  void initState() {
    super.initState();
    _joining.addListener(_fetchSponsors);
    unawaited(_load());
  }

  @override
  void dispose() {
    _joining.removeListener(_fetchSponsors);
    _message.dispose();
    super.dispose();
  }

  /// What the home card showed may be old: ask again, with the signer if
  /// the session is over.
  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      await _joining.refresh(widget.pubkey, interactive: true);
    } on Exception {
      // What was known still shows, or the failure below.
    }
    if (mounted) setState(() => _loading = false);
    unawaited(_fetchSponsors());
  }

  Future<void> _fetchSponsors() async {
    final wanted = [
      for (final invitation
          in _joining.of(widget.pubkey)?.invitations ?? const <Invitation>[])
        if (!_sponsors.containsKey(invitation.sponsor)) invitation.sponsor,
    ];
    if (wanted.isEmpty) return;
    final fetched = await widget.accounts.fetchProfiles(wanted);
    if (mounted && fetched.isNotEmpty) {
      setState(() => _sponsors = {..._sponsors, ...fetched});
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    final l10n = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on Exception catch (error) {
      if (mounted) setState(() => _error = _describe(l10n, error));
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _send() async {
    final message = _message.text.trim();
    if (message.isEmpty) {
      setState(
        () => _messageError = AppLocalizations.of(context).joinRequestEmpty,
      );
      return;
    }
    await _run(() async {
      await _joining.sendRequest(widget.pubkey, message);
      _message.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.joinTitle)),
      body: ListenableBuilder(
        listenable: Listenable.merge([_joining, widget.accounts]),
        builder: (context, _) {
          final membership = _joining.of(widget.pubkey);
          if (membership == null) {
            return _loading
                ? const Center(child: CircularProgressIndicator())
                : _LoadFailed(onRetry: _load);
          }
          if (membership.member) return const _Welcome();
          return _content(context, membership);
        },
      ),
    );
  }

  Widget _content(BuildContext context, Membership membership) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 8),
      child: Semantics(
        header: true,
        child: Text(text, style: theme.textTheme.titleMedium),
      ),
    );
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            16,
            8,
            16,
            16 + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            _Key(accounts: widget.accounts, pubkey: widget.pubkey),
            const SizedBox(height: 12),
            Text(l10n.joinIntro, style: theme.textTheme.bodyLarge),
            if (membership.invitations.isNotEmpty) ...[
              heading(l10n.joinInvitations),
              Text(l10n.joinInvitationExplain, style: muted),
              for (final invitation in membership.invitations)
                _InvitationTile(
                  invitation: invitation,
                  sponsor: _sponsors[invitation.sponsor],
                  onAccept: _busy
                      ? null
                      : () => _run(
                          () => _joining.accept(widget.pubkey, invitation),
                        ),
                  onDecline: _busy
                      ? null
                      : () => _run(
                          () => _joining.decline(widget.pubkey, invitation),
                        ),
                ),
            ],
            heading(l10n.joinRequestTitle),
            ..._request(context, membership.request),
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
    );
  }

  List<Widget> _request(BuildContext context, AccessRequest? request) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final date = DateFormat.yMMMMd(
      Localizations.localeOf(context).toLanguageTag(),
    );
    if (request?.state == RequestState.pending) {
      return [
        Text(
          l10n.joinRequestPending(date.format(request!.createdAt.toLocal())),
        ),
        const SizedBox(height: 8),
        Card.outlined(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Text(request.message),
          ),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: OutlinedButton(
            onPressed: _busy
                ? null
                : () => _run(() => _joining.withdrawRequest(widget.pubkey)),
            child: Text(l10n.joinRequestWithdraw),
          ),
        ),
      ];
    }
    return [
      if (request case AccessRequest(
        state: RequestState.refused,
        :final againFrom?,
      )) ...[
        Text(
          l10n.joinRequestRefused(
            date.format((request.decidedAt ?? request.createdAt).toLocal()),
            date.format(againFrom.toLocal()),
          ),
        ),
        const SizedBox(height: 12),
      ],
      if (request == null || request.allowsAnother(DateTime.now())) ...[
        Text(
          l10n.joinRequestLede,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _message,
          enabled: !_busy,
          minLines: 3,
          maxLines: 6,
          maxLength: 500,
          decoration: InputDecoration(
            labelText: l10n.joinRequestLabel,
            errorText: _messageError,
            border: const OutlineInputBorder(),
          ),
          onChanged: (_) {
            if (_messageError != null) setState(() => _messageError = null);
          },
        ),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: theme.colorScheme.tertiary,
              foregroundColor: theme.colorScheme.onTertiary,
            ),
            onPressed: _busy ? null : _send,
            child: Text(l10n.joinRequestSend),
          ),
        ),
      ],
    ];
  }
}

String _describe(AppLocalizations l10n, Exception error) => switch (error) {
  _ when isUnreachable(error) => l10n.pairErrorNetwork,
  ApiException(:final message) => l10n.joinError(message),
  _ => describeLoginError(l10n, error),
};

class _Key extends StatelessWidget {
  const _Key({required this.accounts, required this.pubkey});

  final AccountsController accounts;
  final String pubkey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final profile = accounts.profileOf(pubkey);
    final name = profile?.name;
    return Row(
      children: [
        PersonAvatar(name: name, picture: profile?.picture),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (name != null)
                Text(
                  name,
                  style: theme.textTheme.titleMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              Text(
                shortNpub(pubkey),
                style: theme.textTheme.bodySmall?.copyWith(
                  fontFamily: mono,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _InvitationTile extends StatelessWidget {
  const _InvitationTile({
    required this.invitation,
    required this.sponsor,
    required this.onAccept,
    required this.onDecline,
  });

  final Invitation invitation;
  final Profile? sponsor;
  final VoidCallback? onAccept;
  final VoidCallback? onDecline;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final name = sponsor?.name ?? shortNpub(invitation.sponsor);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: PersonAvatar(name: sponsor?.name, picture: sponsor?.picture),
          title: Text(l10n.joinInvitedBy(name)),
          subtitle: Text(formatWhen(context, invitation.createdAt)),
        ),
        Wrap(
          spacing: 8,
          children: [
            TextButton(onPressed: onDecline, child: Text(l10n.joinDecline)),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: theme.colorScheme.tertiary,
                foregroundColor: theme.colorScheme.onTertiary,
              ),
              onPressed: onAccept,
              child: Text(l10n.joinAccept),
            ),
          ],
        ),
      ],
    );
  }
}

class _Welcome extends StatelessWidget {
  const _Welcome();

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
              Icon(
                Icons.check_circle_outline,
                size: 48,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(height: 16),
              Semantics(
                header: true,
                liveRegion: true,
                child: Text(
                  l10n.notifyWelcome,
                  style: theme.textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: 8),
              Text(l10n.notifyWelcomeBody, textAlign: TextAlign.center),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(l10n.close),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LoadFailed extends StatelessWidget {
  const _LoadFailed({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.joinLoadFailed, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: onRetry, child: Text(l10n.retry)),
          ],
        ),
      ),
    );
  }
}
