import 'dart:async';

import 'package:dostr_nip19/dostr_nip19.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../accounts/accounts_controller.dart';
import '../l10n/generated/app_localizations.dart';
import '../opening/event_opener.dart';
import '../profiles/profile.dart';
import '../protocol/models.dart';
import '../screens/avatar.dart';
import '../screens/when.dart';
import '../theme.dart';
import 'account_settings_controller.dart';

/// What notifies one key, on all its devices: the types, the senders, crowded
/// threads, and the mutes made from the app.
class AccountSettingsScreen extends StatefulWidget {
  const AccountSettingsScreen({
    super.key,
    required this.accounts,
    required this.opener,
    required this.pubkey,
  });

  final AccountsController accounts;
  final EventOpener opener;
  final String pubkey;

  @override
  State<AccountSettingsScreen> createState() => _AccountSettingsScreenState();
}

class _AccountSettingsScreenState extends State<AccountSettingsScreen> {
  late final AccountSettingsController _settings;

  static const _maxPTags = 10000;

  @override
  void initState() {
    super.initState();
    _settings = AccountSettingsController(
      pubkey: widget.pubkey,
      api: widget.accounts.api!,
      fetchProfiles: widget.accounts.fetchProfiles,
    );
    unawaited(_settings.load());
  }

  @override
  void dispose() {
    _settings.dispose();
    super.dispose();
  }

  Future<void> _update(KeySettings next) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _settings.update(next);
    } on Exception {
      messenger.showSnackBar(SnackBar(content: Text(l10n.settingsSaveFailed)));
    }
  }

  Future<void> _unmute(Mute mute) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _settings.unmute(mute);
    } on Exception {
      messenger.showSnackBar(SnackBar(content: Text(l10n.unmuteFailed)));
    }
  }

  Future<void> _removeDevice(DeviceSummary device) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(l10n.removeDeviceQuestion(device.name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.remove),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _settings.removeDevice(device);
    } on Exception {
      messenger.showSnackBar(SnackBar(content: Text(l10n.removeDeviceError)));
    }
  }

  Future<void> _editMaxPTags(KeySettings settings) async {
    final value = await showDialog<int>(
      context: context,
      builder: (_) => _MaxPTagsDialog(initial: settings.maxPTags),
    );
    if (value != null && value != settings.maxPTags && mounted) {
      await _update(settings.copyWith(maxPTags: value));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.accounts.label(widget.pubkey),
          style: widget.accounts.profileOf(widget.pubkey)?.name == null
              ? const TextStyle(fontFamily: mono)
              : null,
        ),
      ),
      body: ListenableBuilder(
        listenable: _settings,
        builder: (context, _) => switch ((
          _settings.status,
          _settings.settings,
        )) {
          (SettingsStatus.ready, final settings?) => _form(context, settings),
          (SettingsStatus.failed, _) => _Failed(onRetry: _settings.load),
          _ => const Center(child: CircularProgressIndicator()),
        },
      ),
    );
  }

  Widget _form(BuildContext context, KeySettings settings) {
    final l10n = AppLocalizations.of(context);
    SwitchListTile type(
      String title,
      bool value,
      KeySettings Function(bool) set,
    ) => SwitchListTile(
      title: Text(title),
      value: value,
      onChanged: (value) => unawaited(_update(set(value))),
    );
    return ListView(
      // An explicit padding drops the one ListView takes from the system bars.
      padding: EdgeInsets.only(
        bottom: 24 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        _Note(l10n.settingsShared),
        _Header(l10n.settingsTypes),
        type(
          l10n.typeReplies,
          settings.replies,
          (v) => settings.copyWith(replies: v),
        ),
        type(
          l10n.typeMentions,
          settings.mentions,
          (v) => settings.copyWith(mentions: v),
        ),
        type(l10n.typeZaps, settings.zaps, (v) => settings.copyWith(zaps: v)),
        type(
          l10n.typeDirectMessages,
          settings.directMessages,
          (v) => settings.copyWith(directMessages: v),
        ),
        type(
          l10n.typeReactions,
          settings.reactions,
          (v) => settings.copyWith(reactions: v),
        ),
        type(
          l10n.typeReposts,
          settings.reposts,
          (v) => settings.copyWith(reposts: v),
        ),
        if (settings.articles case final articles?)
          type(
            l10n.typeArticles,
            articles,
            (v) => settings.copyWith(articles: v),
          ),
        if (settings.lives case final lives?)
          type(l10n.typeLives, lives, (v) => settings.copyWith(lives: v)),
        _Header(l10n.sendersTitle),
        RadioGroup<Senders>(
          groupValue: settings.senders,
          onChanged: (senders) {
            if (senders != null) {
              unawaited(_update(settings.copyWith(senders: senders)));
            }
          },
          child: Column(
            children: [
              for (final senders in Senders.values)
                RadioListTile<Senders>(
                  value: senders,
                  title: Text(switch (senders) {
                    Senders.everyone => l10n.sendersEveryone,
                    Senders.trusted => l10n.sendersTrusted,
                    Senders.follows => l10n.sendersFollows,
                  }),
                ),
            ],
          ),
        ),
        _Note(l10n.sendersNote),
        _Header(l10n.crowdedTitle),
        ListTile(
          title: Text(l10n.crowdedLimit(settings.maxPTags)),
          subtitle: Text(l10n.crowdedLimitNote),
          trailing: const Icon(Icons.edit_outlined),
          onTap: () => unawaited(_editMaxPTags(settings)),
        ),
        _Header(l10n.mutesTitle),
        if (_settings.mutes.isEmpty) _Note(l10n.mutesEmpty),
        for (final mute in _settings.mutes)
          _MuteTile(
            mute: mute,
            profile: _settings.profileOf(mute.target),
            onOpen: (link) => unawaited(widget.opener.openEvent(link)),
            onUnmute: () => unawaited(_unmute(mute)),
          ),
        _Note(l10n.mutesPublicList),
        _Header(l10n.devicesTitle),
        for (final device in _thisDeviceFirst(_settings.devices))
          _DeviceTile(
            device: device,
            isThisDevice: device.id == widget.accounts.pairing?.deviceId,
            onRemove: () => unawaited(_removeDevice(device)),
          ),
        _Note(l10n.devicesNote),
      ],
    );
  }

  List<DeviceSummary> _thisDeviceFirst(List<DeviceSummary> devices) {
    final id = widget.accounts.pairing?.deviceId;
    return [
      ...devices.where((device) => device.id == id),
      ...devices.where((device) => device.id != id),
    ];
  }
}

