import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../accounts/accounts_controller.dart';
import '../device/device_service.dart';
import '../l10n/generated/app_localizations.dart';
import '../protocol/api.dart';
import '../protocol/pairing_link.dart';

const _cladonia = 'cladonia.net';

PairingLink? parsePairingLink(String text) {
  final uri = Uri.tryParse(text.trim());
  return uri == null ? null : PairingLink.parse(uri, allowHttp: kDebugMode);
}

/// Asks before pairing, since any web page can open a `cladonia://` link.
/// Without [link], the user pastes one. Returns true once paired.
Future<bool> showPairingDialog(
  BuildContext context,
  AccountsController accounts, {
  PairingLink? link,
}) async {
  final copied = link == null ? await _copiedLink() : null;
  if (!context.mounted) return false;
  final paired = await showDialog<bool>(
    context: context,
    builder: (_) =>
        _PairingDialog(accounts: accounts, link: link, copied: copied),
  );
  return paired ?? false;
}

Future<String?> _copiedLink() async {
  try {
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text?.trim();
    return text != null && parsePairingLink(text) != null ? text : null;
  } on Exception {
    return null;
  }
}

class _PairingDialog extends StatefulWidget {
  const _PairingDialog({required this.accounts, this.link, this.copied});

  final AccountsController accounts;
  final PairingLink? link;

  /// A pairing link found in the clipboard, to paste at once.
  final String? copied;

  @override
  State<_PairingDialog> createState() => _PairingDialogState();
}

class _PairingDialogState extends State<_PairingDialog> {
  late final _field = TextEditingController(text: widget.copied);
  late PairingLink? _link = widget.link ?? parsePairingLink(_field.text);
  late bool _pasted = _field.text.isNotEmpty;
  bool _connecting = false;
  String? _error;

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  void _onPasted(String text) {
    setState(() {
      _link = parsePairingLink(text);
      _pasted = text.trim().isNotEmpty;
      _error = null;
    });
  }

  Future<void> _connect() async {
    final link = _link;
    if (link == null) return;
    final l10n = AppLocalizations.of(context);
    setState(() {
      _connecting = true;
      _error = null;
    });
    try {
      await widget.accounts.pair(link);
      if (mounted) Navigator.of(context).pop(true);
    } on Exception catch (error) {
      if (!mounted) return;
      setState(() {
        _connecting = false;
        _error = describePairingError(l10n, error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final link = _link;
    final host = link?.origin.host;
    return AlertDialog(
      title: Text(l10n.addAccount),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.link == null) ...[
              TextField(
                controller: _field,
                autofocus: widget.copied == null,
                enabled: !_connecting,
                decoration: InputDecoration(
                  labelText: l10n.pairingLinkLabel,
                  hintText: 'cladonia://pair?code=...',
                  errorText: _pasted && link == null
                      ? l10n.notAPairingLink
                      : null,
                ),
                onChanged: _onPasted,
                onSubmitted: (_) => _connect(),
              ),
              const SizedBox(height: 16),
            ],
            if (host != null) ...[
              Text(l10n.pairBody(host)),
              if (host != _cladonia) ...[
                const SizedBox(height: 12),
                Text(
                  l10n.pairOtherServer(host),
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ],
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
      actions: [
        TextButton(
          onPressed: _connecting ? null : () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: theme.colorScheme.tertiary,
            foregroundColor: theme.colorScheme.onTertiary,
          ),
          onPressed: link == null || _connecting ? null : _connect,
          child: Text(_connecting ? l10n.connecting : l10n.connect),
        ),
      ],
    );
  }
}

String describePairingError(AppLocalizations l10n, Exception error) =>
    switch (error) {
      OtherServerException(:final current) => l10n.pairErrorOtherServer(
        current.host,
      ),
      ApiException(statusCode: 404) => l10n.pairErrorExpired,
      ApiException(statusCode: 403) => l10n.pairErrorNoAccount,
      ApiException(statusCode: 409, :final message)
          when message.contains('too many keys') =>
        l10n.pairErrorTooManyKeys,
      ApiException(statusCode: 409) => l10n.pairErrorTooManyDevices,
      ApiException(:final message) => l10n.pairErrorRefused(message),
      SocketException() ||
      http.ClientException() ||
      TimeoutException() => l10n.pairErrorNetwork,
      _ => l10n.pairErrorRefused(error.toString()),
    };
