import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../l10n/generated/app_localizations.dart';
import '../opening/event_opener.dart';
import '../settings/pictures_setting.dart';
import 'open_in_screen.dart';

/// What belongs to this device rather than to its accounts.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.opener,
    required this.pictures,
  });

  final EventOpener opener;
  final PicturesSetting pictures;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.settingsTitle)),
      body: ListView(
        padding: EdgeInsets.only(
          top: 8,
          bottom: 24 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          if (opener.choosable)
            ListenableBuilder(
              listenable: opener,
              builder: (context, _) => ListTile(
                leading: const Icon(Icons.open_in_new),
                title: Text(l10n.openInTitle),
                subtitle: Text(_chosen(opener, l10n)),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => OpenInScreen(opener: opener),
                  ),
                ),
              ),
            ),
          ValueListenableBuilder(
            valueListenable: pictures,
            builder: (context, show, _) => SwitchListTile(
              secondary: const Icon(Icons.account_circle_outlined),
              title: Text(l10n.picturesTitle),
              subtitle: Text(l10n.picturesNote),
              value: show,
              onChanged: (value) => unawaited(pictures.set(value)),
            ),
          ),
        ],
      ),
    );
  }
}

String _chosen(EventOpener opener, AppLocalizations l10n) =>
    switch (opener.choice) {
      SystemChoice() => opener.systemApp ?? '',
      ClientChoice(:final id) =>
        opener.clients.where((client) => client.id == id).firstOrNull?.name ??
            id,
      CustomChoice() => l10n.openInCustom,
    };
