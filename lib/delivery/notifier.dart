import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:url_launcher/url_launcher.dart';

import 'notification_text.dart';

class ShownNotification {
  const ShownNotification({
    required this.id,
    required this.text,
    required this.group,
    this.link,
  });

  final int id;
  final NotificationText text;

  /// Notifications of one account group together.
  final String group;

  /// Opened by a tap: a `nostr:` link (NIP-21).
  final String? link;
}

abstract interface class Notifier {
  /// Asked once a first account is paired, not at the first launch.
  Future<void> requestPermission();
  Future<void> show(ShownNotification notification);
}

/// The system's notifications, on Android and macOS.
class SystemNotifier implements Notifier {
  SystemNotifier({required this.channelName});

  /// The Android channel's name, in the user's language.
  final String channelName;
  final _plugin = FlutterLocalNotificationsPlugin();

  static const _channel = 'events';

  /// [onTap] gets the link of the notification the user opened, including the
  /// one that launched the app.
  Future<void> initialize({required void Function(String? link) onTap}) async {
    const darwin = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings(
          '@drawable/ic_launcher_monochrome',
        ),
        macOS: darwin,
      ),
      onDidReceiveNotificationResponse: (response) => onTap(response.payload),
    );
    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch != null && launch.didNotificationLaunchApp) {
      onTap(launch.notificationResponse?.payload);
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
      payload: notification.link,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          _channel,
          channelName,
          importance: Importance.high,
          priority: Priority.high,
          category: AndroidNotificationCategory.social,
          subText: text.subtitle,
          groupKey: notification.group,
          styleInformation: text.body == null
              ? null
              : BigTextStyleInformation(text.body!),
        ),
        macOS: DarwinNotificationDetails(
          subtitle: text.subtitle,
          threadIdentifier: notification.group,
        ),
      ),
    );
  }
}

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
