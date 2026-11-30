import 'dart:convert';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/generated/app_localizations.dart';
import '../protocol/models.dart';
import '../protocol/payload.dart';
import 'notification_text.dart';

class ShownNotification {
  const ShownNotification({
    required this.id,
    required this.text,
    required this.group,
    required this.payload,
    this.mutes = const [],
  });

  final int id;
  final NotificationText text;

  /// Notifications of one account group together.
  final String group;

  /// Handed back when the notification is tapped or one of its actions
  /// chosen.
  final Payload payload;

  /// The actions it offers.
  final List<MuteKind> mutes;
}

/// A tap on a notification, or one of its actions.
class NotificationChoice {
  const NotificationChoice({
    required this.id,
    required this.payload,
    this.mute,
  });

  /// Null for what this version of the app did not show.
  static NotificationChoice? of(NotificationResponse response) {
    final id = response.id;
    final data = response.payload;
    if (id == null || data == null) return null;
    final Payload payload;
    try {
      payload = Payload.decode(utf8.encode(data));
    } on FormatException {
      return null;
    }
    switch (response.notificationResponseType) {
      case NotificationResponseType.selectedNotification:
        return NotificationChoice(id: id, payload: payload);
      case NotificationResponseType.selectedNotificationAction:
        final mute = MuteKind.values
            .where((kind) => _actionId(kind) == response.actionId)
            .firstOrNull;
        if (mute == null) return null;
        return NotificationChoice(id: id, payload: payload, mute: mute);
      case NotificationResponseType.notificationDismissed:
        return null;
    }
  }

  final int id;
  final Payload payload;

  /// Null for a tap on the notification itself.
  final MuteKind? mute;
}

abstract interface class Notifier {
  /// Asked once a first account is paired, not at the first launch.
  Future<void> requestPermission();
  Future<void> show(ShownNotification notification);
}

/// The system's notifications, on Android and macOS.
class SystemNotifier implements Notifier {
  SystemNotifier(this._l10n);

  /// In the system's language.
  final AppLocalizations _l10n;
  final _plugin = FlutterLocalNotificationsPlugin();

  static const _channel = 'events';

  /// macOS knows the actions of a notification by its category, declared
  /// once for all.
  static const _categories = [
    [MuteKind.account, MuteKind.thread],
    [MuteKind.account],
    [MuteKind.thread],
  ];

  /// [onChoice] gets the taps, including the one that launched the app, and
  /// the actions on macOS. On Android, actions run in an engine of their own,
  /// [inBackground], so that the app does not open.
  Future<void> initialize({
    required void Function(NotificationChoice choice) onChoice,
    required DidReceiveBackgroundNotificationResponseCallback inBackground,
  }) async {
    final darwin = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
      notificationCategories: [
        for (final kinds in _categories)
          DarwinNotificationCategory(
            _categoryOf(kinds)!,
            actions: [
              for (final kind in kinds)
                DarwinNotificationAction.plain(_actionId(kind), _titleOf(kind)),
            ],
          ),
      ],
    );
    void respond(NotificationResponse response) {
      if (NotificationChoice.of(response) case final choice?) onChoice(choice);
    }

    await _plugin.initialize(
      settings: InitializationSettings(
        android: const AndroidInitializationSettings(
          '@drawable/ic_launcher_monochrome',
        ),
        macOS: darwin,
      ),
      onDidReceiveNotificationResponse: respond,
      onDidReceiveBackgroundNotificationResponse: inBackground,
    );
    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch?.notificationResponse case final response?
        when launch!.didNotificationLaunchApp) {
      respond(response);
    }
  }

  @override
  Future<void> requestPermission() async {
    await _plugin
        .resolvePlatformSpecificImplementation<
          MacOSFlutterLocalNotificationsPlugin
        >()
        ?.requestPermissions(alert: true, badge: true, sound: true);
    await _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.requestNotificationsPermission();
  }

  @override
  Future<void> show(ShownNotification notification) {
    final text = notification.text;
    return _plugin.show(
      id: notification.id,
      title: text.title,
      body: text.body,
      payload: jsonEncode(notification.payload.toJson()),
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          _channel,
          _l10n.notificationChannel,
          importance: Importance.high,
          priority: Priority.high,
          category: AndroidNotificationCategory.social,
          subText: text.subtitle,
          groupKey: notification.group,
          styleInformation: text.body == null
              ? null
              : BigTextStyleInformation(text.body!),
          actions: [
            for (final kind in notification.mutes)
              AndroidNotificationAction(_actionId(kind), _titleOf(kind)),
          ],
        ),
        macOS: DarwinNotificationDetails(
          subtitle: text.subtitle,
          threadIdentifier: notification.group,
          categoryIdentifier: _categoryOf(notification.mutes),
        ),
      ),
    );
  }

  String _titleOf(MuteKind kind) => switch (kind) {
    MuteKind.account => _l10n.muteAccountAction,
    MuteKind.thread => _l10n.muteThreadAction,
  };
}

String _actionId(MuteKind kind) => 'mute_${kind.name}';

String? _categoryOf(List<MuteKind> kinds) =>
    kinds.isEmpty ? null : 'mute_${kinds.map((kind) => kind.name).join('_')}';

/// Opens an event in the app that handles `nostr:` links, or on njump.me when
/// none does.
Future<void> openEventLink(String? link) async {
  final uri = link == null ? null : Uri.tryParse(link);
  if (uri == null || uri.scheme != 'nostr') return;
  try {
    if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
  } on Exception {
    // No app claims the scheme on this platform.
  }
  await launchUrl(
    Uri.https('njump.me', '/${uri.path}'),
    mode: LaunchMode.externalApplication,
  );
}
