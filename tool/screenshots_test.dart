// Renders the Zapstore screenshots from demo data:
// flutter test tool/screenshots_test.dart
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:cladonia/device/device_store.dart';
import 'package:cladonia/profiles/profile.dart';
import 'package:cladonia/protocol/models.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../test/support/app_harness.dart';
import '../test/support/fake_server.dart';

// The Cladonia_Screenshots emulator's screen, like the shade's screenshot.
const _pixelRatio = 2.625;
final _phone = const Size(1080, 2424) / _pixelRatio;

final _lena = 'a1' * 32;
final _maps = 'b2' * 32;
final _spam = 'c3' * 32;

const _ntfy = 'io.heckel.ntfy';

void main() {
  setUpAll(() async {
    WidgetsApp.debugAllowBannerOverride = false;
    // Tests render every font as boxes until the real ones are loaded.
    final manifest = jsonDecode(
      await rootBundle.loadString('FontManifest.json'),
    ) as List<dynamic>;
    for (final family in manifest.cast<Map<String, dynamic>>()) {
      final loader = FontLoader(family['family'] as String);
      for (final font in family['fonts'] as List<dynamic>) {
        loader.addFont(rootBundle.load(font['asset'] as String));
      }
      await loader.load();
    }
  });

  Future<void> shoot(WidgetTester tester, String name) async {
    await tester.pumpAndSettle();
    final layer = tester.binding.renderViews.first.debugLayer! as OffsetLayer;
    await tester.runAsync(() async {
      final image = await layer.toImage(
        Offset.zero & _phone,
        pixelRatio: _pixelRatio,
      );
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      await File('docs/screenshots/$name.png')
          .writeAsBytes(png!.buffer.asUint8List());
    });
  }

  AppHarness phone(WidgetTester tester) {
    tester.view
      ..physicalSize = _phone
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    return AppHarness(
      background: FakeBackground()
        ..optimized = false
        ..appNames[_ntfy] = 'ntfy',
      distributor: FakeDistributor()
        ..packages = [_ntfy]
        ..inUse = _ntfy,
    );
  }

  Future<AppHarness> paired(WidgetTester tester) async {
    final app = phone(tester);
    await app.store.savePairing(
      Pairing(
        origin: Uri.parse('https://cladonia.net'),
        deviceId: 7,
        credential: 'secret',
        keys: [_lena, _maps],
      ),
    );
    final profiles = {
      _lena: const Profile(name: 'Lena'),
      _maps: const Profile(name: 'Ridgeline Maps'),
      _spam: const Profile(name: 'Free Sats Bot'),
    };
    await app.store.saveProfiles(profiles);
    app.profiles.profiles.addAll(profiles);
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    app.server
      ..on(
        'GET /api/device/notifications',
        (_) => json({'notifications': _history(now)}),
      )
      ..on(
        'GET /api/device/keys/$_lena/settings',
        (_) => json({
          'replies': true,
          'mentions': true,
          'reactions': true,
          'reposts': false,
          'zaps': true,
          'direct_messages': true,
          'senders': 'trusted',
          'max_p_tags': 20,
        }),
      )
      ..on(
        'GET /api/device/keys/$_lena/mutes',
        (_) => json({
          'mutes': [
            {'kind': 'account', 'target': _spam, 'created_at': now - 86400},
          ],
        }),
      )
      ..on(
        'GET /api/device/keys/$_lena/devices',
        (_) => json({
          'devices': [
            {
              'id': 7,
              'name': 'Pixel 9',
              'platform': 'android',
              'channel': 'unifiedpush',
              'paired_at': now - 20 * 86400,
              'seen_at': now,
            },
            {
              'id': 9,
              'name': 'MacBook Air',
              'platform': 'macos',
              'channel': 'connection',
              'paired_at': now - 12 * 86400,
              'seen_at': now - 3600,
            },
          ],
        }),
      );
    return app;
  }

  testWidgets('home', (tester) async {
    final app = await paired(tester);
    await app.store.saveSeenUpTo(
      DateTime.now().subtract(const Duration(minutes: 20)).toUtc(),
    );
    await app.start(tester);
    await shoot(tester, 'home');
  });

  testWidgets('account settings', (tester) async {
    final app = await paired(tester);
    await app.start(tester);
    await tester.tap(find.byTooltip('Accounts'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lena'));
    await shoot(tester, 'account-settings');
  });

  testWidgets('delivery', (tester) async {
    final app = await paired(tester);
    await app.start(tester);
    app.channels.channel.value = Channel.unifiedpush;
    app.delivery.lastArrival.value = DateTime.now().subtract(
      const Duration(minutes: 2),
    );
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delivery'));
    await shoot(tester, 'delivery');
  });

  testWidgets('log in', (tester) async {
    final app = phone(tester);
    app.signers.signerAppInstalled = true;
    await app.start(tester);
    await tester.tap(find.text('Log in'));
    await shoot(tester, 'log-in');
  });
}

List<Map<String, Object?>> _history(int now) {
  var id = 0;
  Map<String, Object?> row(
    String key,
    String type, {
    required int minutesAgo,
    String? name,
    String? content,
    int? sats,
    String? thread,
  }) {
    id++;
    final at = now - minutesAgo * 60;
    return {
      'id': 100 - id,
      'created_at': at,
      'body': {
        'v': 1,
        'keys': [key],
        'type': type,
        'at': at,
        'id': id.toRadixString(16).padLeft(64, '0'),
        'thread': ?thread,
        'name': ?name,
        'content': ?content,
        'amount_msat': ?(sats == null ? null : sats * 1000),
        'link': 'nostr:nevent1demo',
      },
    };
  }

  return [
    row(
      _lena,
      'reply',
      minutesAgo: 2,
      name: 'Jonas',
      content:
          'Great write-up. The part about relays finally made it click for me.',
    ),
    row(
      _lena,
      'zap',
      minutesAgo: 14,
      name: 'Maya',
      sats: 2100,
      content: 'Thanks for the trail map!',
    ),
    row(_lena, 'dm', minutesAgo: 38),
    row(
      _maps,
      'mention',
      minutesAgo: 65,
      name: 'Theo',
      content: 'Heading up the ridge on Saturday with the new map. Who is in?',
    ),
    // Tests have no emoji font.
    for (final (minutesAgo, name) in [
      (110, 'Inès'),
      (125, 'Noor'),
      (150, 'Felix'),
      (160, 'Ava'),
    ])
      row(
        _lena,
        'reaction',
        minutesAgo: minutesAgo,
        name: name,
        content: '+',
        thread: 'd4' * 32,
      ),
    row(_maps, 'repost', minutesAgo: 190, name: 'Sam'),
    row(
      _maps,
      'reply',
      minutesAgo: 300,
      name: 'Ana',
      content: 'Do you ship the paper edition to Portugal?',
    ),
    row(_lena, 'zap', minutesAgo: 420, name: 'Kofi', sats: 500),
  ];
}
