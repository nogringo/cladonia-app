import 'package:dostr_signer/dostr_signer.dart';

import '../l10n/generated/app_localizations.dart';
import '../pairing/pairing_dialog.dart';
import '../protocol/api.dart';

/// Why a login failed: at the signer, at the session, or at the pairing.
String describeLoginError(AppLocalizations l10n, Exception error) =>
    switch (error) {
      SignerRequestRejectedException(:final originalMessage?)
          when originalMessage.trim().isNotEmpty =>
        l10n.loginSignerRefusedBecause(originalMessage.trim()),
      SignerRequestRejectedException() ||
      SignerRequestCancelledException() => l10n.loginSignerRefused,
      SignerRequestFailedException(:final message) => l10n.loginSignerFailed(
        message,
      ),
      ApiException(statusCode: 401, :final message)
          when message.contains('already used') =>
        l10n.loginReplayed,
      ApiException(statusCode: 401, :final message)
          when message.contains('too old') =>
        l10n.loginClock,
      _ => describePairingError(l10n, error),
    };
