import 'dart:ui';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;

import '../device/device_service.dart';
import '../device/device_store.dart';
import '../device/this_device.dart';
import '../l10n/generated/app_localizations.dart';
import '../profiles/profile.dart';
import '../protocol/api.dart';
import '../protocol/models.dart';
import '../settings/language_setting.dart';
import '../settings/mutes.dart';
import 'notification_text.dart';
import 'notifier.dart';

/// Mutes what a notification's action names, for the keys it concerns. When
/// the server refuses or cannot be reached, the notification comes back with
/// that action alone, to try again.
Future<void> muteFromNotification(
  NotificationChoice choice, {
  required DeviceService device,
  required Notifier notifier,
  required AppLocalizations l10n,
}) async {
  final kind = choice.mute;
  final payload = choice.payload;
  final target = kind == null ? null : muteTarget(payload, kind);
  if (kind == null || target == null) return;
  try {
    await device.mute(payload.keys, kind, target);
  } on Exception catch (error) {
    await notifier.show(
      ShownNotification(
        id: choice.id,
        text: NotificationText(
          title: switch (kind) {
            MuteKind.account => l10n.muteAccountFailed(
              payload.name ?? shortNpub(target),
            ),
            MuteKind.thread => l10n.muteThreadFailed,
          },
          body: error is ApiException && error.statusCode == 409
              ? l10n.muteErrorTooMany
              : l10n.muteErrorNetwork,
        ),
        group: payload.keys.firstOrNull ?? 'cladonia',
        payload: payload,
        mutes: [kind],
      ),
    );
  }
}

/// Where Android runs the actions of a notification: an engine of its own,
/// without the app's window.
@pragma('vm:entry-point')
Future<void> notificationActionInBackground(
  NotificationResponse response,
) async {
  DartPluginRegistrant.ensureInitialized();
  final choice = NotificationChoice.of(response);
  if (choice == null || choice.mute == null) return;
  final device = DeviceService(
    DeviceStore.system(),
    client: http.Client(),
    device: await ThisDevice.describe(),
  );
  final language = LanguageSetting(device);
  await language.load();
  final notifier = SystemNotifier(language.texts);
  await notifier.initialize(
    onChoice: (_) {},
    inBackground: notificationActionInBackground,
  );
  await muteFromNotification(
    choice,
    device: device,
    notifier: notifier,
    l10n: language.texts(),
  );
}
