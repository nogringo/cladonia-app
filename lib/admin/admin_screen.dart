import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../accounts/accounts_controller.dart';
import '../l10n/generated/app_localizations.dart';
import '../login/login_errors.dart';
import '../opening/event_opener.dart';
import '../profiles/profile.dart';
import '../protocol/api.dart';
import '../protocol/models.dart';
import '../screens/avatar.dart';
import '../screens/notice_card.dart';
import '../theme.dart';
import 'admin_controller.dart';

/// A card on the home screen while access requests wait for an answer.
class AdminCard extends StatelessWidget {
  const AdminCard({
    super.key,
    required this.admin,
    required this.accounts,
    required this.opener,
  });

  final AdminController admin;
  final AccountsController accounts;
  final EventOpener opener;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: admin,
      builder: (context, _) {
        final key = admin.operator;
        final count = admin.pending;
        if (key == null || count == 0) return const SizedBox.shrink();
        return NoticeCard(
          icon: Icon(
            Icons.how_to_reg_outlined,
            color: Theme.of(context).colorScheme.primary,
          ),
          title: l10n.adminTitle,
          body: l10n.adminCardBody(count),
          action: l10n.adminCardAction,
          onAction: () => Navigator.of(context).push(
            accessRequestsRoute(
              admin: admin,
              accounts: accounts,
              opener: opener,
              pubkey: key,
            ),
          ),
        );
      },
    );
  }
}

Route<void> accessRequestsRoute({
  required AdminController admin,
  required AccountsController accounts,
  required EventOpener opener,
  required String pubkey,
}) => MaterialPageRoute(
  builder: (_) => AdminScreen(
    admin: admin,
    accounts: accounts,
    opener: opener,
    pubkey: pubkey,
  ),
);

/// Where an operator answers access requests, as on the website's
/// administration page.
class AdminScreen extends StatefulWidget {
  const AdminScreen({
    super.key,
    required this.admin,
    required this.accounts,
    required this.opener,
    required this.pubkey,
  });

  final AdminController admin;
  final AccountsController accounts;
  final EventOpener opener;

  /// The operator key whose session answers.
  final String pubkey;

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  Map<String, Profile> _profiles = {};
  final _asked = <String>{};
  bool _loading = true;

  /// The request being answered.
  int? _answering;
  Exception? _failure;

  AdminController get _admin => widget.admin;

  @override
  void initState() {
    super.initState();
    _admin.addListener(_fetchProfiles);
    unawaited(_load());
  }

  @override
  void dispose() {
    _admin.removeListener(_fetchProfiles);
    super.dispose();
  }

