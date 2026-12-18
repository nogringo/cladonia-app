import 'dart:async';
import 'dart:ui';

import 'package:dostr_core/dostr_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'accounts/accounts_controller.dart';
import 'admin/admin_controller.dart';
import 'delivery/relay_lists.dart';
import 'delivery/relay_lists_controller.dart';
import 'app.dart';
import 'delivery/android_background.dart';
import 'delivery/channel_controller.dart';
import 'delivery/delivery_controller.dart';
import 'delivery/notification_actions.dart';
import 'delivery/notifier.dart';
import 'delivery/pictures.dart';
import 'delivery/seen.dart';
import 'delivery/seen_report.dart';
import 'delivery/unified_push.dart';
import 'desktop/desktop_shell.dart';
import 'desktop/unread.dart';
import 'device/device_service.dart';
import 'device/device_store.dart';
import 'device/this_device.dart';
import 'history/history_cache.dart';
import 'history/history_controller.dart';
import 'history/seen_mark.dart';
import 'joining/joining_controller.dart';
import 'login/signers.dart';
import 'messages/direct_messages.dart';
import 'messages/moderation.dart';
import 'opening/event_opener.dart';
import 'profiles/profile_source.dart';
import 'protocol/models.dart';
import 'protocol/payload.dart';
import 'protocol/server.dart';
import 'settings/language_setting.dart';
import 'settings/pictures_setting.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  final android = defaultTargetPlatform == TargetPlatform.android;
  // UnifiedPush starts the app this way to deliver a message while it is
  // closed: no window, and no request but what the message needs.
  final background = args.contains('--unifiedpush-bg');
  final shell = switch (defaultTargetPlatform) {
    TargetPlatform.macOS ||
    TargetPlatform.windows ||
    TargetPlatform.linux => DesktopShell(),
    _ => null,
  };
  final parts = await _Parts.create(window: !background, shell: shell);
  if (background) {
    await parts.accounts.load(refresh: false);
    await parts
        .delivery(
          distributor: android ? UnifiedPushDistributor() : null,
          interactive: false,
        )
        .channels
        .listen();
    return;
  }
  final history = HistoryController(
    accounts: parts.accounts,
    device: parts.device,
    cache: FileHistoryCache(),
    messages: parts.messages,
  );
  parts.deleted.listen(history.hide);
  final joining = JoiningController(
    accounts: parts.accounts,
    device: parts.device,
  );
  final admin = AdminController(
    accounts: parts.accounts,
    device: parts.device,
    joining: joining,
  );
  final lists = RelayListsController(
    accounts: parts.accounts,
    device: parts.device,
    joining: joining,
    lists: parts.lists,
  );
  final language = parts.language;
  final service = android ? AndroidBackgroundChannel(language.texts) : null;
  final unread = Unread();
  final (:delivery, :channels) = parts.delivery(
    distributor: android ? UnifiedPushDistributor() : null,
    background: service,
    interactive: true,
    onReceived: (payload) {
      history.received(payload);
      joining.received(payload);
      admin.received(payload);
      unread.received(
        payload,
        inFront:
            WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed,
      );
    },
    onSeen: unread.seenElsewhere,
  );
  service?.listen(
    onReceived: (payload) => unawaited(delivery.forwarded(payload)),
  );
  language.addListener(() {
    unawaited(parts.notifier.relabel());
    unawaited(channels.languageChanged());
  });
  final titleBar =
      shell != null && defaultTargetPlatform == TargetPlatform.macOS
      ? ValueNotifier(await shell.titleBarHeight())
      : null;
  if (shell != null) _showInShell(shell, unread, channels, language, titleBar);
  final pictures = PicturesSetting(parts.device);
  await pictures.load();
  final loginItem = shell == null ? null : LoginItemSetting(shell);
  await loginItem?.load();
  final seen = SeenMark(parts.device);
  await seen.load();
  await delivery.loadArrival();
  await channels.start();
  unawaited(history.start());
  unawaited(parts.accounts.load());
  runApp(
    CladoniaApp(
      accounts: parts.accounts,
      delivery: delivery,
      channels: channels,
      history: history,
      seen: seen,
      joining: joining,
      admin: admin,
      lists: lists,
      adminTaps: parts.adminTaps,
      opener: parts.opener!,
      moderation: parts.moderation,
      pictures: pictures,
      language: language,
      loginItem: loginItem,
      titleBar: titleBar,
      onLink: shell == null ? null : () => unawaited(shell.showWindow()),
    ),
  );
}

void _showInShell(
  DesktopShell shell,
  Unread unread,
  ChannelController channels,
  LanguageSetting language,
  ValueNotifier<double>? titleBar,
) {
  void sendTexts() {
    final l10n = language.texts();
    unawaited(
      shell.setTexts(
        open: l10n.menuOpen,
        openAtLogin: l10n.openAtLogin,
        quit: l10n.menuQuit,
      ),
    );
  }

  void show() => unawaited(
    shell.showUnread(unread.value, language.texts().unreadLabel(unread.value)),
  );
  sendTexts();
  show();
  unread.addListener(show);
  language
    ..addListener(sendTexts)
    ..addListener(show);
  // Kept for the life of the app, like the window it follows.
  AppLifecycleListener(onResume: unread.seen);
  shell.listen(
    onWake: channels.woke,
    onTitleBar: (height) => titleBar?.value = height,
  );
}

