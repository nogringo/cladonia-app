import 'dart:async';

import '../device/device_service.dart';
import '../protocol/api.dart';
import '../protocol/models.dart';

/// The sender filters of the keys whose direct messages this device decrypts
/// (docs/protocol.md, section 4). Each is checked with the server at most
/// every [checkEvery], and the last one read serves while it cannot be
/// reached.
class SenderFilters {
  SenderFilters(
    this._device, {
    this.checkEvery = const Duration(seconds: 30),
    this.wait = const Duration(seconds: 5),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final DeviceService _device;
  final Duration checkEvery;

  /// For the server's answer, which goes on being read past it.
  final Duration wait;
  final DateTime Function() _now;

  final _checked = <String, ({SenderFilter filter, DateTime at})>{};
  final _asking = <String, Future<SenderFilter?>>{};

  /// Null when none was ever read: everyone passes, as on the server while
  /// the key's follow list is unknown.
  Future<SenderFilter?> of(CladoniaApi api, String pubkey) async {
    final checked = _checked[pubkey];
    if (checked != null && _now().difference(checked.at) < checkEvery) {
      return checked.filter;
    }
    final kept = checked?.filter ?? (await _device.senderFilters())[pubkey];
    final asking = _asking[pubkey] ??= _ask(api, pubkey, kept).whenComplete(() {
      _asking.remove(pubkey);
    });
    try {
      return await asking.timeout(wait);
    } on TimeoutException {
      return kept;
    }
  }

  Future<SenderFilter?> _ask(
    CladoniaApi api,
    String pubkey,
    SenderFilter? kept,
  ) async {
    try {
      final read = await api.senderFilter(pubkey, etag: kept?.etag);
      final filter = read ?? kept;
      if (filter == null) return null;
      _checked[pubkey] = (filter: filter, at: _now());
      if (read != null) await _device.saveSenderFilter(pubkey, read);
      return filter;
    } on Exception {
      return kept;
    }
  }
}
