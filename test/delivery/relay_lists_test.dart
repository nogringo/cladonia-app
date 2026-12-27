import 'package:cladonia/delivery/relay_lists.dart';
import 'package:cladonia/login/key_login.dart';
import 'package:cladonia/login/signer_wait.dart';
import 'package:cladonia/messages/moderation.dart';
import 'package:cladonia/profiles/profile.dart';
import 'package:dostr_bip340/dostr_bip340.dart';
import 'package:dostr_core/dostr_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../support/fake_relay.dart';
import '../support/slow_signer.dart';

void main() {
  final me = Bip340Signer(Bip340.generateKeyPair().privateKey);
  final origin = Uri.parse('https://cladonia.net');
  final root = RelayUrl.parse('wss://relay.cladonia.net');
  final mine = KeyRelays(root, me.publicKey);

  Nip01Event list(int kind, List<List<String>> tags, {int createdAt = 100}) =>
      Nip01Event(
        pubkey: me.publicKey,
        kind: kind,
        tags: tags,
        content: '',
        createdAt: createdAt,
      );

  group('namesServer', () {
    test('finds the inbox path or the root among the read relays', () {
      for (final tag in [
        ['r', mine.inbox],
        ['r', mine.inbox, 'read'],
        ['r', 'wss://relay.cladonia.net/'],
      ]) {
        expect(
          namesServer(RelayListKind.relays, list(10002, [tag]), mine),
          isTrue,
          reason: '$tag',
        );
      }
    });

    test('does not count a write relay or another relay', () {
      for (final tag in [
        ['r', mine.inbox, 'write'],
        ['r', 'wss://relay.example.com'],
        ['r', '$root/${npubOf('cd' * 32)}/inbox'],
      ]) {
        expect(
          namesServer(RelayListKind.relays, list(10002, [tag]), mine),
          isFalse,
          reason: '$tag',
        );
      }
    });

    test('finds the DM relay in a kind 10050', () {
      expect(
        namesServer(
          RelayListKind.dm,
          list(10050, [
            ['relay', 'wss://Relay.Cladonia.net/dm/'],
          ]),
          mine,
        ),
        isTrue,
      );
      expect(
        namesServer(
          RelayListKind.dm,
          list(10050, [
            ['relay', 'wss://relay.example.com'],
          ]),
          mine,
        ),
        isFalse,
      );
    });
  });

  group('withRelay', () {
    test('adds a read relay and keeps every other tag', () {
      final current = list(10002, [
        ['r', 'wss://relay.example.com', 'write'],
        ['alt', 'x'],
      ]);
      final next = withRelay(
        RelayListKind.relays,
        current,
        me.publicKey,
        mine.inbox,
        now: DateTime.fromMillisecondsSinceEpoch(50000),
      );
      expect(next.tags, [
        ['r', 'wss://relay.example.com', 'write'],
        ['alt', 'x'],
        ['r', mine.inbox, 'read'],
      ]);
      expect(next.createdAt, 101);
      expect(namesServer(RelayListKind.relays, next, mine), isTrue);
      final draft = ListDraft(
        kind: RelayListKind.relays,
        current: current,
        list: next,
      );
      expect(draft.added, {mine.inbox});
    });

    test('turns a write relay into a relay for both', () {
      final next = withRelay(
        RelayListKind.relays,
        list(10002, [
          ['r', '${mine.inbox}/', 'write'],
        ]),
        me.publicKey,
        mine.inbox,
      );
      expect(next.tags, [
        ['r', mine.inbox],
      ]);
    });

    test('starts a kind 10050 with the DM relay', () {
      final next = withRelay(RelayListKind.dm, null, me.publicKey, mine.dm);
      expect(next.kind, 10050);
      expect(listedRelays(next), [(url: mine.dm, marker: null)]);
    });
  });

  group('OutboxRelayLists', () {
    late RelayManager relays;
    final started = <FakeRelay>[];

    setUp(() {
      relays = RelayManager(nostrTransportFactory: webSocketTransportFactory());
    });

    tearDown(() async {
      await relays.dispose();
      for (final relay in started) {
        await relay.close();
      }
      started.clear();
    });

    Future<FakeRelay> relay(
      List<Nip01Event> events, {
      bool auth = false,
      bool silent = false,
    }) async {
      final relay = await FakeRelay.start(events, auth: auth, silent: silent);
      started.add(relay);
      return relay;
    }

    OutboxRelayLists lists(
      FakeRelay home, {
      int inboxStatus = 200,
      NostrSigner? signer,
      Duration timeout = const Duration(seconds: 3),
    }) {
      final url = RelayUrl.parse(home.url);
      return OutboxRelayLists(
        relays: relays,
        signerOf: (_) => signer ?? Bip340Signer(me.privateKey!),
        client: MockClient((request) async {
          expect(request.url.path, '/${npubOf(me.publicKey)}/inbox');
          return http.Response('{}', inboxStatus);
        }),
        relayOf: (_) => url,
        indexers: const [],
        timeout: timeout,
        lookupWait: const Duration(seconds: 1),
      );
    }

    final login = PrivateKeyLogin(
      pubkey: me.publicKey,
      privateKey: me.privateKey!,
    );

    test('a list without the server gets it, a missing one is made', () async {
      final current = await me.sign(
        list(10002, [
          ['r', 'wss://relay.example.com'],
        ]),
      );
      final home = await relay([current]);
      final here = KeyRelays(RelayUrl.parse(home.url), me.publicKey);

      final drafts = await lists(home).missing(origin, me.publicKey);

      expect([for (final draft in drafts) draft.kind], RelayListKind.values);
      expect(drafts[0].current?.id, current.id);
      expect(drafts[0].added, {here.inbox});
      expect(drafts[1].current, isNull);
      expect(drafts[1].added, {here.dm});
    });

    test('the root stands for an inbox path that is off', () async {
      final home = await relay([]);
      final here = KeyRelays(RelayUrl.parse(home.url), me.publicKey);

      final drafts = await lists(
        home,
        inboxStatus: 404,
      ).missing(origin, me.publicKey);

      expect(drafts.first.added, {here.root});
    });

    test('lists that name the server need nothing', () async {
      final held = <Nip01Event>[];
      final home = await relay(held);
      final here = KeyRelays(RelayUrl.parse(home.url), me.publicKey);
      held.addAll([
        await me.sign(
          list(10002, [
            ['r', here.inbox, 'read'],
          ]),
        ),
        await me.sign(
          list(10050, [
            ['relay', here.dm],
          ]),
        ),
      ]);

      expect(await lists(home).missing(origin, me.publicKey), isEmpty);
    });

    test('nothing is offered when no relay answers', () async {
      final home = await relay([], silent: true);

      expect(await lists(home).missing(origin, me.publicKey), isEmpty);
    });

    test('the list is signed and published, with AUTH when asked', () async {
      final home = await relay([], auth: true);
      final outbox = await relay([]);
      final here = KeyRelays(RelayUrl.parse(home.url), me.publicKey);
      final draft = ListDraft(
        kind: RelayListKind.dm,
        current: null,
        list: withRelay(RelayListKind.dm, null, me.publicKey, here.dm),
      );

      final signed = await lists(home).publish(
        origin,
        login,
        draft,
        writeRelays: [RelayUrl.parse(outbox.url)],
      );

      expect(signed.sig, isNotNull);
      expect([for (final event in home.published) event.id], [signed.id]);
      expect([for (final event in outbox.published) event.id], [signed.id]);
    });

    group('a signer that waits for its user', () {
      const short = Duration(milliseconds: 200);
      final draft = ListDraft(
        kind: RelayListKind.dm,
        current: null,
        list: withRelay(RelayListKind.dm, null, me.publicKey, mine.dm),
      );
      final refused = throwsA(
        isA<PublishException>().having(
          (error) => error.failure,
          'failure',
          PublishFailure.signer,
        ),
      );

      test('has until they give up', () async {
        final home = await relay([]);
        final signer = SlowSigner(me.privateKey!);

        final publishing = lists(
          home,
          signer: signer,
          timeout: short,
        ).publish(origin, login, draft, wait: SignerWait());
        await Future<void>.delayed(short * 4);
        signer.approve();
        final signed = await publishing;

        expect([for (final event in home.published) event.id], [signed.id]);
      });

      test('has a time limit when nobody can give up', () async {
        final home = await relay([]);

        await expectLater(
          lists(
            home,
            signer: SlowSigner(me.privateKey!),
            timeout: short,
          ).publish(origin, login, draft),
          refused,
        );
      });

      test('is not asked for the next list once they gave up', () async {
        final home = await relay([]);
        final signer = SlowSigner(me.privateKey!);
        final service = lists(home, signer: signer);
        final wait = SignerWait();

        final publishing = expectLater(
          service.publish(origin, login, draft, wait: wait),
          refused,
        );
        wait.cancel();
        await publishing;
        await expectLater(
          service.publish(origin, login, draft, wait: wait),
          refused,
        );

        expect(signer.asked, hasLength(1));
        expect(home.published, isEmpty);
      });
    });

    test('a list no relay takes is a failure', () async {
      final home = await relay([]);
      final service = lists(home);
      await home.close();
      started.clear();
      final draft = ListDraft(
        kind: RelayListKind.dm,
        current: null,
        list: withRelay(RelayListKind.dm, null, me.publicKey, mine.dm),
      );

      await expectLater(
        service.publish(origin, login, draft),
        throwsA(
          isA<PublishException>().having(
            (error) => error.failure,
            'failure',
            PublishFailure.relay,
          ),
        ),
      );
    });
  });
}
