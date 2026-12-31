import 'package:dostr_nip19/dostr_nip19.dart';

import '../l10n/generated/app_localizations.dart';
import '../profiles/profile.dart';
import '../protocol/payload.dart';
import 'conversations.dart';

/// What a notification shows: what happened, for which of this device's
/// accounts, and the start of the event.
class NotificationText {
  const NotificationText({
    required this.title,
    this.subtitle,
    this.body,
    this.lines = const [],
    this.emojis = const {},
  });

  final String title;

  /// The accounts the notification concerns.
  final String? subtitle;

  /// The newest line, when there are [lines].
  final String? body;

  /// One per event of a thread, newest first, when there are several.
  final List<String> lines;

  /// The image URL of each custom emoji (NIP-30) the body names, by
  /// shortcode.
  final Map<String, String> emojis;
}

NotificationText describe(
  Payload payload,
  AppLocalizations l10n, {
  required String Function(String pubkey) accountLabel,
}) {
  final author = payload.author;
  final who =
      payload.name ?? (author == null ? l10n.someone : shortNpub(author));
  final content = _readable(payload.content, accountLabel);
  final (title, body) = switch (payload.type) {
    PayloadType.reply => (l10n.notifyReply(who), content),
    PayloadType.mention => (l10n.notifyMention(who), content),
    PayloadType.reaction => (l10n.notifyReaction(who), _reaction(content)),
    PayloadType.dmReaction => (l10n.notifyDmReaction(who), _reaction(content)),
    PayloadType.repost => (l10n.notifyRepost(who), null),
    PayloadType.zap => (
      switch (payload.amountMsat) {
        final msat? when msat >= 1000 => l10n.notifyZap(who, msat ~/ 1000),
        _ => l10n.notifyZapNoAmount(who),
      },
      content,
    ),
    // The server gives a kind 4's sender, never a gift wrap's, and no content:
    // both come from the device when it decrypts the message.
    PayloadType.dm => (
      author == null ? l10n.notifyDm : l10n.notifyDmFrom(who),
      content,
    ),
    PayloadType.mail => (
      l10n.notifyMailFrom(who),
      switch ([?payload.subject, ?content]) {
        [] => null,
        final lines => lines.join('\n'),
      },
    ),
    PayloadType.article => (
      l10n.notifyArticle(who),
      switch ([
        ?payload.title,
        ?_readable(articleText(payload), accountLabel),
      ]) {
        [] => null,
        final lines => lines.join('\n'),
      },
    ),
    PayloadType.live => (
      l10n.notifyLive(who),
      switch ([?payload.title, ?content]) {
        [] => null,
        final lines => lines.join('\n'),
      },
    ),
    PayloadType.summary => (l10n.notifySummary(payload.count ?? 0), null),
    PayloadType.test => (l10n.notifyTestTitle, l10n.notifyTestBody),
    PayloadType.invitation => (
      l10n.notifyInvitation(who),
      l10n.notifyInvitationBody,
    ),
    PayloadType.welcome => (l10n.notifyWelcome, l10n.notifyWelcomeBody),
    PayloadType.refusal => (l10n.notifyRefusal, l10n.notifyRefusalBody),
    PayloadType.request => (l10n.notifyRequest(who), content),
    PayloadType.vouch => (l10n.notifyRequest(who), l10n.notifyVouchBody),
    PayloadType.seen || PayloadType.unknown => (l10n.notifyUnknown, content),
  };
  final accounts = payload.keys.map(accountLabel).join(', ');
  return NotificationText(
    title: title,
    subtitle: accounts.isEmpty ? null : accounts,
    body: body,
    emojis: payload.emojis ?? const {},
  );
}

/// The notification of a thread or a conversation: the event itself while it
/// is alone, then a count and a line per event.
NotificationText describeConversation(
  Conversation conversation,
  AppLocalizations l10n, {
  required String Function(String pubkey) accountLabel,
}) {
  final newest = conversation.newest;
  final single = describe(newest, l10n, accountLabel: accountLabel);
  final count = conversation.count;
  if (count < 2) return single;
  final more = count > conversation.events.length
      ? l10n.notifyMore(count - conversation.events.length)
      : null;
  if (newest.type == PayloadType.mail) {
    final lines = [
      for (final event in conversation.events)
        ?_flat(event.subject ?? event.content),
    ];
    return NotificationText(
      title: l10n.notifyMailFromCount(count, _nameOf(newest, l10n)),
      subtitle: single.subtitle,
      body: lines.firstOrNull,
      lines: lines.isEmpty ? const [] : [...lines, ?more],
    );
  }
  if (newest.type == PayloadType.dm) {
    final author = newest.author;
    final group = (newest.participants?.length ?? 0) > 2;
    final lines = [
      for (final event in conversation.events)
        if (_flat(_readable(event.content, accountLabel)) case final content?)
          group ? l10n.notifyLine(_nameOf(event, l10n), content) : content,
    ];
    return NotificationText(
      title: author == null || group
          ? l10n.notifyDmCount(count)
          : l10n.notifyDmFromCount(count, newest.name ?? shortNpub(author)),
      subtitle: single.subtitle,
      // Without the texts, every line would say the same.
      body: lines.firstOrNull,
      lines: lines.isEmpty ? const [] : [...lines, ?more],
    );
  }
  final lines = [
    for (final event in conversation.events)
      _line(describe(event, l10n, accountLabel: accountLabel), l10n),
    ?more,
  ];
  return NotificationText(
    title: newest.type == PayloadType.dmReaction
        ? l10n.notifyDmReactionCount(count)
        : l10n.notifyThread(count),
    subtitle: single.subtitle,
    body: lines.first,
    lines: lines,
  );
}

