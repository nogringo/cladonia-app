import 'package:cladonia/delivery/conversations.dart';
import 'package:cladonia/delivery/notification_text.dart';
import 'package:cladonia/l10n/generated/app_localizations_en.dart';
import 'package:cladonia/l10n/generated/app_localizations_fr.dart';
import 'package:cladonia/profiles/profile.dart';
import 'package:cladonia/protocol/payload.dart';
import 'package:dostr_nip19/dostr_nip19.dart';
import 'package:flutter_test/flutter_test.dart';

final _alice = 'aa' * 32;
final _bob = 'bb' * 32;
final _carol = 'cc' * 32;

Payload _payload(
  PayloadType type, {
  String? name = 'Carol',
  String? author,
  String? content,
  int? amountMsat,
  int? count,
  List<String>? keys,
}) => Payload(
  version: 1,
  keys: keys ?? [_alice],
  type: type,
  at: DateTime.utc(2026),
  author: author ?? (name == null ? null : _carol),
  name: name,
  content: content,
  amountMsat: amountMsat,
  count: count,
);

NotificationText _en(Payload payload) =>
    describe(payload, AppLocalizationsEn(), accountLabel: _label);

String _label(String pubkey) => pubkey == _alice ? 'Alice' : 'Bob';

void main() {
  test('a reply names its author, the account and the start of the note', () {
    final text = _en(_payload(PayloadType.reply, content: 'Agreed!'));
    expect(text.title, 'Carol replied');
    expect(text.subtitle, 'Alice');
    expect(text.body, 'Agreed!');
  });

  group('an article', () {
    Payload article({String? title = 'Lichens', String? content}) => Payload(
      version: 3,
      keys: [_alice],
      type: PayloadType.article,
      at: DateTime.utc(2026),
      author: _carol,
      name: 'Carol',
      title: title,
      content: content,
    );

    test('shows who published it, its title and its summary', () {
      final text = _en(article(content: 'Why they grow slowly'));
      expect(text.title, 'Carol published an article');
      expect(text.subtitle, 'Alice');
      expect(text.body, 'Lichens\nWhy they grow slowly');

      final french = describe(
        article(),
        AppLocalizationsFr(),
        accountLabel: _label,
      );
      expect(french.title, 'Carol a publié un article');
      expect(french.body, 'Lichens');
    });

    test('without a summary, shows the start of its text made plain', () {
      const text =
          '![cover](https://example.com/cover.png)\n\n'
          '# Lichens\n\n'
          'They are **two** organisms, see [the study](https://example.com/s).'
          '\n\n---\n\n'
          '> A quote\n'
          '- and `one` item\n'
          '1. then another';
      expect(
        articleText(article(content: text)),
        'They are two organisms, see the study. A quote and one item '
        'then another',
      );
      expect(articleText(article(content: '# Lichens\n')), isNull);
      expect(articleText(article()), isNull);
    });

    test('without a title, shows its text alone', () {
      final text = _en(article(title: null, content: 'Why they grow slowly'));
      expect(text.body, 'Why they grow slowly');
    });
  });

  test('a live shows who hosts it, its title and its summary', () {
    Payload live({String? content}) => Payload(
      version: 4,
      keys: [_alice],
      type: PayloadType.live,
      at: DateTime.utc(2026),
      author: _carol,
      name: 'Carol',
      title: 'Lichen walk',
      content: content,
    );
    final text = _en(live(content: 'Through the old forest'));
    expect(text.title, 'Carol went live');
    expect(text.body, 'Lichen walk\nThrough the old forest');

    final french = describe(live(), AppLocalizationsFr(), accountLabel: _label);
    expect(french.title, 'Carol a lancé un live');
    expect(french.body, 'Lichen walk');
  });

  test('an event for two accounts names both', () {
    final text = _en(_payload(PayloadType.mention, keys: [_alice, _bob]));
    expect(text.title, 'Carol mentioned you');
    expect(text.subtitle, 'Alice, Bob');
  });

  test('an author without a profile shows as a short npub', () {
    final text = _en(_payload(PayloadType.repost, name: null, author: _carol));
    expect(text.title, '${shortNpub(_carol)} reposted your note');
    expect(text.body, isNull);
  });

  test('a nostr: link to a key shows its name, one to a note its code', () {
    final bob = Nprofile(pubkey: _bob).encode();
    final note = Note('dd' * 32).encode();
    final broken = '${npubOf(_bob).substring(0, 20)}qqqqqq';
    final text = _en(
      _payload(
        PayloadType.mention,
        content:
            'nostr:${npubOf(_alice)} @nostr:$bob see nostr:$note nostr:$broken',
      ),
    );
    expect(
      text.body,
      '@Alice @Bob see ${note.substring(0, 12)}...'
      '${note.substring(note.length - 6)} nostr:$broken',
    );
  });

  test('a like shows no body, another reaction shows itself', () {
    expect(_en(_payload(PayloadType.reaction, content: '+')).body, isNull);
    expect(_en(_payload(PayloadType.reaction, content: '🔥')).body, '🔥');
  });

  test('zaps give their amount in sats, in the language of the system', () {
    final zap = _payload(
      PayloadType.zap,
      amountMsat: 21000000,
      content: 'Thanks',
    );
    expect(_en(zap).title, 'Carol zapped 21,000 sats');
    expect(_en(zap).body, 'Thanks');
    final french = describe(zap, AppLocalizationsFr(), accountLabel: _label);
    expect(french.title, matches(RegExp(r'^Carol a zappé 21\s000 sats$')));
    expect(_en(_payload(PayloadType.zap)).title, 'Carol zapped you');
  });

  test('a gift wrap says nothing of its sender or content', () {
    final text = _en(_payload(PayloadType.dm, name: null));
    expect(text.title, 'New private message');
    expect(text.body, isNull);
  });

  test('a private message names its sender, and its text once decrypted', () {
    expect(_en(_payload(PayloadType.dm)).title, 'Private message from Carol');
    final text = _en(_payload(PayloadType.dm, content: 'See you'));
    expect(text.title, 'Private message from Carol');
    expect(text.body, 'See you');
  });

  test('a conversation lists its messages, with names in a group', () {
    Payload message(String content) => Payload(
      version: 1,
      keys: [_alice],
      type: PayloadType.dm,
      at: DateTime.utc(2026),
      author: _carol,
      name: 'Carol',
      content: content,
      participants: [_alice, _carol],
    );
    final pair = const Conversation(
      events: [],
      count: 0,
    ).add(message('First')).add(message('Second\nline'));
    final text = describeConversation(
      pair,
      AppLocalizationsEn(),
      accountLabel: _label,
    );
    expect(text.title, '2 private messages from Carol');
    expect(text.lines, ['Second line', 'First']);

    Payload inGroup(String content, String name, String author) => Payload(
      version: 1,
      keys: [_alice],
      type: PayloadType.dm,
      at: DateTime.utc(2026),
      author: author,
      name: name,
      content: content,
      participants: [_alice, _bob, _carol],
    );
    final group = const Conversation(
      events: [],
      count: 0,
    ).add(inGroup('Hi', 'Carol', _carol)).add(inGroup('Hello', 'Bob', _bob));
    final groupText = describeConversation(
      group,
      AppLocalizationsEn(),
      accountLabel: _label,
    );
    expect(groupText.title, '2 new private messages');
    expect(groupText.lines, ['Bob: Hello', 'Carol: Hi']);
  });

  test('a reaction to a private message shows the reaction', () {
    final fire = _payload(PayloadType.dmReaction, content: '🔥');
    expect(_en(fire).title, 'Carol reacted to a private message');
    expect(_en(fire).body, '🔥');
    expect(_en(_payload(PayloadType.dmReaction, content: '+')).body, isNull);

    final two = const Conversation(
      events: [],
      count: 0,
    ).add(fire).add(_payload(PayloadType.dmReaction, content: '+'));
    final text = describeConversation(
      two,
      AppLocalizationsEn(),
      accountLabel: _label,
    );
    expect(text.title, '2 reactions to private messages');
    expect(text.lines, [
      'Carol reacted to a private message',
      'Carol reacted to a private message: 🔥',
    ]);
  });

  test('an email shows its subject, then the start of its text', () {
    final email = _payload(
      PayloadType.mail,
      content: 'Are you free on Friday?',
    ).copyWith(subject: 'Lunch');
    expect(_en(email).title, 'Email from Carol');
    expect(_en(email).body, 'Lunch\nAre you free on Friday?');
    expect(_en(_payload(PayloadType.mail)).body, isNull);

    final two = const Conversation(events: [], count: 0)
        .add(email.copyWith(subject: 'First'))
        .add(_payload(PayloadType.mail, content: 'No subject here'));
    final text = describeConversation(
      two,
      AppLocalizationsEn(),
      accountLabel: _label,
    );
    expect(text.title, '2 emails from Carol');
    expect(text.lines, ['No subject here', 'First']);
  });

  test('summaries count, tests explain', () {
    expect(
      _en(_payload(PayloadType.summary, name: null, count: 12)).title,
      '12 new notifications',
    );
    expect(
      _en(_payload(PayloadType.summary, name: null, count: 1)).title,
      '1 new notification',
    );
    final test = _en(_payload(PayloadType.test, name: null));
    expect(test.title, 'Test notification');
    expect(test.body, 'Notifications reach this device.');
  });

  test('a thread in French puts a space before the colon', () {
    final conversation = Conversation.empty
        .add(_payload(PayloadType.reply, content: 'Oui'))
        .add(_payload(PayloadType.repost, name: 'Bob', author: _bob));
    final text = describeConversation(
      conversation,
      AppLocalizationsFr(),
      accountLabel: _label,
    );
    expect(text.title, '2 notifications dans un fil');
    expect(text.lines, ['Bob a republié votre note', 'Carol a répondu : Oui']);
  });

  test('joining says who invites, and that the account opened or not', () {
    final invited = _en(_payload(PayloadType.invitation));
    expect(invited.title, 'Carol invites you to Cladonia');
    expect(invited.body, 'Open the app to accept it.');
    expect(invited.subtitle, 'Alice');

    final welcome = _en(_payload(PayloadType.welcome, name: null));
    expect(welcome.title, 'Welcome to Cladonia');
    expect(welcome.body, contains('Your account is open'));

    final refused = describe(
      _payload(PayloadType.refusal, name: null),
      AppLocalizationsFr(),
      accountLabel: _label,
    );
    expect(refused.title, 'Votre demande de compte a été refusée');
  });

  test('an access request says who asks, and with what message', () {
    final asked = _en(
      _payload(PayloadType.request, content: 'I study lichens'),
    );
    expect(asked.title, 'Carol asks for an account');
    expect(asked.body, 'I study lichens');

    final unnamed = describe(
      _payload(PayloadType.request, name: null, author: _carol),
      AppLocalizationsFr(),
      accountLabel: _label,
    );
    expect(unnamed.title, startsWith('npub1'));
    expect(unnamed.title, endsWith(' demande un compte'));
  });

  test('a member hears that someone they follow asks for an account', () {
    final asked = _en(_payload(PayloadType.vouch));
    expect(asked.title, 'Carol asks for an account');
    expect(asked.body, startsWith('You follow this person'));
  });

  group('a row of the list for one note', () {
    final dave = 'dd' * 32;
    final erin = 'ee' * 32;
    NotificationText en(List<Payload> events) =>
        describeGroup(events, AppLocalizationsEn(), accountLabel: _label);

    test('names the two latest, counts the others, and lists reactions', () {
      final text = en([
        _payload(PayloadType.reaction, content: '🔥'),
        _payload(PayloadType.reaction, name: 'Dave', author: dave),
        _payload(PayloadType.reaction, name: 'Erin', author: erin),
        _payload(PayloadType.reaction, name: 'Erin', author: erin),
      ]);
      expect(text.title, 'Carol, Dave and 1 other reacted');
      expect(text.subtitle, 'Alice');
      expect(text.body, '🔥');
    });

    test('keeps the image of every custom emoji', () {
      final text = en([
        _payload(
          PayloadType.reaction,
          content: ':a:',
        ).copyWith(emojis: {'a': 'https://example.com/new-a.png'}),
        _payload(
          PayloadType.reaction,
          name: 'Dave',
          author: dave,
          content: ':a: :b:',
        ).copyWith(
          emojis: {
            'a': 'https://example.com/old-a.png',
            'b': 'https://example.com/b.png',
          },
        ),
      ]);
      expect(text.emojis, {
        'a': 'https://example.com/new-a.png',
        'b': 'https://example.com/b.png',
      });
    });

    test('one person twice reads like one event', () {
      final text = en([
        _payload(PayloadType.repost),
        _payload(PayloadType.repost),
      ]);
      expect(text.title, 'Carol reposted your note');
      expect(text.body, isNull);
    });

    test('zaps add up, and the latest message says who wrote it', () {
      final text = en([
        _payload(PayloadType.zap, amountMsat: 21000),
        _payload(
          PayloadType.zap,
          name: 'Dave',
          author: dave,
          amountMsat: 1000000,
          content: 'For the map',
        ),
      ]);
      expect(text.title, 'Carol and Dave zapped 1,021 sats');
      expect(text.body, 'Dave: For the map');
    });

    test('French puts the verb in the plural', () {
      final text = describeGroup(
        [
          _payload(PayloadType.reaction),
          _payload(PayloadType.reaction, name: 'Dave', author: dave),
        ],
        AppLocalizationsFr(),
        accountLabel: _label,
      );
      expect(text.title, 'Carol et Dave ont réagi');
      expect(text.body, isNull);
    });
  });
}
