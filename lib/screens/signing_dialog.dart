import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../l10n/generated/app_localizations.dart';
import '../login/signer_wait.dart';

/// Asks to confirm [action], then runs it. When it [asksSigner], the dialog
/// stays up meanwhile, and closing it gives up. Returns whether [action] was
/// done, and throws what it throws.
Future<bool> confirmAndSign(
  BuildContext context, {
  required String title,
  required String body,
  required String confirm,
  required bool asksSigner,
  required Future<void> Function(SignerWait? wait) action,
}) async {
  final wait = asksSigner ? SignerWait() : null;
  Future<void>? running;
  final closed = await showDialog<_Closed>(
    context: context,
    builder: (_) => _ConfirmDialog(
      title: title,
      body: body,
      confirm: confirm,
      wait: wait,
      start: () => running = action(wait),
    ),
  );
  if (wait == null) {
    if (closed != _Closed.confirmed) return false;
    await action(null);
    return true;
  }
  if (closed != _Closed.ended) wait.cancel();
  if (running == null) return false;
  try {
    await running;
    return true;
  } on Exception {
    if (wait.isCancelled) return false;
    rethrow;
  }
}

/// How the dialog closed, when the user did not close it.
enum _Closed { confirmed, ended }

class _ConfirmDialog extends StatefulWidget {
  const _ConfirmDialog({
    required this.title,
    required this.body,
    required this.confirm,
    required this.wait,
    required this.start,
  });

  final String title;
  final String body;
  final String confirm;

  /// Null when the dialog closes once confirmed.
  final SignerWait? wait;
  final Future<void> Function() start;

  @override
  State<_ConfirmDialog> createState() => _ConfirmDialogState();
}

class _ConfirmDialogState extends State<_ConfirmDialog> {
  bool _working = false;

  Future<void> _confirm() async {
    if (widget.wait == null) {
      Navigator.of(context).pop(_Closed.confirmed);
      return;
    }
    setState(() => _working = true);
    try {
      await widget.start();
    } on Object {
      // confirmAndSign reports it.
    }
    if (mounted && ModalRoute.isCurrentOf(context)!) {
      Navigator.of(context).pop(_Closed.ended);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(child: SingleChildScrollView(child: Text(widget.body))),
        if (widget.wait case final wait?) SignerWaitNote(wait: wait),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: Text(AppLocalizations.of(context).cancel),
      ),
      TextButton(
        onPressed: _working ? null : () => unawaited(_confirm()),
        child: Text(widget.confirm),
      ),
    ],
  );
}

/// Says that the signer waits for the user, while it does.
class SignerWaitNote extends StatelessWidget {
  const SignerWaitNote({super.key, required this.wait});

  final SignerWait wait;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: wait.asking,
    builder: (context, asking, _) => !asking
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Semantics(
              liveRegion: true,
              child: Row(
                children: [
                  const SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Text(AppLocalizations.of(context).signerWaiting),
                  ),
                ],
              ),
            ),
          ),
  );
}
