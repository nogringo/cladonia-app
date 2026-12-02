import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:path_provider/path_provider.dart';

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
    this.picture,
  });

  final int id;
  final NotificationText text;

  /// Notifications of one account group together.
  final String group;

  /// Handed back when the notification is tapped or one of its actions
  /// chosen: the newest event of a thread.
  final Payload payload;

  /// The actions it offers.
  final List<MuteKind> mutes;

  /// The sender's profile picture, as a PNG.
  final Uint8List? picture;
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

  /// The ids of the notifications on the screen.
  Future<Set<int>> onScreen();

  /// Takes the notifications off the screen, once the app shows them.
  Future<void> clear();

  /// Gives the system the actions' titles again, after the language changed.
  Future<void> relabel();
}

/// The system's notifications, on Android and macOS.
class SystemNotifier implements Notifier {
  SystemNotifier(this._l10n);

  /// In the language chosen, read again at each use.
  final AppLocalizations Function() _l10n;
  final _plugin = FlutterLocalNotificationsPlugin();
  DidReceiveNotificationResponseCallback? _respond;
  DidReceiveBackgroundNotificationResponseCallback? _inBackground;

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
    void respond(NotificationResponse response) {
      if (NotificationChoice.of(response) case final choice?) onChoice(choice);
    }

    _respond = respond;
    _inBackground = inBackground;
    await _register();
    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch?.notificationResponse case final response?
        when launch!.didNotificationLaunchApp) {
      respond(response);
    }
  }

  /// Android takes the actions' titles with each notification.
  @override
  Future<void> relabel() async {
    if (defaultTargetPlatform == TargetPlatform.macOS && _respond != null) {
      await _register();
    }
  }

  Future<void> _register() async {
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
    await _plugin.initialize(
      settings: InitializationSettings(
        android: const AndroidInitializationSettings(
          '@drawable/ic_launcher_monochrome',
        ),
        macOS: darwin,
      ),
      onDidReceiveNotificationResponse: _respond,
      onDidReceiveBackgroundNotificationResponse: _inBackground,
    );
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
  Future<Set<int>> onScreen() async {
    try {
      return {
        for (final active in await _plugin.getActiveNotifications()) ?active.id,
      };
    } on Exception {
      return {};
    }
  }

  @override
  Future<void> clear() async {
    try {
      if (defaultTargetPlatform != TargetPlatform.android) {
        await _plugin.cancelAll();
        return;
      }
      // The connection service's own notice stays.
      for (final active in await _plugin.getActiveNotifications()) {
        if (active.id case final id? when active.channelId == _channel) {
          await _plugin.cancel(id: id, tag: active.tag);
        }
      }
    } on Exception {
      // They stay until the user dismisses them.
    }
  }

  @override
  Future<void> show(ShownNotification notification) async {
    final text = notification.text;
    final android = defaultTargetPlatform == TargetPlatform.android;
    final picture = notification.picture;
    final attachment = picture == null || android
        ? null
        : await _attachment(notification.id, picture);
    if (android) await _createChannel();
    await _plugin.show(
      id: notification.id,
      title: text.title,
      body: android || text.lines.isEmpty ? text.body : text.lines.join('\n'),
      payload: jsonEncode(notification.payload.toJson()),
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          _channel,
          _l10n().notificationChannel,
          importance: Importance.high,
          priority: Priority.high,
          category: notification.payload.type == PayloadType.mail
              ? AndroidNotificationCategory.email
              : AndroidNotificationCategory.social,
          subText: text.subtitle,
          groupKey: notification.group,
          groupAlertBehavior: GroupAlertBehavior.children,
          largeIcon: picture == null ? null : ByteArrayAndroidBitmap(picture),
          styleInformation: switch (text) {
            NotificationText(:final lines) when lines.length > 1 =>
              InboxStyleInformation(lines, contentTitle: text.title),
            NotificationText(:final body?) => BigTextStyleInformation(body),
            _ => null,
          },
          actions: [
            for (final kind in notification.mutes)
              AndroidNotificationAction(_actionId(kind), _titleOf(kind)),
          ],
        ),
        macOS: DarwinNotificationDetails(
          subtitle: text.subtitle,
          threadIdentifier: notification.group,
          categoryIdentifier: _categoryOf(notification.mutes),
          attachments: [?attachment],
        ),
      ),
    );
    // Android before 16 bundles a group only under a summary of its own.
    if (android) await _showSummary(notification);
  }

  Future<void> _showSummary(ShownNotification notification) => _plugin.show(
    id: (notification.group.hashCode ^ 0x5a5a5a5a) & 0x7fffffff,
    title: notification.text.subtitle,
    notificationDetails: NotificationDetails(
      android: AndroidNotificationDetails(
        _channel,
        _l10n().notificationChannel,
        category: AndroidNotificationCategory.social,
        subText: notification.text.subtitle,
        groupKey: notification.group,
        setAsGroupSummary: true,
        groupAlertBehavior: GroupAlertBehavior.children,
      ),
    ),
  );

  /// Creates the channel, or renames it after a change of language: the
  /// details of a notification only do one or the other.
  Future<void> _createChannel() async => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >()
      ?.createNotificationChannel(
        AndroidNotificationChannel(
          _channel,
          _l10n().notificationChannel,
          importance: Importance.high,
        ),
      );

  /// macOS takes a notification's picture from a file, which it moves into
  /// its own store.
  Future<DarwinNotificationAttachment?> _attachment(
    int id,
    Uint8List picture,
  ) async {
    try {
      final directory = await getTemporaryDirectory();
      final file = File(
        '${directory.path}/notification-$id-${DateTime.now().microsecondsSinceEpoch}.png',
      );
      await file.writeAsBytes(picture);
      return DarwinNotificationAttachment(file.path);
    } on Exception {
      return null;
    }
  }

  String _titleOf(MuteKind kind) => switch (kind) {
    MuteKind.account => _l10n().muteAccountAction,
    MuteKind.thread => _l10n().muteThreadAction,
  };
}

String _actionId(MuteKind kind) => 'mute_${kind.name}';

String? _categoryOf(List<MuteKind> kinds) =>
    kinds.isEmpty ? null : 'mute_${kinds.map((kind) => kind.name).join('_')}';
