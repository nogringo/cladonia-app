import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// The time today, the day and time within the week, the date before.
String formatWhen(BuildContext context, DateTime at) {
  final locale = Localizations.localeOf(context).toLanguageTag();
  final hours24 = MediaQuery.alwaysUse24HourFormatOf(context);
  final local = at.toLocal();
  final now = DateTime.now();
  if (DateUtils.isSameDay(local, now)) {
    return (hours24 ? DateFormat.Hm(locale) : DateFormat.jm(locale)).format(
      local,
    );
  }
  final days = DateUtils.dateOnly(now)
      .difference(DateUtils.dateOnly(local))
      .inDays;
  if (days < 7) {
    final day = DateFormat.E(locale);
    return (hours24 ? day.add_Hm() : day.add_jm()).format(local);
  }
  return (local.year == now.year
          ? DateFormat.MMMd(locale)
          : DateFormat.yMMMd(locale))
      .format(local);
}
