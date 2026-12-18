import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:path_provider/path_provider.dart';

import '../l10n/generated/app_localizations.dart';
import '../protocol/models.dart';
import '../protocol/payload.dart';
import 'notification_text.dart';

/// What a notification offers besides opening.
enum NotificationAction {
  muteAccount('mute_account'),
  muteThread('mute_thread'),
  delete('delete'),
  remove('remove'),

  /// Removes the event, mutes its author and reports it.
  reportSpam('report_spam');

  const NotificationAction(this.id);

  final String id;

  static NotificationAction mute(MuteKind kind) => switch (kind) {
    MuteKind.account => muteAccount,
    MuteKind.thread => muteThread,
  };

  static NotificationAction? byId(String? id) =>
      values.where((action) => action.id == id).firstOrNull;

  MuteKind? get muteKind => switch (this) {
    muteAccount => MuteKind.account,
    muteThread => MuteKind.thread,
    delete || remove || reportSpam => null,
  };

  /// Whether the list leaves the event out once it is done.
  bool get takesOut => this == delete || this == remove || this == reportSpam;
}

class ShownNotification {
  const ShownNotification({
    required this.id,
    required this.text,
    required this.group,
    required this.payload,
    this.actions = const [],
    this.picture,
  });

  final int id;
  final NotificationText text;

  /// Notifications of one account group together.
  final String group;

  /// Handed back when the notification is tapped or one of its actions
  /// chosen: the newest event of a thread.
  final Payload payload;

  final List<NotificationAction> actions;

  /// The sender's profile picture, as a PNG.
  final Uint8List? picture;
}

/// A tap on a notification, or one of its actions.
class NotificationChoice {
  const NotificationChoice({
    required this.id,
    required this.payload,
    this.action,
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
        final action = NotificationAction.byId(response.actionId);
        if (action == null) return null;
        return NotificationChoice(id: id, payload: payload, action: action);
      case NotificationResponseType.notificationDismissed:
        return null;
    }
  }

  /// Windows hands back only the launch argument of what was clicked, made
  /// by [windowsLaunch].
  static NotificationChoice? ofWindows(NotificationResponse response) {
    final data = response.payload;
    if (data == null) return null;
    try {
      if (jsonDecode(data)
          case {
                'id': final int id,
                'payload': final Map<String, Object?> payload,
              } &&
              final launch) {
        return NotificationChoice(
          id: id,
          payload: Payload.fromJson(payload),
          action: NotificationAction.byId(launch['action'] as String?),
        );
      }
    } on FormatException {
      return null;
    }
    return null;
  }

  final int id;
  final Payload payload;

  /// Null for a tap on the notification itself.
  final NotificationAction? action;
}

abstract interface class Notifier {
  /// Asked once a first account is paired, not at the first launch.
  Future<void> requestPermission();
  Future<void> show(ShownNotification notification);

  /// The ids of the notifications on the screen.
  Future<Set<int>> onScreen();

  /// Takes the notifications off the screen, once the app shows them.
  Future<void> clear();

  /// Takes the notifications of [ids] off the screen, once the user saw
  /// them on another device.
  Future<void> cancel(Set<int> ids);

  /// Gives the system the actions' titles again, after the language changed.
  Future<void> relabel();
}

/// The system's notifications.
class SystemNotifier implements Notifier {
  SystemNotifier(this._l10n);

  /// In the language chosen, read again at each use.
  final AppLocalizations Function() _l10n;
  final _plugin = FlutterLocalNotificationsPlugin();
  DidReceiveNotificationResponseCallback? _respond;
  DidReceiveBackgroundNotificationResponseCallback? _inBackground;

  static const _channel = 'events';

  /// macOS knows the actions of a notification by its category, declared
  /// once for all: each set a notification may offer.
  static const _categories = [
    [NotificationAction.muteAccount, NotificationAction.muteThread],
    [NotificationAction.muteAccount],
    [NotificationAction.muteThread],
    [NotificationAction.muteAccount, NotificationAction.delete],
    [NotificationAction.delete],
    [
      NotificationAction.muteAccount,
      NotificationAction.muteThread,
      NotificationAction.reportSpam,
    ],
    [NotificationAction.muteAccount, NotificationAction.reportSpam],
    [NotificationAction.reportSpam],
    [NotificationAction.remove],
  ];

  /// Whether the Linux notification server reads the body as markup.
  bool _bodyMarkup = false;

