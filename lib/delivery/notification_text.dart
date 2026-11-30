import '../l10n/generated/app_localizations.dart';
import '../profiles/profile.dart';
import '../protocol/payload.dart';

/// What a notification shows: what happened, for which of this device's
/// accounts, and the start of the event.
class NotificationText {
  const NotificationText({required this.title, this.subtitle, this.body});

  final String title;

  /// The accounts the notification concerns.
  final String? subtitle;
  final String? body;
}

NotificationText describe(
  Payload payload,
  AppLocalizations l10n, {
  required String Function(String pubkey) accountLabel,
}) {
  final author = payload.author;
  final who =
      payload.name ?? (author == null ? l10n.someone : shortNpub(author));
  final content = payload.content;
  final (title, body) = switch (payload.type) {
    PayloadType.reply => (l10n.notifyReply(who), content),
    PayloadType.mention => (l10n.notifyMention(who), content),
    PayloadType.reaction => (
      l10n.notifyReaction(who),
      content == '+' || content == '' ? null : content,
    ),
    PayloadType.repost => (l10n.notifyRepost(who), null),
    PayloadType.zap => (
      switch (payload.amountMsat) {
        final msat? when msat >= 1000 => l10n.notifyZap(who, msat ~/ 1000),
        _ => l10n.notifyZapNoAmount(who),
      },
      content,
    ),
    // A gift wrap hides its sender; a kind 4 shows it, never its content.
    PayloadType.dm => (
      author == null ? l10n.notifyDm : l10n.notifyDmFrom(who),
      null,
    ),
    PayloadType.summary => (l10n.notifySummary(payload.count ?? 0), null),
    PayloadType.test => (l10n.notifyTestTitle, l10n.notifyTestBody),
    PayloadType.unknown => (l10n.notifyUnknown, content),
  };
  final accounts = payload.keys.map(accountLabel).join(', ');
  return NotificationText(
    title: title,
    subtitle: accounts.isEmpty ? null : accounts,
    body: body,
  );
}