/// One row of the app's list for the reactions, reposts or zaps that one note
/// received, newest first: who, and what they said.
NotificationText describeGroup(
  List<Payload> events,
  AppLocalizations l10n, {
  required String Function(String pubkey) accountLabel,
}) {
  final newest = events.first;
  final single = describe(newest, l10n, accountLabel: accountLabel);
  if (events.length < 2) return single;
  final people = <String, String>{};
  for (final event in events) {
    people.putIfAbsent(
      event.author ?? event.name ?? '',
      () => _nameOf(event, l10n),
    );
  }
  final names = people.values.toList();
  final who = switch (names) {
    [final first, final second] => l10n.namesTwo(first, second),
    [final first, final second, ...final others] => l10n.namesMore(
      first,
      second,
      others.length,
    ),
    _ => names.first,
  };
  final many = names.length > 1;
  final (title, body) = switch (newest.type) {
    PayloadType.reaction => (
      many ? l10n.notifyReactionMany(who) : l10n.notifyReaction(who),
      {for (final event in events) ?_reaction(event.content)}.join(' '),
    ),
    PayloadType.repost => (
      many ? l10n.notifyRepostMany(who) : l10n.notifyRepost(who),
      null,
    ),
    PayloadType.zap => (
      switch (events.fold(0, (sum, event) => sum + (event.amountMsat ?? 0))) {
        final msat when msat >= 1000 =>
          many
              ? l10n.notifyZapMany(who, msat ~/ 1000)
              : l10n.notifyZap(who, msat ~/ 1000),
        _ =>
          many ? l10n.notifyZapNoAmountMany(who) : l10n.notifyZapNoAmount(who),
      },
      switch (events.where((event) => _flat(event.content) != null)) {
        final said when said.isEmpty => null,
        final said when many => l10n.notifyLine(
          _nameOf(said.first, l10n),
          _flat(_readable(said.first.content, accountLabel))!,
        ),
        final said => _readable(said.first.content, accountLabel),
      },
    ),
    _ => (single.title, single.body),
  };
  return NotificationText(
    title: title,
    subtitle: single.subtitle,
    body: body == null || body.isEmpty ? null : body,
    emojis: {for (final event in events.reversed) ...?event.emojis},
  );
}

/// What an article's payload says after its title: its summary, or the start
/// of its text, which is Markdown, made plain on one line. A heading that
/// repeats the title goes.
String? articleText(Payload payload) {
  final title = payload.title?.trim();
  final lines = [
    for (final line in (payload.content ?? '').split('\n'))
      if (!_rule.hasMatch(line))
        line
            .replaceAll(_image, '')
            .replaceAllMapped(_link, (match) => match[1]!)
            .replaceFirst(_blockMark, '')
            .replaceAll(_emphasis, '')
            .trim(),
  ];
  return _flat(lines.where((line) => line != title).join(' '));
}

final _rule = RegExp(r'^\s*([-*_]\s*){3,}$');
final _image = RegExp(r'!\[[^\]]*\]\([^)]*\)');
final _link = RegExp(r'\[([^\]]*)\]\([^)]*\)');

/// What opens a heading, a quote or a list item.
final _blockMark = RegExp(r'^\s*(#{1,6}|>|[-*+]|\d+[.)])\s+');
final _emphasis = RegExp(r'\*\*|__|~~|`');

/// [text] with its `nostr:` links (NIP-27) made short: a key becomes
/// `@name`, an event its shortened code.
String? _readable(String? text, String Function(String pubkey) nameOf) =>
    text?.replaceAllMapped(_nostrLink, (match) {
      final code = match[1]!.toLowerCase();
      return switch (Nip19Entity.tryDecode(code)) {
        Npub(:final pubkey) || Nprofile(:final pubkey) => '@${nameOf(pubkey)}',
        Note() || Nevent() || Naddr() =>
          '${code.substring(0, 12)}...${code.substring(code.length - 6)}',
        _ => match[0]!,
      };
    });

final _nostrLink = RegExp(
  r'@?nostr:((?:npub|nprofile|note|nevent|naddr)1[02-9ac-hj-np-z]+)',
  caseSensitive: false,
);

/// A like (NIP-25) says nothing more than its title.
String? _reaction(String? content) =>
    content == '+' || content == '' ? null : content;

String _line(NotificationText text, AppLocalizations l10n) {
  final body = _flat(text.body);
  return body == null ? text.title : l10n.notifyLine(text.title, body);
}

String? _flat(String? text) {
  final flat = text?.replaceAll(RegExp(r'\s+'), ' ').trim();
  return flat == null || flat.isEmpty ? null : flat;
}

String _nameOf(Payload payload, AppLocalizations l10n) => switch (payload) {
  Payload(:final name?) => name,
  Payload(:final author?) => shortNpub(author),
  _ => l10n.someone,
};
