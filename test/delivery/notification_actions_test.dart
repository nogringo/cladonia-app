import 'dart:convert';

import 'package:cladonia/delivery/notification_actions.dart';
import 'package:cladonia/delivery/notifier.dart';
import 'package:cladonia/device/device_store.dart';
import 'package:cladonia/l10n/generated/app_localizations_en.dart';
import 'package:cladonia/protocol/models.dart';
import 'package:cladonia/protocol/payload.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/app_harness.dart';
import '../support/fake_server.dart';

final _alice = 'aa' * 32;
final _bob = 'bb' * 32;
final _carol = 'cc' * 32;
final _thread = '02' * 32;

final _reply = Payload(
  version: 1,
  keys: [_alice, _bob],
  type: PayloadType.reply,
  at: DateTime.utc(2026, 11, 30),
  id: '01' * 32,
  thread: _thread,
  author: _carol,
  name: 'Carol',
  link: 'nostr:nevent1example',
);

NotificationResponse _response({
  NotificationResponseType type = NotificationResponseType.selectedNotification,
  String? actionId,
  String? payload,
}) => NotificationResponse(
  id: 42,
  actionId: actionId,
  payload: payload ?? jsonEncode(_reply.toJson()),
  notificationResponseType: type,
);

void main() {
  group('a notification hands back', () {
    test('its payload when tapped', () {
      final choice = NotificationChoice.of(_response())!;

      expect(choice.id, 42);
      expect(choice.mute, isNull);
      expect(choice.payload.link, 'nostr:nevent1example');
      expect(choice.payload.keys, [_alice, _bob]);
    });

    test('the mute its action names', () {
      NotificationChoice? action(String id) => NotificationChoice.of(
        _response(
          type: NotificationResponseType.selectedNotificationAction,
          actionId: id,
        ),
      );

      expect(action('mute_account')!.mute, MuteKind.account);
      expect(action('mute_thread')!.mute, MuteKind.thread);
      expect(action('reply'), isNull);
    });

    test('nothing for what this version did not show', () {
      expect(
        NotificationChoice.of(_response(payload: 'nostr:nevent1example')),
        isNull,
      );
      expect(
        NotificationChoice.of(
          _response(type: NotificationResponseType.notificationDismissed),
        ),
        isNull,
      );
    });
  });

  group('a Windows notification hands back', () {
    // Windows gives neither the id nor the action: only the launch argument
    // of what was clicked.
    NotificationChoice? clicked(String launch) => NotificationChoice.ofWindows(
      NotificationResponse(
        notificationResponseType:
            NotificationResponseType.selectedNotificationAction,
        payload: launch,
        actionId: launch,
      ),
    );

    test('its id and payload when clicked', () {
      final choice = clicked(windowsLaunch(42, _reply))!;

      expect(choice.id, 42);
      expect(choice.mute, isNull);
      expect(choice.payload.link, 'nostr:nevent1example');
      expect(choice.payload.keys, [_alice, _bob]);
    });

    test('the mute of the action clicked', () {
      expect(
        clicked(windowsLaunch(42, _reply, MuteKind.account))!.mute,
        MuteKind.account,
      );
      expect(
        clicked(windowsLaunch(42, _reply, MuteKind.thread))!.mute,
        MuteKind.thread,
      );
    });

    test('nothing for what this version did not show', () {
      expect(clicked(jsonEncode(_reply.toJson())), isNull);
      expect(clicked('nostr:nevent1example'), isNull);
    });
  });

  group('a mute action', () {
    late AppHarness app;

    setUp(() async {
      app = AppHarness();
      await app.store.savePairing(
        Pairing(
          origin: Uri.parse('https://cladonia.net'),
          deviceId: 7,
          credential: 'secret',
          keys: [_alice, _bob],
        ),
      );
    });

    Future<void> choose(MuteKind kind) => muteFromNotification(
      NotificationChoice(id: 42, payload: _reply, mute: kind),
      device: app.device,
      notifier: app.notifier,
      l10n: AppLocalizationsEn(),
    );

    test('mutes the thread for every key the notification names', () async {
      app.server
        ..on('POST /api/device/keys/$_alice/mutes', (_) => empty())
        ..on('POST /api/device/keys/$_bob/mutes', (_) => empty());

      await choose(MuteKind.thread);

      expect(
        [for (final r in app.server.requests) app.server.bodyOf(r)],
        [
          {'kind': 'thread', 'target': _thread},
          {'kind': 'thread', 'target': _thread},
        ],
      );
      expect(app.notifier.shown, isEmpty);
    });

    test('brings the notification back to try again when offline', () async {
      app.server.on(
        'POST /api/device/keys/$_alice/mutes',
        (_) => throw Exception('offline'),
      );

      await choose(MuteKind.account);

      final shown = app.notifier.shown.single;
      expect(shown.id, 42);
      expect(shown.text.title, 'Could not mute Carol');
      expect(shown.text.body, 'The server could not be reached. Try again.');
      expect(shown.mutes, [MuteKind.account]);
      expect(shown.payload.author, _carol);
    });

    test('says when the account has too many mutes', () async {
      app.server.on(
        'POST /api/device/keys/$_alice/mutes',
        (_) => json({'error': 'this key has too many mutes'}, status: 409),
      );

      await choose(MuteKind.thread);

      final shown = app.notifier.shown.single;
      expect(shown.text.title, 'Could not mute this thread');
      expect(shown.text.body, contains('1,000'));
    });
  });
}
