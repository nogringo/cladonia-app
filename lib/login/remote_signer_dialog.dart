import 'dart:async';

import 'package:dostr_nip46/dostr_nip46.dart';
import 'package:dostr_signer/dostr_signer.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pretty_qr_code/pretty_qr_code.dart';
import 'package:url_launcher/url_launcher.dart';

import '../accounts/accounts_controller.dart';
import '../l10n/generated/app_localizations.dart';
import 'login_errors.dart';
import 'signers.dart';

/// Logs in through a NIP-46 remote signer: one that scans or opens a
/// `nostrconnect://` code, or one whose `bunker://` address is pasted.
/// Returns true once paired.
Future<bool> showRemoteSignerLogin(
  BuildContext context,
  AccountsController accounts, {
  required bool canOpenSigner,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (_) =>
          _RemoteSignerDialog(accounts: accounts, canOpenSigner: canOpenSigner),
    ) ??
    false;

enum _Code { waiting, expired, used }

class _RemoteSignerDialog extends StatefulWidget {
  const _RemoteSignerDialog({
    required this.accounts,
    required this.canOpenSigner,
  });

  final AccountsController accounts;

  /// Offers to hand the code to a signer app on this device.
  final bool canOpenSigner;

  @override
  State<_RemoteSignerDialog> createState() => _RemoteSignerDialogState();
}

class _RemoteSignerDialogState extends State<_RemoteSignerDialog> {
  final _bunker = TextEditingController();
  final _scroll = ScrollController();
  final _bunkerFocus = FocusNode();
  late NostrConnect _invitation;
  var _code = _Code.waiting;
  bool _copied = false;
  bool _bunkerOpen = false;
  bool _working = false;
  String? _approval;
  String? _bunkerError;
  String? _error;

  Signers get _signers => widget.accounts.signers;

  @override
  void initState() {
    super.initState();
    _invitation = _signers.nostrConnect();
    unawaited(_await(_invitation));
  }

  @override
  void dispose() {
    _bunker.dispose();
    _scroll.dispose();
    _bunkerFocus.dispose();
    super.dispose();
  }

  /// Makes a change that shows something at the bottom of the content, and
  /// scrolls to it: in a short window the content scrolls, and macOS hides
  /// the scrollbar.
  void _updateEnd(VoidCallback change, {VoidCallback? then}) {
    setState(change);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (_scroll.hasClients) {
        await _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
      if (mounted) then?.call();
    });
  }

  void _newCode() {
    final invitation = _signers.nostrConnect();
    setState(() {
      _invitation = invitation;
      _code = _Code.waiting;
      _copied = false;
      _approval = null;
      _error = null;
    });
    unawaited(_await(invitation));
  }

  bool _current(NostrConnect invitation) =>
      mounted && invitation == _invitation && !_working;

  Future<void> _await(NostrConnect invitation) async {
    final SignerLogin login;
    try {
      login = await _signers.acceptedNostrConnect(
        invitation,
        onApproval: _onApproval,
      );
    } on SignerRequestException {
      if (_current(invitation)) setState(() => _code = _Code.expired);
      return;
    }
    if (!_current(invitation)) {
      unawaited(login.signer.dispose());
      return;
    }
    setState(() => _code = _Code.used);
    await _logIn(login);
  }

  Future<void> _connectBunker() async {
    final l10n = AppLocalizations.of(context);
    final text = _bunker.text.trim();
    if (Uri.tryParse(text)?.scheme != 'bunker') {
      _updateEnd(() => _bunkerError = l10n.loginNotBunker);
      return;
    }
    setState(() {
      _working = true;
      _approval = null;
      _bunkerError = null;
      _error = null;
    });
    final SignerLogin login;
    try {
      login = await _signers.bunker(text, onApproval: _onApproval);
    } on ArgumentError {
      if (mounted) {
        _updateEnd(() {
          _working = false;
          _bunkerError = l10n.loginNotBunker;
        });
      }
      return;
    } on Exception catch (error) {
      if (mounted) {
        _updateEnd(() {
          _working = false;
          _error = describeLoginError(l10n, error);
        });
      }
      return;
    }
    if (!mounted) {
      unawaited(login.signer.dispose());
      return;
    }
    await _logIn(login);
  }

  Future<void> _logIn(SignerLogin login) async {
    final l10n = AppLocalizations.of(context);
    _updateEnd(() {
      _working = true;
      _error = null;
    });
    try {
      await widget.accounts.logIn(login);
      if (mounted) Navigator.of(context).pop(true);
    } on Exception catch (error) {
      if (!mounted) return;
      _updateEnd(() {
        _working = false;
        _approval = null;
        _error = describeLoginError(l10n, error);
      });
    }
  }

  void _onApproval(String url) {
    if (mounted) _updateEnd(() => _approval = url);
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _invitation.nostrConnectURL));
    if (mounted) setState(() => _copied = true);
  }

  Future<void> _openSignerApp() => launchUrl(
    Uri.parse(_invitation.nostrConnectURL),
    mode: LaunchMode.externalApplication,
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return AlertDialog(
      title: Text(l10n.loginRemote),
      // The sides go inside the scroll view, whose clip would cut a _Flush button.
      contentPadding: const EdgeInsets.only(top: 16, bottom: 24),
      content: SingleChildScrollView(
        controller: _scroll,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_code == _Code.waiting) ...[
                Center(
                  child: Container(
                    width: 220,
                    height: 220,
                    // Dark modules on white whatever the theme, with the quiet
                    // zone of about 4 modules that scanners need.
                    padding: const EdgeInsets.all(12),
                    color: Colors.white,
                    child: PrettyQrView.data(
                      data: _invitation.nostrConnectURL,
                      decoration: const PrettyQrDecoration(
                        shape: PrettyQrSquaresSymbol(),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(l10n.loginScanHelp, style: muted),
                const SizedBox(height: 8),
                _Flush(
                  child: Wrap(
                    spacing: 8,
                    children: [
                      TextButton.icon(
                        icon: Icon(_copied ? Icons.check : Icons.copy),
                        label: Text(
                          _copied ? l10n.loginLinkCopied : l10n.loginCopyLink,
                        ),
                        onPressed: _working ? null : _copy,
                      ),
                      if (widget.canOpenSigner)
                        TextButton.icon(
                          icon: const Icon(Icons.open_in_new),
                          label: Text(l10n.loginOpenSigner),
                          onPressed: _working ? null : _openSignerApp,
                        ),
                    ],
                  ),
                ),
                if (!_working) ...[
                  const SizedBox(height: 4),
                  Semantics(
                    liveRegion: true,
                    child: Row(
                      children: [
                        const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        const SizedBox(width: 12),
                        Flexible(
                          child: Text(l10n.loginWaitingSigner, style: muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ] else ...[
                if (_code == _Code.expired)
                  Text(l10n.loginCodeExpired, style: muted),
                _Flush(
                  child: TextButton.icon(
                    icon: const Icon(Icons.refresh),
                    label: Text(l10n.loginNewCode),
                    onPressed: _working ? null : _newCode,
                  ),
                ),
              ],
              const SizedBox(height: 8),
              if (!_bunkerOpen)
                _Flush(
                  child: TextButton.icon(
                    icon: const Icon(Icons.expand_more),
                    label: Text(l10n.loginHaveBunker),
                    onPressed: _working
                        ? null
                        // Focused once there: an autofocus would scroll only
                        // as far as its caret, and hide the Connect button.
                        : () => _updateEnd(
                            () => _bunkerOpen = true,
                            then: _bunkerFocus.requestFocus,
                          ),
                  ),
                )
              else ...[
                TextField(
                  controller: _bunker,
                  focusNode: _bunkerFocus,
                  enabled: !_working,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(
                    labelText: l10n.loginBunkerLabel,
                    hintText: 'bunker://...',
                    errorText: _bunkerError,
                  ),
                  onChanged: (_) => setState(() => _bunkerError = null),
                  onSubmitted: (_) => _connectBunker(),
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: theme.colorScheme.tertiary,
                      foregroundColor: theme.colorScheme.onTertiary,
                    ),
                    onPressed: _working ? null : _connectBunker,
                    child: Text(l10n.connect),
                  ),
                ),
              ],
              if (_approval case final url?) ...[
                const SizedBox(height: 12),
                Text(l10n.loginApproval),
                _Flush(
                  child: TextButton.icon(
                    icon: const Icon(Icons.open_in_new),
                    label: Text(l10n.loginApprovalLink),
                    onPressed: () => launchUrl(
                      Uri.parse(url),
                      mode: LaunchMode.externalApplication,
                    ),
                  ),
                ),
              ],
              if (_working) ...[
                const SizedBox(height: 12),
                Semantics(liveRegion: true, child: Text(l10n.loggingIn)),
              ],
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
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
      ],
    );
  }
}

/// Moves a text button with an icon back by its start padding, so that its
/// icon lines up with the text above it.
class _Flush extends StatelessWidget {
  const _Flush({required this.child});

  final Widget child;

  /// `TextButton.icon`'s start padding at the default text scale.
  static const _padding = 12.0;

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return Transform.translate(
      offset: Offset(rtl ? _padding : -_padding, 0),
      child: child,
    );
  }
}