  /// The system lists a notification a moment after it is posted: until
  /// then, the next one of a burst would not find it on the screen.
  final _posted = <int, DateTime>{};
  static const _listedWithin = Duration(seconds: 2);

  /// [onChoice] gets the taps, including the one that launched the app, and
  /// the actions on computers. On Android, actions run in an engine of their
  /// own, [inBackground], so that the app does not open.
  Future<void> initialize({
    required void Function(NotificationChoice choice) onChoice,
    required DidReceiveBackgroundNotificationResponseCallback inBackground,
  }) async {
    final windows = defaultTargetPlatform == TargetPlatform.windows;
    void respond(NotificationResponse response) {
      final choice = windows
          ? NotificationChoice.ofWindows(response)
          : NotificationChoice.of(response);
      if (choice != null) onChoice(choice);
    }

    _respond = respond;
    _inBackground = inBackground;
    await _register();
    if (_linux case final linux?) {
      try {
        _bodyMarkup = (await linux.getCapabilities()).bodyMarkup;
      } on Exception {
        _bodyMarkup = false;
      }
      // Linux does not say whether a notification launched the app.
      return;
    }
    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch?.notificationResponse case final response?
        when launch!.didNotificationLaunchApp) {
      respond(response);
    }
  }

  LinuxFlutterLocalNotificationsPlugin? get _linux => _plugin
      .resolvePlatformSpecificImplementation<
        LinuxFlutterLocalNotificationsPlugin
      >();

  /// Other systems take the actions' titles with each notification.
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
        for (final actions in _categories)
          DarwinNotificationCategory(
            _categoryOf(actions)!,
            actions: [
              for (final action in actions)
                DarwinNotificationAction.plain(action.id, _titleOf(action)),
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
        linux: LinuxInitializationSettings(
          defaultActionName: _l10n().openNotificationAction,
          defaultIcon: AssetsLinuxIcon(_appIcon),
        ),
        windows: WindowsInitializationSettings(
          appName: 'Cladonia',
          appUserModelId: 'net.cladonia.app',
          guid: '4447790d-3dd7-4a43-a118-575593cbdb71',
          iconPath: _bundled(_appIcon),
        ),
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
    final now = DateTime.now();
    _posted.removeWhere((_, at) => now.difference(at) > _listedWithin);
    try {
      // Linux lists none, but forgets each notification closed.
      if (_linux case final linux?) {
        return {...(await linux.getSystemIdMap()).keys, ..._posted.keys};
      }
      return {
        for (final active in await _plugin.getActiveNotifications()) ?active.id,
        ..._posted.keys,
      };
    } on Exception {
      return _posted.keys.toSet();
    }
  }

  @override
  Future<void> clear() async {
    _posted.clear();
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
  Future<void> cancel(Set<int> ids) async {
    _posted.removeWhere((id, _) => ids.contains(id));
    try {
      if (defaultTargetPlatform != TargetPlatform.android) {
        for (final id in ids) {
          await _plugin.cancel(id: id);
        }
        return;
      }
      final active = [
        for (final active in await _plugin.getActiveNotifications())
          if (active.channelId == _channel) active,
      ];
      final left = <String?>{};
      for (final shown in active) {
        final id = shown.id;
        if (id == null || _isSummary(shown)) continue;
        if (ids.contains(id)) {
          await _plugin.cancel(id: id, tag: shown.tag);
        } else {
          left.add(shown.groupKey);
        }
      }
      // Android keeps a group's summary after its last notification.
      for (final shown in active) {
        if (_isSummary(shown) && !left.contains(shown.groupKey)) {
          await _plugin.cancel(id: shown.id!, tag: shown.tag);
        }
      }
    } on Exception {
      // They stay until the user dismisses them.
    }
  }

  bool _isSummary(ActiveNotification shown) => switch (shown.groupKey) {
    final group? => shown.id == _summaryIdOf(group),
    null => false,
  };

  @override
  Future<void> show(ShownNotification notification) async {
    final text = notification.text;
    final platform = defaultTargetPlatform;
    final android = platform == TargetPlatform.android;
    final picture = notification.picture;
    final pictureFile = picture == null || android
        ? null
        : await _pictureFile(notification.id, picture);
    final body = android || text.lines.isEmpty
        ? text.body
        : text.lines.join('\n');
    final type = notification.payload.type;
    if (android) await _createChannel();
    await _plugin.show(
      id: notification.id,
      title: text.title,
      body: _bodyMarkup && body != null ? _escapeMarkup(body) : body,
      payload: platform == TargetPlatform.windows
          ? windowsLaunch(notification.id, notification.payload)
          : jsonEncode(notification.payload.toJson()),
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          _channel,
          _l10n().notificationChannel,
          importance: Importance.high,
          priority: Priority.high,
          category: type == PayloadType.mail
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
            for (final action in notification.actions)
              AndroidNotificationAction(action.id, _titleOf(action)),
          ],
        ),
        macOS: DarwinNotificationDetails(
          subtitle: text.subtitle,
          threadIdentifier: notification.group,
          categoryIdentifier: _categoryOf(notification.actions),
          attachments: [
            if (pictureFile != null) DarwinNotificationAttachment(pictureFile),
          ],
        ),
        linux: LinuxNotificationDetails(
          icon: pictureFile == null ? null : FilePathLinuxIcon(pictureFile),
          category: switch (type) {
            PayloadType.mail => LinuxNotificationCategory.emailArrived,
            PayloadType.dm => LinuxNotificationCategory.imReceived,
            _ => null,
          },
          actions: [
            for (final action in notification.actions)
              LinuxNotificationAction(key: action.id, label: _titleOf(action)),
          ],
        ),
        windows: WindowsNotificationDetails(
          subtitle: text.subtitle,
          images: [
            if (pictureFile != null)
              WindowsImage(
                Uri.file(pictureFile),
                altText: '',
                placement: WindowsImagePlacement.appLogoOverride,
                crop: WindowsImageCrop.circle,
              ),
          ],
          actions: [
            for (final action in notification.actions)
              WindowsAction(
                content: _titleOf(action),
                arguments: windowsLaunch(
                  notification.id,
                  notification.payload,
                  action,
                ),
              ),
          ],
        ),
      ),
    );
    _posted[notification.id] = DateTime.now();
    // Android before 16 bundles a group only under a summary of its own.
    if (android) await _showSummary(notification);
  }

  Future<void> _showSummary(ShownNotification notification) => _plugin.show(
    id: _summaryIdOf(notification.group),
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

  /// Computers take a notification's picture from a file. macOS moves it
  /// into its own store, Linux and Windows read it where it is: a week later,
  /// it goes.
  Future<String?> _pictureFile(int id, Uint8List picture) async {
    try {
      final directory = Directory(
        '${(await getTemporaryDirectory()).path}/notification-pictures',
      );
      await directory.create(recursive: true);
      final weekAgo = DateTime.now().subtract(const Duration(days: 7));
      await for (final old in directory.list()) {
        if ((await old.stat()).modified.isBefore(weekAgo)) await old.delete();
      }
      final file = File(
        '${directory.path}/$id-${DateTime.now().microsecondsSinceEpoch}.png',
      );
      await file.writeAsBytes(picture);
      return file.path;
    } on Exception {
      return null;
    }
  }

  String _titleOf(NotificationAction action) => switch (action) {
    NotificationAction.muteAccount => _l10n().muteAccountAction,
    NotificationAction.muteThread => _l10n().muteThreadAction,
    NotificationAction.delete => _l10n().deleteMessageAction,
    NotificationAction.remove => _l10n().removeAction,
    NotificationAction.reportSpam => _l10n().reportSpamAction,
  };
}

/// What a Windows notification, or one of its actions, hands back when
/// clicked: Windows keeps nothing else of it.
String windowsLaunch(int id, Payload payload, [NotificationAction? action]) =>
    jsonEncode({'id': id, 'action': ?action?.id, 'payload': payload.toJson()});

int _summaryIdOf(String group) => (group.hashCode ^ 0x5a5a5a5a) & 0x7fffffff;

/// The app's icon, in notifications on Linux and Windows.
const _appIcon = 'assets/icon/app.png';

/// The path of a Flutter asset in a Windows or Linux build.
String _bundled(String asset) => [
  File(Platform.resolvedExecutable).parent.path,
  'data',
  'flutter_assets',
  ...asset.split('/'),
].join(Platform.pathSeparator);

String _escapeMarkup(String text) => text
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;');

String? _categoryOf(List<NotificationAction> actions) =>
    actions.isEmpty ? null : actions.map((action) => action.id).join('+');
