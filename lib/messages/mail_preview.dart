import 'package:enough_mail_plus/mime.dart';
import 'package:html/dom.dart';
import 'package:html/parser.dart' as html;

/// What a notification shows of an email (Nostr Mail): a few of its RFC 2822
/// headers and the start of its text.
class MailPreview {
  const MailPreview({this.subject, this.text, this.name, this.address});

  /// Empty for a message too large to travel inline, or one it cannot read.
  factory MailPreview.parse(String mime) {
    if (mime.trim().isEmpty) return const MailPreview();
    try {
      final message = MimeMessage.parseFromText(mime);
      final from = message.from?.firstOrNull;
      return MailPreview(
        subject: _flat(message.decodeSubject()),
        text: _flat(
          message.decodeTextPlainPart() ??
              _textOf(message.decodeTextHtmlPart()),
        ),
        name: _flat(from?.personalName),
        address: _flat(from?.email),
      );
      // A stranger writes this text, and a parser may fail on it with an Error.
    } on Object {
      return const MailPreview();
    }
  }

  final String? subject;

  /// All on one line.
  final String? text;

  /// The From header's name and address.
  final String? name;
  final String? address;
}

String? _flat(String? text) {
  final flat = text?.replaceAll(RegExp(r'\s+'), ' ').trim();
  return flat == null || flat.isEmpty ? null : flat;
}

const _inline = {
  'a', 'abbr', 'b', 'big', 'code', 'em', 'font', 'i', 'mark', 's', 'small', //
  'span', 'strong', 'sub', 'sup', 'u',
};

String? _textOf(String? markup) {
  final body = markup == null ? null : html.parse(markup).body;
  if (body == null) return null;
  for (final hidden in body.querySelectorAll('script, style, title')) {
    hidden.remove();
  }
  final text = StringBuffer();
  void read(Node node) {
    for (final child in node.nodes) {
      if (child is Text) text.write(child.text);
      if (child is! Element) continue;
      read(child);
      if (!_inline.contains(child.localName)) text.write(' ');
    }
  }

  read(body);
  return text.toString();
}
