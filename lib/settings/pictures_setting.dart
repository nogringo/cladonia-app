import 'package:material_ui/material_ui.dart';

import '../device/device_service.dart';

/// Whether this device loads profile pictures (app.md, section 4.2). Off, no
/// site that hosts one sees the device.
class PicturesSetting extends ValueNotifier<bool> {
  PicturesSetting(this._device) : super(true);

  final DeviceService _device;

  Future<void> load() async => value = await _device.showPictures();

  Future<void> set(bool show) async {
    value = show;
    await _device.saveShowPictures(show);
  }
}

/// Hands [PicturesSetting] down to every [PersonAvatar].
class ShowPictures extends InheritedNotifier<PicturesSetting> {
  const ShowPictures({
    super.key,
    required PicturesSetting setting,
    required super.child,
  }) : super(notifier: setting);

  /// True without a setting above [context].
  static bool of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<ShowPictures>()
          ?.notifier
          ?.value ??
      true;
}