/// The engine of the Android foreground service that keeps the connection
/// while no UnifiedPush distributor is installed.
@pragma('vm:entry-point')
Future<void> connectionMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  final parts = await _Parts.create(window: false);
  final accounts = parts.accounts;
  final service = ConnectionServiceChannel()
    ..listen(
      onReload: () async {
        await parts.language.load();
        await accounts.load(refresh: false);
      },
    );
  accounts.addListener(() {
    if (accounts.loaded && accounts.pairing == null) unawaited(service.stop());
  });
  await parts
      .delivery(interactive: false, onReceived: service.forward)
      .channels
      .start();
  await accounts.load();
}

class _Parts {
  _Parts(
    this.device,
    this.language,
    this.accounts,
    this.notifier,
    this.opener,
    this.adminTaps,
    this.profiles,
    this.moderation,
    this.lists,
    this.deleted,
  );

  /// Without the app's [window], taps on notifications are left to it. On a
  /// computer, a tap with nothing to open shows the window.
  static Future<_Parts> create({
    required bool window,
    DesktopShell? shell,
  }) async {
    final store = DeviceStore.system();
    final thisDevice = await ThisDevice.describe();
    final device = DeviceService(
      store,
      client: http.Client(),
      device: thisDevice,
    );
    final language = LanguageSetting(device);
    await language.load();
    final relays = RelayManager(
      nostrTransportFactory: webSocketTransportFactory(),
    );
    final sources = <Uri, ProfileSource>{};
    ProfileSource profiles(Uri origin) => sources.putIfAbsent(
      origin,
      () => OutboxProfileSource(relays, [
        ServerAddresses.of(origin).relay.toString(),
        ...profileRelays,
      ]),
    );
    final accounts = AccountsController(
      device: device,
      store: store,
      profileSource: profiles,
      signers: Signers(relays),
    );
    final opener = window
        ? await _opener(store, thisDevice.platform, site: () => accounts.origin)
        : null;
    final adminTaps = AdminTaps(device);
    final moderation = RelayModeration(
      device: device,
      signerOf: accounts.signers.of,
      relays: relays,
    );
    final notifier = SystemNotifier(language.texts);
    final deleted = StreamController<String>.broadcast();
    await notifier.initialize(
      onChoice: (choice) {
        if (opener == null) return;
        unawaited(SeenReport(device).notification(choice.payload));
        if (choice.action == null) {
          unawaited(() async {
            if (await adminTaps.take(choice.payload) ||
                !await opener.open(choice.payload)) {
              await shell?.showWindow();
            }
          }());
        } else {
          // On computers: Android runs actions in
          // notificationActionInBackground.
          unawaited(() async {
            final done = await actOnNotification(
              choice,
              device: device,
              notifier: notifier,
              l10n: language.texts(),
              moderation: moderation,
            );
            if (done && choice.action!.takesOut) {
              deleted.add(choice.payload.id!);
            }
          }());
        }
      },
      inBackground: notificationActionInBackground,
    );
    return _Parts(
      device,
      language,
      accounts,
      notifier,
      opener,
      adminTaps,
      profiles,
      moderation,
      OutboxRelayLists(
        relays: relays,
        signerOf: accounts.signers.of,
        client: http.Client(),
      ),
      deleted.stream,
    );
  }

  static Future<EventOpener> _opener(
    DeviceStore store,
    DevicePlatform platform, {
    required Uri? Function() site,
  }) async {
    // Windows and Linux have no native side for these yet.
    final channel = switch (platform) {
      DevicePlatform.android => 'cladonia/background',
      DevicePlatform.macos => 'cladonia/desktop',
      _ => null,
    };
    final opener = EventOpener(
      store: store,
      clients: await loadClients(rootBundle),
      platform: platform,
      nostrApp: channel == null ? null : PlatformNostrApp(channel),
      apps: channel == null ? null : PlatformApps(channel),
      site: site,
    );
    await opener.load();
    return opener;
  }

  final DeviceService device;
  final LanguageSetting language;
  final AccountsController accounts;
  final SystemNotifier notifier;

  /// Set with the app's window.
  final EventOpener? opener;
  final AdminTaps adminTaps;
  final ProfileSource Function(Uri origin) profiles;
  final Moderation moderation;
  final RelayLists lists;

  /// The events deleted or removed from a notification, for the list to
  /// leave out.
  final Stream<String> deleted;

  ({DeliveryController delivery, ChannelController channels}) delivery({
    Distributor? distributor,
    AndroidBackground? background,
    required bool interactive,
    void Function(Payload payload)? onReceived,
    void Function(Seen seen)? onSeen,
  }) {
    final delivery = DeliveryController(
      accounts: accounts,
      device: device,
      notifier: notifier,
      l10n: language.texts,
      onReceived: onReceived,
      onSeen: onSeen,
      pictures: NetworkPictures(http.Client()),
      messages: messages,
    );
    final channels = ChannelController(
      accounts: accounts,
      device: device,
      onMessage: delivery.received,
      distributor: distributor,
      background: background,
      interactive: interactive,
      onCatchUp: delivery.catchUp,
      onPaired: interactive
          ? () => unawaited(notifier.requestPermission())
          : null,
    );
    return (delivery: delivery, channels: channels);
  }

  late final messages = DirectMessages(
    device: device,
    signerOf: accounts.signers.of,
    profiles: profiles,
  );
}
