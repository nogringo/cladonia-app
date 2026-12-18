import 'dart:async';

import 'package:dostr_nip19/dostr_nip19.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/generated/app_localizations.dart';
import '../opening/clients.dart';
import '../opening/event_opener.dart';
import '../opening/event_ref.dart';

/// Where this device opens notifications (app.md, section 4.3). Android has
/// no such screen: the system asks, and remembers.
class OpenInScreen extends StatefulWidget {
  const OpenInScreen({super.key, required this.opener});

  final EventOpener opener;

  @override
  State<OpenInScreen> createState() => _OpenInScreenState();
}

class _OpenInScreenState extends State<OpenInScreen> {
  late final AppLifecycleListener _lifecycle;

  /// What the custom row selects before the user typed a format.
  static const _noCustom = CustomChoice(event: '');

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () => unawaited(widget.opener.refreshSystemApp()),
    );
    unawaited(widget.opener.refreshSystemApp());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _editCustom() async {
    final current = widget.opener.choice;
    final choice = await showDialog<CustomChoice>(
      context: context,
      builder: (_) =>
          _CustomDialog(initial: current is CustomChoice ? current : null),
    );
    if (choice != null) await widget.opener.choose(choice);
  }

  void _select(OpenChoice? choice) {
    if (choice == null) return;
    if (choice == _noCustom) {
      unawaited(_editCustom());
    } else {
      unawaited(widget.opener.choose(choice));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final note = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final opener = widget.opener;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.openInTitle)),
      body: ListenableBuilder(
        listenable: opener,
        builder: (context, _) {
          final choice = opener.choice;
          final custom = choice is CustomChoice ? choice : null;
          return ListView(
            padding: EdgeInsets.only(
              top: 8,
              bottom: 24 + MediaQuery.paddingOf(context).bottom,
            ),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Text(l10n.openInNote, style: note),
              ),
              RadioGroup<OpenChoice>(
                groupValue: choice,
                onChanged: _select,
                child: Column(
                  children: [
                    if (opener.systemApp case final app?)
                      RadioListTile<OpenChoice>(
                        value: const SystemChoice(),
                        title: Text(app),
                        subtitle: Text(l10n.openInSystemApp),
                      ),
                    for (final client in clientsOn(
                      opener.clients,
                      opener.platform,
                    ))
                      RadioListTile<OpenChoice>(
                        value: ClientChoice(client.id),
                        title: Text(client.name),
                        subtitle: Text(_where(client, opener, l10n)),
                      ),
                    RadioListTile<OpenChoice>(
                      value: custom ?? _noCustom,
                      title: Text(l10n.openInCustom),
                      subtitle: Text(
                        custom?.event ?? l10n.openInCustomNote,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      secondary: custom == null
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.edit_outlined),
                              tooltip: l10n.openInCustomEdit,
                              onPressed: () => unawaited(_editCustom()),
                            ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Text(l10n.openInFallback, style: note),
              ),
            ],
          );
        },
      ),
    );
  }
}

String _where(KnownClient client, EventOpener opener, AppLocalizations l10n) {
  final host = client.webHost;
  if (!client.hasAppOn(opener.platform)) return host ?? '';
  return host == null ? l10n.openInApp : l10n.openInAppOrWeb(host);
}

class _CustomDialog extends StatefulWidget {
  const _CustomDialog({this.initial});

  final CustomChoice? initial;

  @override
  State<_CustomDialog> createState() => _CustomDialogState();
}

class _CustomDialogState extends State<_CustomDialog> {
  late final _event = TextEditingController(text: widget.initial?.event);
  late final _article = TextEditingController(text: widget.initial?.article);
  late final _messages = TextEditingController(text: widget.initial?.messages);

  /// Filled into the formats to check that they make links.
  static final _sample = EventRef.parse(Note('0' * 64).encode())!;

  @override
  void dispose() {
    _event.dispose();
    _article.dispose();
    _messages.dispose();
    super.dispose();
  }

  bool get _eventValid {
    final format = _event.text.trim();
    return eventPlaceholders.any(format.contains) &&
        _isLink(_sample.fill(format));
  }

  bool get _articleValid {
    final format = _article.text.trim();
    return format.isEmpty ||
        (format.contains(articlePlaceholder) &&
            _isLink(format.replaceAll(articlePlaceholder, 'naddr1')));
  }

  bool get _messagesValid {
    final link = _messages.text.trim();
    return link.isEmpty || _isLink(link);
  }

  static bool _isLink(String text) =>
      Uri.tryParse(text)?.hasScheme == true && !text.contains(' ');

  void _save() {
    if (!_eventValid || !_articleValid || !_messagesValid) return;
    final article = _article.text.trim();
    final messages = _messages.text.trim();
    Navigator.of(context).pop(
      CustomChoice(
        event: _event.text.trim(),
        article: article.isEmpty ? null : article,
        messages: messages.isEmpty ? null : messages,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final eventHelp = l10n.openInCustomFormat('{nevent}', '{note}', '{hex}');
    final eventShown = _event.text.isNotEmpty;
    final articleHelp = l10n.openInCustomArticleFormat(articlePlaceholder);
    return AlertDialog(
      title: Text(l10n.openInCustom),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _event,
              autofocus: true,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: l10n.openInCustomEvent,
                hintText: 'https://example.com/{nevent}',
                helperText: !eventShown || _eventValid ? eventHelp : null,
                helperMaxLines: 3,
                errorText: eventShown && !_eventValid ? eventHelp : null,
                errorMaxLines: 3,
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _article,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: l10n.openInCustomArticle,
                hintText: 'https://example.com/$articlePlaceholder',
                helperText: _articleValid ? articleHelp : null,
                errorText: _articleValid ? null : articleHelp,
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _messages,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: l10n.openInCustomMessages,
                errorText: _messagesValid ? null : l10n.openInCustomNotLink,
              ),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _save(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        TextButton(
          onPressed: _eventValid && _articleValid && _messagesValid
              ? _save
              : null,
          child: Text(l10n.save),
        ),
      ],
    );
  }
}