  /// What the home card counted may be old: ask again, with the signer if
  /// the session is over.
  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failure = null;
    });
    try {
      await _admin.load(widget.pubkey, interactive: true);
    } on Exception catch (error) {
      if (mounted) setState(() => _failure = error);
    }
    if (mounted) setState(() => _loading = false);
    unawaited(_fetchProfiles());
  }

  Future<void> _fetchProfiles() async {
    final requests = _admin.requests;
    if (requests == null) return;
    final wanted = [
      for (final request in [...requests.pending, ...requests.decided])
        if (_asked.add(request.pubkey)) request.pubkey,
    ];
    if (wanted.isEmpty) return;
    final fetched = await widget.accounts.fetchProfiles(wanted);
    if (mounted && fetched.isNotEmpty) {
      setState(() => _profiles = {..._profiles, ...fetched});
    }
  }

  Future<void> _answer(
    RequestRow request,
    Future<void> Function(String pubkey, RequestRow request) action,
  ) async {
    setState(() {
      _answering = request.id;
      _failure = null;
    });
    try {
      await action(widget.pubkey, request);
    } on Exception catch (error) {
      if (mounted) setState(() => _failure = error);
    }
    if (mounted) setState(() => _answering = null);
  }

  Future<void> _refuse(RequestRow request) async {
    final l10n = AppLocalizations.of(context);
    final days = _admin.againAfterDays;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(
          days == null
              ? l10n.adminRefuseQuestion
              : l10n.adminRefuseQuestionDays(days),
        ),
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
            child: Text(l10n.adminRefuse),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) await _answer(request, _admin.refuse);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.adminTitle)),
      body: ListenableBuilder(
        listenable: _admin,
        builder: (context, _) {
          final requests = _admin.requests;
          if (requests == null) {
            return _loading
                ? const Center(child: CircularProgressIndicator())
                : _LoadFailed(
                    error: _failure == null ? null : _describe(l10n, _failure!),
                    onRetry: _load,
                  );
          }
          return RefreshIndicator(
            onRefresh: _load,
            child: _content(context, requests),
          );
        },
      ),
    );
  }

  Widget _content(BuildContext context, OperatorRequests requests) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final date = DateFormat.yMMMMd(
      Localizations.localeOf(context).toLanguageTag(),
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
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            16,
            8,
            16,
            16 + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            Text(
              l10n.adminLede,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (_failure case final failure?) ...[
              const SizedBox(height: 12),
              Semantics(
                liveRegion: true,
                child: Text(
                  _describe(l10n, failure),
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            ],
            const SizedBox(height: 8),
            if (requests.pending.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(l10n.adminNone),
              ),
            for (final request in requests.pending)
              _PendingRequest(
                key: ValueKey(request.id),
                request: request,
                profile: _profiles[request.pubkey],
                sent: date.format(request.createdAt.toLocal()),
                working: _answering == request.id,
                onProfile: () =>
                    unawaited(widget.opener.openProfile(request.pubkey)),
                onAccept: _answering == null
                    ? () => _answer(request, _admin.accept)
                    : null,
                onRefuse: _answering == null ? () => _refuse(request) : null,
              ),
            if (requests.decided.isNotEmpty) ...[
              heading(l10n.adminHistory),
              for (final request in requests.decided)
                _DecidedRequest(
                  key: ValueKey(request.id),
                  request: request,
                  profile: _profiles[request.pubkey],
                  outcome: _outcome(
                    l10n,
                    request,
                    date.format(
                      (request.decidedAt ?? request.createdAt).toLocal(),
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

String _outcome(AppLocalizations l10n, RequestRow request, String on) =>
    switch (request.state) {
      RequestState.accepted => l10n.adminAcceptedOn(on),
      RequestState.refused => l10n.adminRefusedOn(on),
      RequestState.withdrawn => l10n.adminWithdrawnOn(on),
      _ => l10n.adminSupersededOn(on),
    };

String _describe(AppLocalizations l10n, Exception error) => switch (error) {
  _ when isUnreachable(error) => l10n.pairErrorNetwork,
  ApiException(statusCode: 404) => l10n.adminGone,
  ApiException(statusCode: 401) => describeLoginError(l10n, error),
  ApiException(:final message) => l10n.joinError(message),
  _ => describeLoginError(l10n, error),
};

class _Person extends StatelessWidget {
  const _Person({
    required this.pubkey,
    required this.profile,
    required this.subtitle,
    this.trailing,
  });

  final String pubkey;
  final Profile? profile;
  final Widget subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final name = profile?.name;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: PersonAvatar(name: name, picture: profile?.picture),
      title: Text(
        name ?? shortNpub(pubkey),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: name == null ? const TextStyle(fontFamily: mono) : null,
      ),
      subtitle: subtitle,
      trailing: trailing,
    );
  }
}

class _PendingRequest extends StatelessWidget {
  const _PendingRequest({
    super.key,
    required this.request,
    required this.profile,
    required this.sent,
    required this.working,
    required this.onProfile,
    required this.onAccept,
    required this.onRefuse,
  });

  final RequestRow request;
  final Profile? profile;
  final String sent;
  final bool working;
  final VoidCallback onProfile;
  final VoidCallback? onAccept;
  final VoidCallback? onRefuse;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Person(
            pubkey: request.pubkey,
            profile: profile,
            subtitle: Text(l10n.adminSent(sent)),
            trailing: IconButton(
              icon: const Icon(Icons.open_in_new),
              tooltip: l10n.adminProfile,
              onPressed: onProfile,
            ),
          ),
          Card.outlined(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: SelectableText(request.message),
            ),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Wrap(
              spacing: 8,
              children: [
                TextButton(onPressed: onRefuse, child: Text(l10n.adminRefuse)),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: theme.colorScheme.tertiary,
                    foregroundColor: theme.colorScheme.onTertiary,
                  ),
                  onPressed: onAccept,
                  child: Text(working ? l10n.adminWorking : l10n.adminAccept),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DecidedRequest extends StatelessWidget {
  const _DecidedRequest({
    super.key,
    required this.request,
    required this.profile,
    required this.outcome,
  });

  final RequestRow request;
  final Profile? profile;
  final String outcome;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _Person(
      pubkey: request.pubkey,
      profile: profile,
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(outcome),
          Text(
            request.message,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _LoadFailed extends StatelessWidget {
  const _LoadFailed({required this.error, required this.onRetry});

  final String? error;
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
            Text(l10n.adminLoadFailed, textAlign: TextAlign.center),
            if (error case final error?) ...[
              const SizedBox(height: 8),
              Text(error, textAlign: TextAlign.center),
            ],
            const SizedBox(height: 12),
            OutlinedButton(onPressed: onRetry, child: Text(l10n.retry)),
          ],
        ),
      ),
    );
  }
}
