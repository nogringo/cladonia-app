import 'package:material_ui/material_ui.dart';

import '../settings/pictures_setting.dart';

/// A profile picture, unless the device turned them off, or the name's
/// initial, or [icon], with an optional [badge] on its lower corner.
class PersonAvatar extends StatelessWidget {
  const PersonAvatar({
    super.key,
    required this.name,
    required this.picture,
    this.icon = Icons.person,
    this.radius = 20,
    this.badge,
  });

  final String? name;
  final String? picture;
  final IconData icon;
  final double radius;
  final Widget? badge;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final picture = ShowPictures.of(context) ? this.picture : null;
    final initial = name?.characters.first.toUpperCase();
    final avatar = CircleAvatar(
      radius: radius,
      backgroundColor: scheme.secondaryContainer,
      foregroundColor: scheme.onSecondaryContainer,
      foregroundImage: picture == null ? null : NetworkImage(picture),
      onForegroundImageError: picture == null ? null : (_, _) {},
      child: initial == null
          ? Icon(icon, size: radius * 1.2)
          : Text(initial, style: TextStyle(fontSize: radius * 0.8)),
    );
    final badge = this.badge;
    return ExcludeSemantics(
      child: badge == null
          ? avatar
          : Stack(
              clipBehavior: Clip.none,
              children: [
                avatar,
                PositionedDirectional(end: -4, bottom: -4, child: badge),
              ],
            ),
    );
  }
}

/// What a notification is about, on the corner of its sender's picture.
class TypeBadge extends StatelessWidget {
  const TypeBadge(this.icon, {super.key});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        color: scheme.primary,
        shape: BoxShape.circle,
        border: Border.all(color: scheme.surface, width: 2),
      ),
      child: Icon(icon, size: 12, color: scheme.onPrimary),
    );
  }
}
