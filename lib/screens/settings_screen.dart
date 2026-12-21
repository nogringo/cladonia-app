import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../accounts/accounts_controller.dart';
import '../admin/admin_controller.dart';
import '../admin/admin_screen.dart';
import '../delivery/channel_controller.dart';
import '../delivery/delivery_controller.dart';
import '../delivery/relay_lists_controller.dart';
import '../desktop/desktop_shell.dart';
import '../l10n/generated/app_localizations.dart';
import '../opening/event_opener.dart';
import '../settings/language_setting.dart';
import '../settings/pictures_setting.dart';
import 'delivery_screen.dart';
import 'open_in_screen.dart';

/// What belongs to this device rather than to its accounts.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.delivery,
    required this.channels,
    required this.opener,
    required this.pictures,
    required this.language,
    required this.accounts,
    required this.lists,
    required this.admin,
    this.loginItem,
  });

  final DeliveryController delivery;
  final ChannelController channels;

  /// Set on a computer.
  final LoginItemSetting? loginItem;
  final EventOpener opener;
  final PicturesSetting pictures;
  final LanguageSetting language;
  final AccountsController accounts;
  final RelayListsController lists;
  final AdminController admin;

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
          ListTile(
            leading: const Icon(Icons.notifications_active_outlined),
            title: Text(l10n.deliveryTitle),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => DeliveryScreen(
                  delivery: delivery,
                  channels: channels,
                  accounts: accounts,
                  lists: lists,
                  loginItem: loginItem,
                ),
              ),
            ),
          ),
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
          ValueListenableBuilder(
            valueListenable: language,
            builder: (context, chosen, _) => ListTile(
              leading: const Icon(Icons.language),
              title: Text(l10n.languageTitle),
              subtitle: Text(
                chosen == null
                    ? l10n.languageSystem
                    : lookupAppLocalizations(chosen).languageName,
              ),
              onTap: () => unawaited(_chooseLanguage(context, language)),
            ),
          ),
          ListenableBuilder(
            listenable: admin,
            builder: (context, _) {
              final key = admin.operator;
              if (key == null) return const SizedBox.shrink();
              return ListTile(
                leading: const Icon(Icons.how_to_reg_outlined),
                title: Text(l10n.adminTitle),
                subtitle: Text(l10n.adminWaiting(admin.pending)),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  accessRequestsRoute(
                    admin: admin,
                    accounts: accounts,
                    opener: opener,
                    pubkey: key,
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Each language is named in itself, so that anyone finds their own.
Future<void> _chooseLanguage(BuildContext context, LanguageSetting language) =>
    showDialog<void>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(AppLocalizations.of(context).languageTitle),
        children: [
          RadioGroup<Locale?>(
            groupValue: language.value,
            onChanged: (chosen) {
              Navigator.of(context).pop();
              unawaited(language.set(chosen));
            },
            child: Column(
              children: [
                RadioListTile<Locale?>(
                  value: null,
                  title: Text(AppLocalizations.of(context).languageSystem),
                ),
                for (final locale in AppLocalizations.supportedLocales)
                  RadioListTile<Locale?>(
                    value: locale,
                    title: Text(lookupAppLocalizations(locale).languageName),
                  ),
              ],
            ),
          ),
        ],
      ),
    );

String _chosen(EventOpener opener, AppLocalizations l10n) =>
    switch (opener.choice) {
      SystemChoice() => opener.systemApp ?? '',
      ClientChoice(:final id) =>
        opener.clients.where((client) => client.id == id).firstOrNull?.name ??
            id,
      CustomChoice() => l10n.openInCustom,
    };
