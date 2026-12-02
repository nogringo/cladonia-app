import 'package:cladonia/device/device_service.dart';
import 'package:cladonia/device/device_store.dart';
import 'package:cladonia/device/this_device.dart';
import 'package:cladonia/history/seen_mark.dart';
import 'package:cladonia/protocol/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../support/fake_server.dart';

void main() {
  late DeviceStore store;
  late SeenMark seen;
  final noon = DateTime.utc(2026, 12, 2, 12);

  setUp(() {
    store = DeviceStore(secrets: MemoryStore(), data: MemoryStore());
    seen = SeenMark(
      DeviceService(
        store,
        client: http.Client(),
        device: const ThisDevice(platform: DevicePlatform.macos, name: 'Mac'),
      ),
    );
  });

  test('nothing is new on a first launch', () async {
    await seen.load();

    expect(seen.isNew(noon), isFalse);
  });

  test('what arrived after the user left is new once they come back', () async {
    await seen.load();
    await seen.leave(noon);
    expect(seen.isNew(noon.add(const Duration(minutes: 1))), isFalse);

    seen.back();

    expect(seen.isNew(noon), isFalse);
    expect(seen.isNew(noon.add(const Duration(minutes: 1))), isTrue);
    expect(await store.seenUpTo(), noon);
  });

  test('the mark is kept across launches, and never goes back', () async {
    await store.saveSeenUpTo(noon);
    await seen.load();
    await seen.leave(noon.subtract(const Duration(hours: 1)));
    await seen.leave(null);

    expect(seen.isNew(noon.add(const Duration(seconds: 1))), isTrue);
    expect(await store.seenUpTo(), noon);
  });
}
