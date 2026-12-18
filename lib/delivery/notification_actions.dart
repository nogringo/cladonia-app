import 'dart:ui';

import 'package:dostr_core/dostr_core.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;

import '../device/device_service.dart';
import '../device/device_store.dart';
import '../device/this_device.dart';
import '../l10n/generated/app_localizations.dart';
import '../login/signers.dart';
import '../messages/moderation.dart';
import '../profiles/profile.dart';
import '../protocol/api.dart';
import '../protocol/models.dart';
import '../settings/language_setting.dart';
import '../settings/mutes.dart';
import 'notification_text.dart';
import 'notifier.dart';
import 'seen_report.dart';

/// Runs the action a notification's [choice] names, for the keys it
/// concerns. When it fails, the notification comes back with that action
/// alone, to try again. Returns whether the action was done.
Future<bool> actOnNotification(
  NotificationChoice choice, {
  required DeviceService device,
  required Notifier notifier,
  required AppLocalizations l10n,
  required Moderation moderation,
}) async {
  final action = choice.action;
  final payload = choice.payload;
  final NotificationText failure;
  switch (action) {
    case null:
      return false;
    case NotificationAction.delete:
      try {
        await moderation.delete(payload);
        return true;
      } on Exception catch (error) {
        failure = NotificationText(
          title: l10n.deleteMessageFailed,
          body: deleteFailure(error, l10n),
        );
      }
    case NotificationAction.remove || NotificationAction.reportSpam:
      try {
        if (action == NotificationAction.remove) {
          await moderation.remove(payload);
        } else {
          await moderation.reportSpam(payload);
        }
        return true;
      } on Exception catch (error) {
        failure = NotificationText(
          title: action == NotificationAction.remove
              ? l10n.removeFailed
              : l10n.reportSpamFailed,
          body: inboxFailure(error, l10n),
        );
      }
    case NotificationAction.muteAccount || NotificationAction.muteThread:
      final kind = action.muteKind!;
      final target = muteTarget(payload, kind);
      if (target == null) return false;
      try {
        await device.mute(payload.keys, kind, target);
        return true;
      } on Exception catch (error) {
        failure = NotificationText(
          title: switch (kind) {
            MuteKind.account => l10n.muteAccountFailed(
              payload.name ?? shortNpub(target),
            ),
            MuteKind.thread => l10n.muteThreadFailed,
          },
          body: error is ApiException && error.statusCode == 409
              ? l10n.muteErrorTooMany
              : l10n.muteErrorNetwork,
        );
      }
  }
  await notifier.show(
    ShownNotification(
      id: choice.id,
      text: failure,
      group: payload.keys.firstOrNull ?? 'cladonia',
      payload: payload,
      actions: [action],
    ),
  );
  return false;
}

/// Why deleting a private message failed.
String deleteFailure(Exception error, AppLocalizations l10n) => switch (error) {
  PublishException(failure: PublishFailure.signer) => l10n.deleteErrorSigner,
  _ => l10n.muteErrorNetwork,
};

/// Why removing or reporting an event failed.
String inboxFailure(Exception error, AppLocalizations l10n) => switch (error) {
  PublishException(failure: PublishFailure.noLogin) => l10n.inboxErrorNoLogin,
  PublishException(failure: PublishFailure.signer) => l10n.inboxErrorSigner,
  ApiException(statusCode: 409) => l10n.muteErrorTooMany,
  _ => l10n.muteErrorNetwork,
};

/// Where Android runs the actions of a notification: an engine of its own,
/// without the app's window.
@pragma('vm:entry-point')
Future<void> notificationActionInBackground(
  NotificationResponse response,
) async {
  DartPluginRegistrant.ensureInitialized();
  final choice = NotificationChoice.of(response);
  if (choice == null || choice.action == null) return;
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
  final relays = RelayManager(
    nostrTransportFactory: webSocketTransportFactory(),
  );
  final seen = SeenReport(device).notification(choice.payload);
  try {
    await actOnNotification(
      choice,
      device: device,
      notifier: notifier,
      l10n: language.texts(),
      moderation: RelayModeration(
        device: device,
        signerOf: Signers(relays).of,
        relays: relays,
      ),
    );
  } finally {
    await relays.dispose();
  }
  await seen;
}
