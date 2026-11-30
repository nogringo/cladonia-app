import 'dart:async';
import 'dart:ui';

import 'package:dostr_core/dostr_core.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'accounts/accounts_controller.dart';
import 'app.dart';
import 'delivery/android_background.dart';
import 'delivery/delivery_controller.dart';
import 'delivery/notification_actions.dart';
import 'delivery/notifier.dart';
import 'delivery/unified_push.dart';
import 'desktop/mac_shell.dart';
import 'desktop/unread.dart';
import 'device/device_service.dart';
import 'device/device_store.dart';
import 'device/this_device.dart';
import 'history/history_cache.dart';
import 'history/history_controller.dart';
import 'l10n/system_locale.dart';
import 'profiles/profile_source.dart';
import 'protocol/payload.dart';
import 'protocol/server.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  final android = defaultTargetPlatform == TargetPlatform.android;
  // UnifiedPush starts the app this way to deliver a message while it is
  // closed: no window, and no request but what the message needs.
  final background = args.contains('--unifiedpush-bg');
  final parts = await _Parts.create(window: !background);
  if (background) {
    await parts.accounts.load(refresh: false);
    await parts
        .delivery(
          distributor: android ? UnifiedPushDistributor() : null,
          interactive: false,
        )
        .listen();
    return;
  }
  final history = HistoryController(
    accounts: parts.accounts,
    device: parts.device,
    cache: FileHistoryCache(),
  );
  final service = android
      ? AndroidBackgroundChannel(systemLocalizations)
      : null;
  final mac = defaultTargetPlatform == TargetPlatform.macOS ? MacShell() : null;
  final unread = Unread();
  final delivery = parts.delivery(
    distributor: android ? UnifiedPushDistributor() : null,
    background: service,
    interactive: true,
    onReceived: (payload) {
      history.received(payload);
      unread.received(
        payload,
        inFront:
            WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed,
      );
    },
  );
  service?.listen(
    onReceived: (payload) => unawaited(delivery.forwarded(payload)),
  );
  if (mac != null) _showInMenuBar(mac, unread, delivery);
  await delivery.start();
  unawaited(history.start());
  unawaited(parts.accounts.load());
  runApp(
    CladoniaApp(
      accounts: parts.accounts,
      delivery: delivery,
      history: history,
      loginItem: mac,
      onLink: mac == null ? null : () => unawaited(mac.showWindow()),
    ),
  );
}

void _showInMenuBar(MacShell mac, Unread unread, DeliveryController delivery) {
  final l10n = systemLocalizations();
  unawaited(
    mac.setTexts(
      open: l10n.menuOpen,
      openAtLogin: l10n.openAtLogin,
      quit: l10n.menuQuit,
    ),
  );
  void show() => unawaited(
    mac.showUnread(
      unread.value,
      systemLocalizations().unreadLabel(unread.value),
    ),
  );
  unread.addListener(show);
  show();
  // Kept for the life of the app, like the window it follows.
  AppLifecycleListener(onResume: unread.seen);
  mac.listen(onWake: delivery.woke);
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
    ..listen(onReload: () => accounts.load(refresh: false));
  accounts.addListener(() {
    if (accounts.loaded && accounts.pairing == null) unawaited(service.stop());
  });
  await parts.delivery(interactive: false, onReceived: service.forward).start();
  await accounts.load();
}

class _Parts {
  _Parts(this.device, this.accounts, this.notifier);

  /// Without the app's [window], taps on notifications are left to it.
  static Future<_Parts> create({required bool window}) async {
    final store = DeviceStore(KeychainStore());
    final device = DeviceService(
      store,
      client: http.Client(),
      device: await ThisDevice.describe(),
    );
    final relays = RelayManager(
      nostrTransportFactory: webSocketTransportFactory(),
    );
    final accounts = AccountsController(
      device: device,
      store: store,
      profileSource: (origin) => RelayProfileSource(relays, [
        ServerAddresses.of(origin).relay.toString(),
        ...profileRelays,
      ]),
    );
    final notifier = SystemNotifier(systemLocalizations());
    await notifier.initialize(
      onChoice: (choice) {
        if (!window) return;
        if (choice.mute == null) {
          unawaited(openEventLink(choice.payload.link));
        } else {
          // macOS: Android runs actions in notificationActionInBackground.
          unawaited(
            muteFromNotification(
              choice,
              device: device,
              notifier: notifier,
              l10n: systemLocalizations(),
            ),
          );
        }
      },
      inBackground: notificationActionInBackground,
    );
    return _Parts(device, accounts, notifier);
  }

  final DeviceService device;
  final AccountsController accounts;
  final SystemNotifier notifier;

  DeliveryController delivery({
    Distributor? distributor,
    AndroidBackground? background,
    required bool interactive,
    void Function(Payload payload)? onReceived,
  }) => DeliveryController(
    accounts: accounts,
    device: device,
    notifier: notifier,
    l10n: systemLocalizations,
    distributor: distributor,
    background: background,
    interactive: interactive,
    onReceived: onReceived,
  );
}
