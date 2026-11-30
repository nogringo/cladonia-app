import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../l10n/generated/app_localizations.dart';

const _channel = MethodChannel('cladonia/scanner');

/// A computer opens the website's link instead.
bool get canScanQrCodes =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

/// Opens the camera until it reads a QR code. Null when the user closes it.
Future<String?> scanQrCode(BuildContext context) async {
  final l10n = AppLocalizations.of(context);
  try {
    final text = await _channel.invokeMethod<String>('scan', {
      'title': l10n.scannerTitle,
      'hint': l10n.scannerHint,
      'close': l10n.close,
      'lightOn': l10n.turnOnLight,
      'lightOff': l10n.turnOffLight,
      'cameraNeeded': l10n.cameraNeeded,
      'allowCamera': l10n.allowCamera,
      'openSettings': l10n.openSettings,
      'noCamera': l10n.noCamera,
    });
    final trimmed = text?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  } on PlatformException {
    return null;
  }
}
