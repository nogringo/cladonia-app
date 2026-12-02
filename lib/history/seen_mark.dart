import 'package:flutter/foundation.dart';

import '../device/device_service.dart';

/// Where the list stood when the user last left the app: what arrived after
/// it shows as new. Null until the user first leaves, so that nothing shows
/// as new on a first launch.
class SeenMark extends ValueNotifier<DateTime?> {
  SeenMark(this._device) : super(null);

  final DeviceService _device;
  DateTime? _left;

  Future<void> load() async {
    try {
      _left = await _device.seenUpTo();
    } on Exception {
      _left = null;
    }
    value = _left;
  }

  /// The user leaves while [newest] is the newest notification of the list.
  /// It stays new until they come [back].
  Future<void> leave(DateTime? newest) async {
    final left = _left;
    if (newest == null || (left != null && !newest.isAfter(left))) return;
    _left = newest;
    try {
      await _device.saveSeenUpTo(newest);
    } on Exception {
      // Kept for this run: what was seen shows as new after a restart.
    }
  }

  void back() => value = _left;

  bool isNew(DateTime at) => value != null && at.isAfter(value!);
}
