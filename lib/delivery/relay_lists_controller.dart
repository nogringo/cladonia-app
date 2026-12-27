import 'dart:async';

import 'package:dostr_fetchers/dostr_fetchers.dart';
import 'package:flutter/foundation.dart';

import '../accounts/accounts_controller.dart';
import '../device/device_service.dart';
import '../joining/joining_controller.dart';
import '../login/signer_wait.dart';
import '../messages/moderation.dart';
import 'relay_lists.dart';

/// The relay lists, of the member keys logged in here, that do not name the
/// server (app.md, section 4.6). A key paired from the website has no login
/// here to sign with: the website's relays page adds the server for it.
class RelayListsController extends ChangeNotifier {
  RelayListsController({
    required this._accounts,
    required this._device,
    required this._joining,
    required this._lists,
  }) {
    _joining.addListener(_follow);
    _follow();
  }

  final AccountsController _accounts;
  final DeviceService _device;
  final JoiningController _joining;
  final RelayLists _lists;

  final _drafts = <String, List<ListDraft>>{};
  final _asked = <String>{};

  /// The keys with a list to complete, in pairing order.
  List<String> get incomplete => [
    for (final key in _accounts.keys)
      if (_drafts[key]?.isNotEmpty ?? false) key,
  ];

  List<ListDraft> of(String pubkey) => _drafts[pubkey] ?? const [];

  @override
  void dispose() {
    _joining.removeListener(_follow);
    super.dispose();
  }

  /// Looks up, once, the lists of each key known to have an account.
  void _follow() {
    final members = {
      for (final key in _accounts.keys)
        if (_joining.of(key)?.member ?? false) key,
    };
    final before = _drafts.length;
    _drafts.removeWhere((key, _) => !members.contains(key));
    _asked.retainAll(members);
    if (_drafts.length != before) notifyListeners();
    for (final key in members) {
      if (_asked.add(key)) unawaited(_load(key));
    }
  }

  Future<void> _load(String pubkey) async {
    final origin = _accounts.origin;
    if (origin == null) return;
    try {
      _drafts[pubkey] = await _lists.missing(origin, pubkey);
      notifyListeners();
    } on Exception {
      // Offline: asked again when the app next starts.
      return;
    }
  }

  /// Signs and publishes the lists of [pubkey] with the server added, the
  /// kind 10002 first since the others go to its write relays. Giving up on
  /// [wait] leaves the lists not published yet. Throws a [PublishException].
  Future<void> add(String pubkey, {SignerWait? wait}) async {
    final origin = _accounts.origin;
    final login = (await _device.logins())[pubkey]?.login;
    if (origin == null || login == null) {
      throw const PublishException(PublishFailure.noLogin);
    }
    var writeRelays = [
      for (final draft in of(pubkey))
        if (draft.kind == RelayListKind.relays) ...writeRelaysOf(draft.list),
    ];
    for (final draft in [...of(pubkey)]) {
      final signed = await _lists.publish(
        origin,
        login,
        draft,
        writeRelays: writeRelays,
        wait: wait,
      );
      if (draft.kind == RelayListKind.relays) {
        writeRelays = writeRelaysOf(signed);
      }
      _drafts[pubkey] = [
        for (final left in of(pubkey))
          if (left.kind != draft.kind) left,
      ];
      notifyListeners();
    }
  }
}
