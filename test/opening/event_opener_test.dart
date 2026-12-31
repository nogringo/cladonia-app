import 'package:cladonia/device/device_store.dart';
import 'package:cladonia/opening/event_opener.dart';
import 'package:cladonia/profiles/profile.dart';
import 'package:cladonia/opening/event_ref.dart';
import 'package:cladonia/protocol/models.dart';
import 'package:cladonia/protocol/payload.dart';
import 'package:dostr_nip19/dostr_nip19.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/app_harness.dart';
import '../support/fake_server.dart';

final _id = 'ab' * 32;
final _nevent = Nevent(
  eventId: _id,
  relays: ['wss://relay.cladonia.net'],
  author: 'cd' * 32,
  kind: 1,
).encode();
final _note = Note(_id).encode();
final _naddr = Naddr(
  identifier: 'lichens',
  pubkey: 'cd' * 32,
  kind: 30023,
  relays: ['wss://relay.example.com'],
).encode();

Payload _payload(PayloadType type, {String? link}) => Payload(
  version: 1,
  keys: ['aa' * 32],
  type: type,
  at: DateTime.utc(2026, 11, 30),
  id: _id,
  link: link,
);

class _FakeApps implements InstalledApps {
  _FakeApps(this.installed);

  final Set<String> installed;
  final opened = <String>[];

  @override
  Future<bool> open(List<String> ids) async {
    final id = ids.where(installed.contains).firstOrNull;
    if (id == null) return false;
    opened.add(id);
    return true;
  }
}

