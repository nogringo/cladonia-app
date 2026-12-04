import 'package:material_ui/material_ui.dart';

import '../settings/pictures_setting.dart';

/// [text] with the custom emojis (NIP-30) it names drawn as their images,
/// unless the device turned pictures off.
class EmojiText extends StatelessWidget {
  const EmojiText(
    this.text, {
    super.key,
    required this.emojis,
    required this.maxLines,
  });

  final String text;

  /// The image URL of each emoji, by shortcode.
  final Map<String, String> emojis;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    if (emojis.isEmpty || !ShowPictures.of(context)) {
      return Text(text, maxLines: maxLines, overflow: TextOverflow.ellipsis);
    }
    final size = (DefaultTextStyle.of(context).style.fontSize ?? 14) * 1.4;
    final spans = <InlineSpan>[];
    var start = 0;
    for (final match in _shortcode.allMatches(text)) {
      final url = emojis[match[1]];
      if (url == null) continue;
      final shortcode = match[0]!;
      spans
        ..add(TextSpan(text: text.substring(start, match.start)))
        ..add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Image.network(
              url,
              width: size,
              height: size,
              fit: BoxFit.contain,
              semanticLabel: shortcode,
              errorBuilder: (_, _, _) => Text(shortcode),
            ),
          ),
        );
      start = match.end;
    }
    spans.add(TextSpan(text: text.substring(start)));
    return Text.rich(
      TextSpan(children: spans),
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
    );
  }
}

final _shortcode = RegExp(r':([A-Za-z0-9_-]+):');
