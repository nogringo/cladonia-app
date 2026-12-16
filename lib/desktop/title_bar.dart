import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// Room at the top for the Mac title bar, which the window draws over the app
/// so that a dialog's barrier dims it too. The app bars take it as they take a
/// phone's status bar.
class TitleBarInset extends StatelessWidget {
  const TitleBarInset({super.key, required this.height, required this.child});

  final ValueListenable<double> height;
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: height,
    child: child,
    builder: (context, height, child) {
      final media = MediaQuery.of(context);
      return MediaQuery(
        data: media.copyWith(
          padding: media.padding.copyWith(top: max(media.padding.top, height)),
          viewPadding: media.viewPadding.copyWith(
            top: max(media.viewPadding.top, height),
          ),
        ),
        child: child!,
      );
    },
  );
}