void main() {
  late DeviceStore store;
  late FakeNostrApp nostrApp;
  late FakeLauncher launcher;

  setUp(() {
    store = DeviceStore(secrets: MemoryStore(), data: MemoryStore());
    nostrApp = FakeNostrApp();
    launcher = FakeLauncher();
  });

  Future<EventOpener> opener({
    DevicePlatform platform = DevicePlatform.macos,
    InstalledApps? apps,
    Uri? site,
  }) async {
    final opener = EventOpener(
      store: store,
      clients: testClients,
      platform: platform,
      nostrApp: nostrApp,
      apps: apps,
      site: () => site,
      launch: launcher.call,
    );
    await opener.load();
    return opener;
  }

  group('EventRef', () {
    test('keeps the hints of an nevent', () {
      final event = EventRef.parse('nostr:$_nevent')!;
      expect(event.hex, _id);
      expect(event.nevent, _nevent);
      expect(event.note, _note);
      expect(event.uri, 'nostr:$_nevent');
    });

    test('turns a note into an nevent', () {
      final event = EventRef.parse('nostr:$_note')!;
      expect(event.hex, _id);
      expect(Nevent.decode(event.nevent).eventId, _id);
    });

    test('fills every placeholder', () {
      final event = EventRef.parse(_nevent)!;
      expect(event.fill('x:{nevent}/{note}/{hex}'), 'x:$_nevent/$_note/$_id');
    });

    test('refuses what is not an event', () {
      expect(EventRef.parse('nostr:${Npub('cd' * 32).encode()}'), isNull);
      expect(EventRef.parse('https://example.com'), isNull);
    });
  });

  test('defaults to the app that claims nostr: links', () async {
    nostrApp.installed = 'Damus';
    final open = await opener();
    expect(open.choice, const SystemChoice());
    expect(open.systemApp, 'Damus');

    expect(await open.openEvent('nostr:$_nevent'), isTrue);
    expect(launcher.launched.single.toString(), 'nostr:$_nevent');
  });

  test('without such an app, defaults to the web viewer', () async {
    final open = await opener();
    expect(open.choice, const ClientChoice('njump'));

    await open.openEvent('nostr:$_note');
    expect(
      launcher.launched.single,
      Uri.parse('https://njump.me/${EventRef.parse(_note)!.nevent}'),
    );
  });

  test('the system choice falls back to the web viewer', () async {
    final open = await opener();
    await open.choose(const SystemChoice());
    launcher.refused.add('nostr');

    expect(await open.openEvent('nostr:$_nevent'), isTrue);
    expect(launcher.launched.single.host, 'njump.me');
  });

  test("a client's app comes before its website", () async {
    final open = await opener();
    await open.choose(const ClientChoice('native'));

    await open.openEvent('nostr:$_nevent');
    expect(launcher.launched.last.toString(), 'native:nostr:$_nevent');

    launcher.refused.add('native');
    await open.openEvent('nostr:$_nevent');
    expect(launcher.launched.last, Uri.parse('https://native.example/$_id'));

    launcher.refused.add('native.example');
    await open.openEvent('nostr:$_nevent');
    expect(launcher.launched.last.host, 'njump.me');
  });

  test('a web client gets the form its format asks for', () async {
    final open = await opener();
    await open.choose(const ClientChoice('web'));

    await open.open(_payload(PayloadType.reply, link: 'nostr:$_nevent'));
    expect(launcher.launched.single, Uri.parse('https://web.example/e/$_note'));
  });

  test('a custom format opens what it makes', () async {
    final open = await opener();
    await open.choose(
      const CustomChoice(event: 'https://mine.example/?id={hex}'),
    );

    await open.openEvent('nostr:$_nevent');
    expect(
      launcher.launched.single,
      Uri.parse('https://mine.example/?id=$_id'),
    );
  });

  group('a private message', () {
    test("opens the client's messages", () async {
      final open = await opener();
      await open.choose(const ClientChoice('web'));

      expect(open.opensMessages, isTrue);
      expect(await open.open(_payload(PayloadType.dm)), isTrue);
      expect(
        launcher.launched.single,
        Uri.parse('https://web.example/messages'),
      );
    });

    test('opens the client itself without a messages link', () async {
      final open = await opener();
      await open.choose(const ClientChoice('native'));

      expect(open.opensMessages, isTrue);
      await open.open(_payload(PayloadType.dm));
      expect(launcher.launched.single.toString(), 'native:');
    });

    test('opens the app that claims nostr: links', () async {
      nostrApp.installed = 'Damus';
      final open = await opener();

      expect(open.opensMessages, isTrue);
      expect(await open.open(_payload(PayloadType.dm)), isTrue);
      expect(await open.open(_payload(PayloadType.dmReaction)), isTrue);
      expect(nostrApp.opened, 2);
      expect(launcher.launched, isEmpty);
    });

    test('opens nothing in the web viewer', () async {
      final open = await opener();

      expect(open.opensMessages, isFalse);
      expect(await open.open(_payload(PayloadType.dm)), isFalse);
      expect(launcher.launched, isEmpty);
    });

    test('opens the custom messages link', () async {
      final open = await opener();
      await open.choose(
        const CustomChoice(event: 'https://mine.example/{hex}'),
      );
      expect(open.opensMessages, isFalse);

      await open.choose(
        const CustomChoice(
          event: 'https://mine.example/{hex}',
          messages: 'https://mine.example/dm',
        ),
      );
      expect(open.opensMessages, isTrue);
      await open.open(_payload(PayloadType.dm));
      expect(launcher.launched.single, Uri.parse('https://mine.example/dm'));
    });
  });

  group('an email', () {
    test('opens Nmail when it is installed', () async {
      final apps = _FakeApps({'org.nostrmail.app.foss'});
      final open = await opener(apps: apps);

      expect(await open.open(_payload(PayloadType.mail)), isTrue);
      expect(apps.opened, ['org.nostrmail.app.foss']);
      expect(launcher.launched, isEmpty);
    });

    test('opens Nmail on the web otherwise', () async {
      final open = await opener(apps: _FakeApps({}));

      expect(await open.open(_payload(PayloadType.mail)), isTrue);
      expect(launcher.launched.single, Uri.parse('https://app.nostrmail.org'));
    });
  });

  test("an access request opens the website's administration page", () async {
    final open = await opener(site: Uri.parse('https://cladonia.net'));
    expect(await open.open(_payload(PayloadType.request)), isTrue);
    expect(
      launcher.launched.single,
      Uri.parse('https://cladonia.net/account/admin'),
    );

    final unpaired = await opener();
    expect(await unpaired.open(_payload(PayloadType.request)), isFalse);
  });

  test("a request a member can sponsor opens the website's page", () async {
    final open = await opener(site: Uri.parse('https://cladonia.net'));
    expect(await open.open(_payload(PayloadType.vouch)), isTrue);
    expect(
      launcher.launched.single,
      Uri.parse('https://cladonia.net/account/sponsorship'),
    );
  });

  group('a profile', () {
    final npub = npubOf('cd' * 32);

    test('opens in the app that claims nostr: links', () async {
      nostrApp.installed = 'Damus';
      final open = await opener();
      expect(await open.openProfile('cd' * 32), isTrue);
      expect(launcher.launched.single.toString(), 'nostr:$npub');
    });

    test('opens on the web viewer otherwise', () async {
      final open = await opener();
      await open.choose(const ClientChoice('web'));
      expect(await open.openProfile('cd' * 32), isTrue);
      expect(launcher.launched.single, Uri.parse('https://njump.me/$npub'));
    });
  });

  test('a summary opens nothing', () async {
    final open = await opener();
    expect(await open.open(_payload(PayloadType.summary)), isFalse);
    expect(launcher.launched, isEmpty);
  });

  test('the choice stays on the device', () async {
    final first = await opener();
    await first.choose(
      const CustomChoice(
        event: 'https://mine.example/{nevent}',
        messages: 'https://mine.example/dm',
      ),
    );

    final next = await opener();
    expect(
      next.choice,
      const CustomChoice(
        event: 'https://mine.example/{nevent}',
        messages: 'https://mine.example/dm',
      ),
    );
  });

  test('a client gone from the list falls back to the default', () async {
    await store.saveOpenChoice(const ClientChoice('gone').toJson());
    expect((await opener()).choice, const ClientChoice('njump'));
  });

  test('Android leaves the choice to the system', () async {
    await store.saveOpenChoice(const ClientChoice('web').toJson());
    final open = await opener(platform: DevicePlatform.android);

    expect(open.choosable, isFalse);
    expect(open.choice, const SystemChoice());
    expect(open.opensMessages, isTrue);
    await open.openEvent('nostr:$_nevent');
    expect(launcher.launched.single.toString(), 'nostr:$_nevent');
  });

  group('an article', () {
    test('opens by its address in the app that claims nostr: links', () async {
      nostrApp.installed = 'Damus';
      final open = await opener();

      expect(
        await open.open(_payload(PayloadType.article, link: 'nostr:$_naddr')),
        isTrue,
      );
      expect(launcher.launched.single.toString(), 'nostr:$_naddr');
    });

    test('opens in a client that shows articles', () async {
      final open = await opener();
      await open.choose(const ClientChoice('web'));

      await open.openEvent('nostr:$_naddr');
      expect(
        launcher.launched.single,
        Uri.parse('https://web.example/a/$_naddr'),
      );
    });

    test('opens on the web viewer when the client shows none', () async {
      final open = await opener();
      await open.choose(const ClientChoice('native'));

      expect(await open.openEvent('nostr:$_naddr'), isTrue);
      expect(launcher.launched.single, Uri.parse('https://njump.me/$_naddr'));
    });

    test('follows the custom link that names one', () async {
      final open = await opener();
      await open.choose(const CustomChoice(event: 'mine:{hex}'));
      await open.openEvent('nostr:$_naddr');
      expect(launcher.launched.single.host, 'njump.me');

      await open.choose(
        const CustomChoice(event: 'mine:{hex}', article: 'mine:a/{naddr}'),
      );
      await open.openEvent('nostr:$_naddr');
      expect(launcher.launched.last.toString(), 'mine:a/$_naddr');
      expect((await opener()).choice, open.choice);
    });
  });

  group('a live', () {
    final naddr = Naddr(
      identifier: 'walk',
      pubkey: 'cd' * 32,
      kind: 30311,
      relays: ['wss://relay.example.com'],
    ).encode();

    test('opens by its address in the app that claims nostr: links', () async {
      nostrApp.installed = 'Damus';
      final open = await opener();

      expect(
        await open.open(_payload(PayloadType.live, link: 'nostr:$naddr')),
        isTrue,
      );
      expect(launcher.launched.single.toString(), 'nostr:$naddr');
    });

    test('opens in a client that plays lives', () async {
      final open = await opener();
      await open.choose(const ClientChoice('web'));

      await open.openEvent('nostr:$naddr');
      expect(
        launcher.launched.single,
        Uri.parse('https://web.example/l/$naddr'),
      );
    });

    test('opens on zap.stream with any other choice', () async {
      final open = await opener();
      for (final choice in const [
        ClientChoice('native'),
        CustomChoice(event: 'mine:{hex}', article: 'mine:a/{naddr}'),
      ]) {
        await open.choose(choice);
        expect(await open.openEvent('nostr:$naddr'), isTrue);
        expect(launcher.launched.last, Uri.parse('https://zap.stream/$naddr'));
      }
    });
  });

  test('lists the clients of the platform, the web viewer first', () {
    expect(
      clientsOn(testClients, DevicePlatform.macos).map((client) => client.id),
      ['njump', 'web', 'native'],
    );
    expect(
      clientsOn(testClients, DevicePlatform.android).map((client) => client.id),
      ['njump', 'web', 'native', 'phone'],
    );
  });
}
