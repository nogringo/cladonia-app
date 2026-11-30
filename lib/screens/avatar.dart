import 'package:material_ui/material_ui.dart';

import '../settings/pictures_setting.dart';

/// A profile picture, unless the device turned them off, or the name's
/// initial, or [icon].
class PersonAvatar extends StatelessWidget {
  const PersonAvatar({
    super.key,
    required this.name,
    required this.picture,
    this.icon = Icons.person,
  });

  final String? name;
  final String? picture;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final picture = ShowPictures.of(context) ? this.picture : null;
    final initial = name?.characters.first.toUpperCase();
    return ExcludeSemantics(
      child: CircleAvatar(
        backgroundColor: scheme.secondaryContainer,
        foregroundColor: scheme.onSecondaryContainer,
        foregroundImage: picture == null ? null : NetworkImage(picture),
        onForegroundImageError: picture == null ? null : (_, _) {},
        child: initial == null ? Icon(icon) : Text(initial),
      ),
    );
  }
}