class _DeviceTile extends StatelessWidget {
  const _DeviceTile({
    required this.device,
    required this.isThisDevice,
    required this.onRemove,
  });

  final DeviceSummary device;

  /// Removed from the list of accounts instead, like any key of this device.
  final bool isThisDevice;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListTile(
      leading: Icon(switch (device.platform) {
        'android' => Icons.smartphone,
        'ios' => Icons.phone_iphone,
        'macos' => Icons.laptop_mac,
        'windows' => Icons.desktop_windows,
        'linux' => Icons.computer,
        _ => Icons.devices_other,
      }),
      title: Text(device.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        isThisDevice
            ? l10n.thisDevice
            : l10n.deviceLastActive(formatWhen(context, device.seenAt)),
      ),
      trailing: isThisDevice
          ? null
          : TextButton(onPressed: onRemove, child: Text(l10n.remove)),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 4),
      child: Semantics(
        header: true,
        child: Text(
          text,
          style: theme.textTheme.titleSmall?.copyWith(
            color: theme.colorScheme.primary,
          ),
        ),
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Text(
        text,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _MuteTile extends StatelessWidget {
  const _MuteTile({
    required this.mute,
    required this.profile,
    required this.onOpen,
    required this.onUnmute,
  });

  final Mute mute;
  final Profile? profile;

  /// Opens a thread's root, given as a `nostr:` link.
  final void Function(String link) onOpen;
  final VoidCallback onUnmute;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final monoSmall = theme.textTheme.bodySmall?.copyWith(
      fontFamily: mono,
      color: theme.colorScheme.onSurfaceVariant,
    );
    final unmute = TextButton(onPressed: onUnmute, child: Text(l10n.unmute));
    switch (mute.kind) {
      case MuteKind.account:
        final name = profile?.name;
        final npub = shortNpub(mute.target);
        return ListTile(
          leading: PersonAvatar(name: name, picture: profile?.picture),
          title: Text(
            name ?? npub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: name == null ? const TextStyle(fontFamily: mono) : null,
          ),
          subtitle: name == null ? null : Text(npub, style: monoSmall),
          trailing: unmute,
        );
      case MuteKind.thread:
        final note = Note(mute.target);
        return ListTile(
          leading: const PersonAvatar(
            name: null,
            picture: null,
            icon: Icons.forum_outlined,
          ),
          title: Text(l10n.mutedThreadTitle),
          subtitle: Text(_short(note.encode()), style: monoSmall),
          trailing: unmute,
          onTap: () => onOpen(note.uri),
        );
    }
  }
}

String _short(String bech32) =>
    '${bech32.substring(0, 12)}...${bech32.substring(bech32.length - 6)}';

class _Failed extends StatelessWidget {
  const _Failed({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.settingsLoadFailed,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            OutlinedButton(onPressed: onRetry, child: Text(l10n.retry)),
          ],
        ),
      ),
    );
  }
}

class _MaxPTagsDialog extends StatefulWidget {
  const _MaxPTagsDialog({required this.initial});

  final int initial;

  @override
  State<_MaxPTagsDialog> createState() => _MaxPTagsDialogState();
}

class _MaxPTagsDialogState extends State<_MaxPTagsDialog> {
  late final _field = TextEditingController(text: '${widget.initial}');

  int? get _value => switch (int.tryParse(_field.text)) {
    final value?
        when value >= 1 && value <= _AccountSettingsScreenState._maxPTags =>
      value,
    _ => null,
  };

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  void _save() {
    if (_value case final value?) Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final valid = _value != null;
    return AlertDialog(
      title: Text(l10n.crowdedTitle),
      content: TextField(
        controller: _field,
        autofocus: true,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: InputDecoration(
          labelText: l10n.crowdedField,
          helperText: valid ? l10n.crowdedRange : null,
          errorText: valid ? null : l10n.crowdedRange,
        ),
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) => _save(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        TextButton(onPressed: valid ? _save : null, child: Text(l10n.save)),
      ],
    );
  }
}
